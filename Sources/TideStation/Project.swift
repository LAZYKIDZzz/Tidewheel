import Foundation

enum Instrument: Int, CaseIterable, Identifiable, Sendable {
    case undertow, ripple, buoy, mist

    var id: Self { self }

    var name: String {
        switch self {
        case .undertow: "低潮"
        case .ripple: "碎浪"
        case .buoy: "浮标"
        case .mist: "雾层"
        }
    }

    var description: String {
        switch self {
        case .undertow: "低音脉冲"
        case .ripple: "噪声打击"
        case .buoy: "玻璃钟音"
        case .mist: "合成和弦"
        }
    }

    var symbol: String {
        switch self {
        case .undertow: "waveform"
        case .ripple: "drop"
        case .buoy: "sparkle"
        case .mist: "cloud.fog"
        }
    }
}

enum Scale: String, Codable, CaseIterable, Identifiable, Sendable {
    case minor, dorian, major

    var id: Self { self }

    var name: String {
        switch self {
        case .minor: "小调"
        case .dorian: "多利亚"
        case .major: "大调"
        }
    }

    func semitone(for degree: Int) -> Int {
        let octave = degree < 0 ? (degree - 6) / 7 : degree / 7
        switch degree - octave * 7 {
        case 0: return octave * 12
        case 1: return octave * 12 + 2
        case 2: return octave * 12 + (self == .major ? 4 : 3)
        case 3: return octave * 12 + 5
        case 4: return octave * 12 + 7
        case 5: return octave * 12 + (self == .minor ? 8 : 9)
        default: return octave * 12 + (self == .major ? 11 : 10)
        }
    }
}

struct Track: Codable, Equatable, Sendable {
    var pattern: UInt16 = 0
    var volume = 75
    var muted = false

    init(steps: [Int] = [], volume: Int = 75, muted: Bool = false) {
        for step in steps { pattern |= Self.bit(step) }
        self.volume = volume
        self.muted = muted
    }

    static func bit(_ step: Int) -> UInt16 { UInt16(1) << step }

    func contains(_ step: Int) -> Bool { pattern & Self.bit(step) != 0 }

    mutating func toggle(_ step: Int) { pattern ^= Self.bit(step) }

    mutating func rotate(clockwise: Bool) {
        pattern = clockwise ? (pattern << 1) | (pattern >> 15) : (pattern >> 1) | (pattern << 15)
    }
}

struct Project: Codable, Equatable, Sendable {
    static let steps = 16
    static let tempoRange = 55...160
    static let swingRange = 0...45
    static let maximumNameLength = 32
    static let roots = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]

    var formatVersion = 1
    var name: String
    var tempo = 92
    var swing = 12
    var root = 2
    var scale: Scale = .minor
    var tracks: [Track] = [.init(volume: 84), .init(volume: 64), .init(volume: 74), .init(volume: 55)]

    subscript(_ instrument: Instrument) -> Track {
        get { tracks[instrument.rawValue] }
        set { tracks[instrument.rawValue] = newValue }
    }

    var noteCount: Int { tracks.reduce(0) { $0 + $1.pattern.nonzeroBitCount } }

    static let blank = Project(name: "空白工程")

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func contents(of url: URL) throws -> Project {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize, size <= 65_536 else {
            throw ProjectFileError.invalid
        }
        return try decode(Data(contentsOf: url))
    }

    static func decode(_ data: Data) throws -> Project {
        guard let project = try? JSONDecoder().decode(Project.self, from: data) else {
            throw ProjectFileError.invalid
        }
        guard project.formatVersion == 1 else { throw ProjectFileError.unsupportedVersion }
        guard !project.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              project.name.count <= maximumNameLength, !project.name.contains(where: \.isNewline),
              tempoRange.contains(project.tempo), swingRange.contains(project.swing),
              roots.indices.contains(project.root), project.tracks.count == Instrument.allCases.count,
              project.tracks.allSatisfy({ (0...100).contains($0.volume) }) else {
            throw ProjectFileError.invalid
        }
        return project
    }
}

enum ProjectFileError: LocalizedError {
    case invalid, unsupportedVersion

    var errorDescription: String? {
        switch self {
        case .invalid: "无法读取此工程。请选择由潮序保存的 JSON 文件。"
        case .unsupportedVersion: "此工程的文件版本不受支持。"
        }
    }
}

enum Scene: String, CaseIterable, Identifiable {
    case moon, beacon, rain, still

    var id: Self { self }

    var name: String {
        switch self {
        case .moon: "月下回声"
        case .beacon: "灯塔信号"
        case .rain: "入夜骤雨"
        case .still: "静水"
        }
    }

    var symbol: String {
        switch self {
        case .moon: "moon"
        case .beacon: "light.beacon.max"
        case .rain: "cloud.rain"
        case .still: "water.waves"
        }
    }

    var subtitle: String {
        switch self {
        case .moon: "深低音与零星的玻璃钟声"
        case .beacon: "规律的脉冲与来回闪烁的钟音"
        case .rain: "密集的碎拍与反拍上的亮点"
        case .still: "稀疏的节拍与缓慢交叠的和弦"
        }
    }

    var project: Project {
        switch self {
        case .moon:
            Project(name: name, tempo: 92, swing: 14, root: 2, scale: .minor, tracks: [
                Track(steps: [0, 4, 7, 8, 12], volume: 84),
                Track(steps: [2, 4, 6, 10, 12, 15], volume: 58),
                Track(steps: [0, 3, 6, 8, 11, 14], volume: 75),
                Track(steps: [0, 8, 13], volume: 56)
            ])
        case .beacon:
            Project(name: name, tempo: 116, swing: 5, root: 9, scale: .dorian, tracks: [
                Track(steps: [0, 4, 8, 12], volume: 83),
                Track(steps: [2, 3, 6, 10, 11, 14], volume: 74),
                Track(steps: [0, 2, 4, 7, 8, 10, 14, 15], volume: 70),
                Track(steps: [0, 6, 12], volume: 46)
            ])
        case .rain:
            Project(name: name, tempo: 132, swing: 29, root: 4, scale: .minor, tracks: [
                Track(steps: [0, 3, 7, 9, 12, 14], volume: 83),
                Track(steps: [1, 2, 4, 6, 7, 8, 10, 11, 12, 14, 15], volume: 79),
                Track(steps: [2, 5, 9, 11, 14], volume: 75),
                Track(steps: [0, 9], volume: 58)
            ])
        case .still:
            Project(name: name, tempo: 72, swing: 0, root: 5, scale: .major, tracks: [
                Track(steps: [0, 8], volume: 56),
                Track(steps: [6, 14], volume: 43),
                Track(steps: [0, 5, 10, 15], volume: 71),
                Track(steps: [0, 4, 8, 12], volume: 72)
            ])
        }
    }
}
