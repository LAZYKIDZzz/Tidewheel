import AVFoundation
import os

private struct Audition: Sendable {
    var serial: UInt = 0
    var instrument: Instrument = .undertow
    var step = 0
}

private struct PlaybackInput: Sendable {
    var mix: MixSettings
    var playing = false
    var rewind: UInt = 0
    var audition = Audition()
}

private struct PlaybackOutput: Sendable {
    var step: Int?
    var rewind: UInt = 0
}

private struct Mailbox: Sendable {
    var input: PlaybackInput
    var output = PlaybackOutput()
}

/// The audio engine calls this endpoint serially. The UI only touches its mailbox.
private final class RenderEndpoint: @unchecked Sendable {
    let mailbox: OSAllocatedUnfairLock<Mailbox>
    private var current: PlaybackInput
    private var synth: LoopSynth

    init(mix: MixSettings) {
        current = PlaybackInput(mix: mix)
        mailbox = OSAllocatedUnfairLock(initialState: Mailbox(input: current))
        synth = LoopSynth(bank: .shared, levels: mix.levels)
    }

    func fill(_ frames: AVAudioFrameCount, buffers: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let audio = UnsafeMutableAudioBufferListPointer(buffers)
        guard audio.count == 2,
              let left = audio[0].mData?.assumingMemoryBound(to: Float.self),
              let right = audio[1].mData?.assumingMemoryBound(to: Float.self) else {
            return kAudio_ParamError
        }

        if let next = mailbox.withLockIfAvailable({ $0.input }) {
            if current.rewind != next.rewind {
                synth.rewind()
            } else if current.playing && !next.playing {
                synth.release()
            }
            if !next.playing && current.audition.serial != next.audition.serial {
                synth.preview(next.audition.instrument, step: next.audition.step, settings: next.mix)
            }
            current = next
        }

        for frame in 0..<Int(frames) {
            let sample = synth.next(current.mix, playing: current.playing)
            left[frame] = sample.left
            right[frame] = sample.right
        }

        let output = PlaybackOutput(step: synth.step, rewind: current.rewind)
        _ = mailbox.withLockIfAvailable { $0.output = output }
        return noErr
    }
}

@MainActor
final class LiveAudio {
    private let engine = AVAudioEngine()
    private let endpoint: RenderEndpoint

    init(project: Project) {
        endpoint = RenderEndpoint(mix: MixSettings(project))
        let endpoint = self.endpoint
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(LoopTiming.sampleRate),
            channels: 2,
            interleaved: false
        )!
        let source = AVAudioSourceNode(format: format) { _, _, frames, buffers in
            endpoint.fill(frames, buffers: buffers)
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
    }

    func start() throws {
        if !engine.isRunning {
            engine.prepare()
            try engine.start()
        }
    }

    func update(_ project: Project) {
        let mix = MixSettings(project)
        endpoint.mailbox.withLock { $0.input.mix = mix }
    }

    func setPlaying(_ playing: Bool, rewind: Bool = false) {
        endpoint.mailbox.withLock {
            $0.input.playing = playing
            if rewind { $0.input.rewind &+= 1 }
        }
    }

    func preview(_ instrument: Instrument, step: Int) {
        endpoint.mailbox.withLock {
            $0.input.audition = Audition(serial: $0.input.audition.serial &+ 1, instrument: instrument, step: step)
        }
    }

    var step: Int? {
        endpoint.mailbox.withLock { $0.output.rewind == $0.input.rewind ? $0.output.step : nil }
    }

    var running: Bool { engine.isRunning }
}
