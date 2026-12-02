import AVFoundation
import Foundation

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func expect(_ condition: @autoclosure () throws -> Bool, _ details: String,
                    line: Int = #line) throws {
    guard try condition() else { throw CheckFailure(description: "Line \(line): \(details)") }
}

@main
@MainActor
struct Checks {
    static func main() throws {
        let checks: [(String, () throws -> Void)] = [
            ("Swing preserves the bar length", swing),
            ("Track rotations wrap", rotations),
            ("Project files round-trip and reject invalid values", projectFiles),
            ("Slider edits undo as a group and survive a relaunch", history),
            ("Playback pauses and rewinds", transport),
            ("WAV is stereo PCM and repeats cleanly", export),
            ("Muted exports are silent", mutedExport),
            ("Every synthesizer pitch can be auditioned", synthNotes)
        ]
        for (name, check) in checks {
            try check()
            print("PASS  \(name)")
        }
        print("\(checks.count) checks passed")
    }

    private static func swing() throws {
        for tempo in Project.tempoRange {
            for swing in [0, 14, 45] {
                let steps = (0..<Project.steps).map { LoopTiming.duration(of: $0, tempo: tempo, swing: swing) }
                try expect(steps.allSatisfy { $0 > 0 }, "A step must have a positive duration")
                try expect(steps.reduce(0, +) == LoopTiming.frame(at: 16, tempo: tempo, swing: 0),
                           "Swing must preserve bar length")
                try expect(LoopTiming.frame(at: 8, tempo: tempo, swing: swing)
                            == LoopTiming.frame(at: 8, tempo: tempo, swing: 0), "Half a bar stays on the grid")
            }
        }
        try expect(LoopTiming.duration(of: 0, tempo: 92, swing: 14)
                   > LoopTiming.duration(of: 1, tempo: 92, swing: 14), "Swing delays the offbeat")
    }

    private static func rotations() throws {
        var track = Track(steps: [1, 7, 15])
        track.rotate(clockwise: true)
        try expect(track == Track(steps: [0, 2, 8]), "Step 16 should wrap to step 1")
        track.rotate(clockwise: false)
        try expect(track == Track(steps: [1, 7, 15]), "Reverse rotation should restore the pattern")
    }

    private static func projectFiles() throws {
        for scene in Scene.allCases {
            try expect(try Project.decode(scene.project.encoded()) == scene.project, "Scene file did not round-trip")
        }
        var bad = Scene.moon.project
        bad.tracks.removeLast()
        try rejects(bad, with: .invalid)
        bad = Scene.moon.project
        bad.root = 12
        try rejects(bad, with: .invalid)
        bad = Scene.moon.project
        bad.formatVersion = 2
        try rejects(bad, with: .unsupportedVersion)
    }

    private static func rejects(_ project: Project, with expected: ProjectFileError) throws {
        let data = try project.encoded()
        do {
            _ = try Project.decode(data)
        } catch let error as ProjectFileError {
            try expect(error.errorDescription == expected.errorDescription, "Incorrect validation error")
            return
        }
        throw CheckFailure(description: "Accepted an invalid project")
    }

    private static func history() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("project.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let studio = Studio(autosaveURL: url)
        let before = studio.project
        studio.continuousEditing(true)
        studio.setTempo(110)
        studio.setTempo(126)
        studio.continuousEditing(false)
        try expect(studio.canUndo, "The tempo drag should be reversible")
        try expect(try Project.contents(of: url).tempo == 126, "The final drag value must be saved")

        studio.undo()
        try expect(studio.project == before && !studio.canUndo && studio.canRedo,
                   "One undo should revert the whole drag")
        studio.redo()
        try expect(Studio(autosaveURL: url).project.tempo == 126, "Relaunch should restore the autosave")
    }

    private static func transport() throws {
        let settings = MixSettings(Scene.moon.project)
        var synth = LoopSynth(bank: .shared, levels: settings.levels)
        let stepLength = LoopTiming.duration(of: 0, tempo: settings.tempo, swing: settings.swing)
        for _ in 0..<stepLength { _ = synth.next(settings, playing: true) }
        try expect(synth.step == 0, "The first note starts at step 1")
        synth.release()
        for _ in 0..<1_024 { _ = synth.next(settings, playing: false) }
        try expect(synth.step == 0, "Pause should freeze the clock")
        let silent = synth.next(settings, playing: false)
        try expect(silent.left == 0 && silent.right == 0, "Pause should fade to silence")
        _ = synth.next(settings, playing: true)
        try expect(synth.step == 1, "Playback should resume at the next step")
        synth.rewind()
        _ = synth.next(settings, playing: true)
        try expect(synth.step == 0, "Rewind should return to the first step")
    }

    private static func export() throws {
        let project = Scene.moon.project
        let framesPerBar = LoopTiming.frame(at: 16, tempo: project.tempo, swing: project.swing)
        let data = WaveFile.render(project, repeats: 2)
        try expect(data.count == 44 + 8 * framesPerBar, "Incorrect PCM payload size")

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try data.write(to: url)
        let wave = try AVAudioFile(forReading: url)
        try expect(wave.length == AVAudioFramePosition(2 * framesPerBar), "Incorrect file duration")
        try expect(wave.fileFormat.sampleRate == 48_000 && wave.fileFormat.channelCount == 2,
                   "Expected a 48 kHz stereo file")
        try expect(wave.fileFormat.commonFormat == .pcmFormatInt16, "Expected 16-bit PCM")

        try data.withUnsafeBytes { pcm in
            var peak = 0
            var worstDifference = 0
            for offset in stride(from: 44, to: 44 + framesPerBar * 4, by: 2) {
                let first = Int(Int16(littleEndian: pcm.loadUnaligned(fromByteOffset: offset, as: Int16.self)))
                let next = Int(Int16(littleEndian: pcm.loadUnaligned(fromByteOffset: offset + framesPerBar * 4, as: Int16.self)))
                peak = max(peak, abs(first))
                worstDifference = max(worstDifference, abs(first - next))
            }
            try expect(peak > 3_000 && peak < Int(Int16.max), "Audio should be audible and below full scale")
            try expect(worstDifference <= 1, "Adjacent exported bars should match")
        }
    }

    private static func mutedExport() throws {
        var project = Scene.beacon.project
        for instrument in Instrument.allCases { project[instrument].muted = true }
        let data = WaveFile.render(project, repeats: 1)
        try expect(data.dropFirst(44).allSatisfy { $0 == 0 }, "Muted tracks should render to zero")
    }

    private static func synthNotes() throws {
        let bank = SampleBank.shared
        for scale in Scale.allCases {
            for root in Project.roots.indices {
                var project = Scene.moon.project
                project.root = root
                project.scale = scale
                let mix = MixSettings(project)
                for step in 0..<Project.steps {
                    var synth = LoopSynth(bank: bank, levels: mix.levels)
                    for instrument in Instrument.allCases { synth.preview(instrument, step: step, settings: mix) }
                    let output = synth.next(mix, playing: false)
                    try expect(output.left.isFinite && output.right.isFinite, "Invalid oscillator output")
                }
            }
        }
    }
}
