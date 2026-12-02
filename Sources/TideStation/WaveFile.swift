import Foundation

enum WaveFile {
    static func render(_ project: Project, repeats: Int, bank: SampleBank = .shared) -> Data {
        let mix = MixSettings(project)
        let bar = LoopTiming.frame(at: Project.steps, tempo: project.tempo, swing: project.swing)
        let frameCount = bar * repeats
        let audioBytes = frameCount * 4

        var data = Data()
        data.reserveCapacity(44 + audioBytes)
        data.append(contentsOf: "RIFF".utf8)
        data.appendLE(UInt32(36 + audioBytes))
        data.append(contentsOf: "WAVEfmt ".utf8)
        data.appendLE(UInt32(16))
        data.appendLE(UInt16(1))
        data.appendLE(UInt16(2))
        data.appendLE(UInt32(LoopTiming.sampleRate))
        data.appendLE(UInt32(LoopTiming.sampleRate * 4))
        data.appendLE(UInt16(4))
        data.appendLE(UInt16(16))
        data.append(contentsOf: "data".utf8)
        data.appendLE(UInt32(audioBytes))
        data.count = 44 + audioBytes

        var synth = LoopSynth(bank: bank, levels: mix.levels)
        // Let notes from the end of the previous bar ring into the exported first bar.
        for _ in 0..<bar { _ = synth.next(mix, playing: true) }
        data.withUnsafeMutableBytes { bytes in
            for frame in 0..<frameCount {
                let sample = synth.next(mix, playing: true)
                let offset = 44 + 4 * frame
                bytes.storeBytes(of: pcm(sample.left), toByteOffset: offset, as: Int16.self)
                bytes.storeBytes(of: pcm(sample.right), toByteOffset: offset + 2, as: Int16.self)
            }
        }
        return data
    }

    private static func pcm(_ sample: Float) -> Int16 {
        Int16((max(-1, min(1, sample)) * Float(Int16.max)).rounded()).littleEndian
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
