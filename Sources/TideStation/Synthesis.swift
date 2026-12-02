import Foundation

enum LoopTiming {
    static let sampleRate = 48_000

    static func frame(at boundary: Int, tempo: Int, swing: Int) -> Int {
        let straight = Double(sampleRate) * 15 / Double(tempo)
        let delay = boundary.isMultiple(of: 2) ? 0 : Double(swing) / 100
        return Int((straight * (Double(boundary) + delay)).rounded())
    }

    static func duration(of step: Int, tempo: Int, swing: Int) -> Int {
        frame(at: step + 1, tempo: tempo, swing: swing) - frame(at: step, tempo: tempo, swing: swing)
    }
}

struct SampleBank: Sendable {
    let clips: [[Float]]
    private let bassOffset: Int
    private let bellOffset: Int
    private let padOffset: Int

    static let shared = SampleBank()

    private init() {
        var waves = (0..<3).map(Self.percussion)
        bassOffset = waves.count - 31
        waves.append(contentsOf: (31...55).map(Self.bass))
        bellOffset = waves.count - 55
        waves.append(contentsOf: (55...88).map(Self.bell))
        padOffset = waves.count - 48
        waves.append(contentsOf: (48...79).map(Self.pad))
        clips = waves
    }

    func bass(_ note: Int) -> Int { bassOffset + note }
    func percussion(_ variant: Int) -> Int { variant }
    func bell(_ note: Int) -> Int { bellOffset + note }
    func pad(_ note: Int) -> Int { padOffset + note }

    private static let tau = 2 * Double.pi

    private static func frequency(_ midi: Int) -> Double {
        440 * pow(2, Double(midi - 69) / 12)
    }

    private static func wave(_ duration: Double, _ body: (Double) -> Double) -> [Float] {
        let rate = Double(LoopTiming.sampleRate)
        return (0..<Int(rate * duration)).map { frame in
            let time = Double(frame) / rate
            let tail = min(1, (duration - time) / 0.018)
            return Float(body(time) * tail)
        }
    }

    private static func bass(_ midi: Int) -> [Float] {
        let pitch = frequency(midi)
        return wave(0.42) { t in
            let phase = tau * (pitch * t + 42 / 43 * (1 - exp(-43 * t)))
            let body = sin(phase) + 0.21 * exp(-13 * t) * sin(2 * phase)
            return body * min(1, t * 420) * exp(-9.2 * t) * 0.53
        }
    }

    private static func percussion(_ variant: Int) -> [Float] {
        var seed = UInt64(294_613 + variant * 89)
        var low = 0.0
        var mid = 0.0
        return wave(variant == 0 ? 0.15 : 0.25) { t in
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let noise = Double(seed >> 40) / 8_388_608 - 1
            low += 0.085 * (noise - low)
            mid += 0.39 * (noise - mid)
            let attack = min(1, t * 1_200)
            if variant == 2 {
                let clap = exp(-42 * t) + 0.40 * exp(-78 * abs(t - 0.017))
                return (mid - low) * clap * 0.68 * attack
            }
            let decay = variant == 0 ? 44.0 : 24.0
            let overtone = sin(tau * 2_830 * t) * sin(tau * 4_618 * t) * 0.14
            return ((noise - mid) + overtone) * exp(-decay * t) * 0.32 * attack
        }
    }

    private static func bell(_ midi: Int) -> [Float] {
        let pitch = frequency(midi)
        return wave(0.83) { t in
            let phase = tau * pitch * t
            let fundamental = sin(phase) * exp(-5.8 * t)
            let shimmer = sin(phase * 2.007) * exp(-11 * t) * 0.39
            let strike = sin(phase * 3.87) * exp(-34 * t) * 0.16
            return (fundamental + shimmer + strike) * min(1, t * 220) * 0.30
        }
    }

    private static func pad(_ midi: Int) -> [Float] {
        let pitch = frequency(midi)
        return wave(1.42) { t in
            let phase = tau * pitch * t
            let drift = sin(phase * 0.996) + sin(phase * 1.004 + sin(tau * 0.61 * t) * 0.5)
            let air = sin(phase * 2.004) * 0.33 + sin(phase * 3.0 + sin(tau * 0.43 * t)) * 0.15
            let envelope = pow(min(1, t / 0.18), 1.45) * exp(-2.85 * t)
            return (drift + air) * envelope * 0.13
        }
    }
}

struct MixSettings: Sendable {
    var patterns = SIMD4<UInt16>()
    var levels = SIMD4<Float>()
    var tempo: Int
    var swing: Int
    var root: Int
    var scale: Scale

    init(_ project: Project) {
        tempo = project.tempo
        swing = project.swing
        root = project.root
        scale = project.scale
        for instrument in Instrument.allCases {
            let i = instrument.rawValue
            let track = project[instrument]
            patterns[i] = track.pattern
            levels[i] = track.muted ? 0 : Float(track.volume) / 100
        }
    }
}

struct StereoFrame {
    var left: Float = 0
    var right: Float = 0
}

struct LoopSynth {
    private struct Voice {
        let clip: Int
        let track: Int
        let left: Float
        let right: Float
        var frame = 0
    }

    private static let melody = [0, 4, 2, 7, -2, 4, 5, 9, 3, 7, 5, 9, 4, 2, 7, -1]
    private static let chordRoots = [0, 3, 5, 4]
    private static let voiceLimit = 112
    private static let releaseLength = 240

    private let bank: SampleBank
    private var voices: [Voice] = []
    private var remaining = 0
    private var releaseRemaining: Int?
    private var volume = SIMD4<Float>()
    private(set) var step: Int? = nil

    init(bank: SampleBank, levels: SIMD4<Float> = .zero) {
        self.bank = bank
        volume = levels
        voices.reserveCapacity(Self.voiceLimit)
    }

    mutating func release() {
        if !voices.isEmpty { releaseRemaining = Self.releaseLength }
    }

    mutating func rewind() {
        step = nil
        remaining = 0
        release()
    }

    mutating func preview(_ instrument: Instrument, step: Int, settings: MixSettings) {
        guard settings.levels[instrument.rawValue] > 0 else { return }
        if releaseRemaining != nil {
            voices.removeAll(keepingCapacity: true)
            releaseRemaining = nil
        }
        strike(instrument, step: step, settings: settings)
    }

    mutating func next(_ mix: MixSettings, playing: Bool) -> StereoFrame {
        if playing {
            if remaining == 0 { advance(mix) }
            remaining -= 1
        }
        volume += (mix.levels - volume) * 0.004
        guard !voices.isEmpty else { return StereoFrame() }

        var output = StereoFrame()
        var index = 0
        while index < voices.count {
            var voice = voices[index]
            let clip = bank.clips[voice.clip]
            let sample = clip[voice.frame] * volume[voice.track]
            output.left += sample * voice.left
            output.right += sample * voice.right
            voice.frame += 1
            if voice.frame == clip.count {
                voices[index] = voices[voices.count - 1]
                voices.removeLast()
            } else {
                voices[index] = voice
                index += 1
            }
        }

        if let releaseRemaining {
            let gain = Float(releaseRemaining) / Float(Self.releaseLength)
            output.left *= gain
            output.right *= gain
            self.releaseRemaining = releaseRemaining - 1
            if releaseRemaining <= 1 || voices.isEmpty {
                voices.removeAll(keepingCapacity: true)
                self.releaseRemaining = nil
            }
        }
        output.left /= 1 + 0.62 * abs(output.left)
        output.right /= 1 + 0.62 * abs(output.right)
        return output
    }

    private mutating func advance(_ mix: MixSettings) {
        if releaseRemaining != nil {
            voices.removeAll(keepingCapacity: true)
            releaseRemaining = nil
        }
        let next = ((step ?? -1) + 1) % Project.steps
        step = next
        remaining = LoopTiming.duration(of: next, tempo: mix.tempo, swing: mix.swing)
        for instrument in Instrument.allCases where mix.patterns[instrument.rawValue] & Track.bit(next) != 0 {
            strike(instrument, step: next, settings: mix)
        }
    }

    private mutating func strike(_ instrument: Instrument, step: Int, settings: MixSettings) {
        let offBeat = !step.isMultiple(of: 2)
        switch instrument {
        case .undertow:
            let note = 36 + settings.root - (step % 8 == 7 ? 5 : 0)
            add(bank.bass(note), track: instrument, strength: offBeat ? 0.68 : 1)
        case .ripple:
            let variant = step % 8 == 4 ? 2 : (offBeat ? 0 : 1)
            add(bank.percussion(variant), track: instrument, pan: offBeat ? 0.27 : -0.24)
        case .buoy:
            let note = 60 + settings.root + settings.scale.semitone(for: Self.melody[step])
            let pan: Float = step % 4 < 2 ? -0.34 : 0.33
            add(bank.bell(note), track: instrument, pan: pan, strength: offBeat ? 0.69 : 0.92)
        case .mist:
            let degree = Self.chordRoots[step / 4]
            for tone in 0..<3 {
                let note = 48 + settings.root + settings.scale.semitone(for: degree + tone * 2)
                add(bank.pad(note), track: instrument, pan: (Float(tone) - 1) * 0.62, strength: 0.68)
            }
        }
    }

    private mutating func add(_ clip: Int, track: Instrument, pan: Float = 0, strength: Float = 1) {
        guard voices.count < Self.voiceLimit else { return }
        let left = strength * sqrt((1 - pan) / 2)
        let right = strength * sqrt((1 + pan) / 2)
        voices.append(Voice(clip: clip, track: track.rawValue, left: left, right: right))
    }
}
