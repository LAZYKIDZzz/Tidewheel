import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class Studio: ObservableObject {
    struct Message: Equatable {
        let text: String
        var warning = false
    }

    @Published private(set) var project: Project
    @Published private(set) var isPlaying = false
    @Published private(set) var playhead: Int?
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published private(set) var message: Message?
    @Published private(set) var exporting = false

    private var audio: LiveAudio?
    private let autosaveURL: URL
    private var past: [Project] = []
    private var future: [Project] = []
    private var continuousChange: Project?
    private var messageTask: Task<Void, Never>?

    init(autosaveURL: URL = Studio.autosaveLocation()) {
        self.autosaveURL = autosaveURL
        do {
            project = try Project.contents(of: autosaveURL)
        } catch {
            project = Scene.moon.project
            if FileManager.default.fileExists(atPath: autosaveURL.path) {
                message = Message(text: "上次的工程无法读取，已打开月下回声。", warning: true)
            }
        }
    }

    nonisolated private static func autosaveLocation() -> URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("TideStation", isDirectory: true).appendingPathComponent("project.json")
    }

    func tick() {
        guard isPlaying, let audio else { return }
        if !audio.running {
            audio.setPlaying(false)
            isPlaying = false
            notify("音频输出已中断。点击播放重试。", warning: true)
            return
        }
        if let next = audio.step, next != playhead { playhead = next }
    }

    func togglePlayback() {
        if isPlaying {
            audio?.setPlaying(false)
            isPlaying = false
            return
        }

        do {
            try startAudio().setPlaying(true)
            isPlaying = true
        } catch {
            notify("无法启动音频。请检查 Mac 的声音输出。", warning: true)
        }
    }

    func stop() {
        audio?.setPlaying(false, rewind: true)
        isPlaying = false
        playhead = nil
    }

    func toggle(_ instrument: Instrument, step: Int) {
        var next = project
        next[instrument].toggle(step)
        edit(next)
        if !isPlaying && project[instrument].contains(step) { audition(instrument, step: step) }
    }

    func audition(_ instrument: Instrument, step: Int = 0) {
        guard !isPlaying, !project[instrument].muted, project[instrument].volume > 0 else { return }
        do {
            try startAudio().preview(instrument, step: step)
        } catch {
            notify("无法试听。请检查 Mac 的声音输出。", warning: true)
        }
    }

    func toggleMute(_ instrument: Instrument) {
        var next = project
        next[instrument].muted.toggle()
        edit(next)
    }

    func setVolume(_ volume: Int, for instrument: Instrument) {
        var next = project
        next[instrument].volume = volume
        edit(next)
    }

    func clear(_ instrument: Instrument) {
        var next = project
        next[instrument].pattern = 0
        edit(next)
    }

    func rotate(_ instrument: Instrument, clockwise: Bool) {
        var next = project
        next[instrument].rotate(clockwise: clockwise)
        edit(next)
    }

    func setTempo(_ tempo: Int) {
        var next = project
        next.tempo = min(Project.tempoRange.upperBound, max(Project.tempoRange.lowerBound, tempo))
        edit(next)
    }

    func setSwing(_ swing: Int) {
        var next = project
        next.swing = swing
        edit(next)
    }

    func setRoot(_ root: Int) {
        var next = project
        next.root = root
        edit(next)
    }

    func setScale(_ scale: Scale) {
        var next = project
        next.scale = scale
        edit(next)
    }

    func rename(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isNewline) else { return }
        var next = project
        next.name = String(trimmed.prefix(Project.maximumNameLength))
        edit(next)
    }

    func load(_ scene: Scene) { edit(scene.project) }
    func blank() { edit(.blank) }

    func continuousEditing(_ editing: Bool) {
        if editing {
            continuousChange = project
        } else if let original = continuousChange {
            continuousChange = nil
            if project != original {
                record(original)
                persist()
            }
        }
    }

    func undo() {
        continuousEditing(false)
        guard let previous = past.popLast() else { return }
        future.append(project)
        replace(with: previous)
        updateHistory()
        persist()
    }

    func redo() {
        continuousEditing(false)
        guard let next = future.popLast() else { return }
        past.append(project)
        replace(with: next)
        updateHistory()
        persist()
    }

    func openProject() {
        let panel = NSOpenPanel()
        panel.title = "打开潮序工程"
        panel.prompt = "打开"
        panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = false
        show(panel) { [weak self] url in
            guard let self else { return }
            do {
                edit(try Project.contents(of: url))
                notify("已打开工程")
            } catch {
                notify(error.localizedDescription, warning: true)
            }
        }
    }

    func saveProject() {
        let snapshot = project
        let panel = savePanel(type: .json, title: "存储工程", name: fileName(for: snapshot))
        show(panel) { [weak self] url in
            guard let self else { return }
            do {
                try snapshot.encoded().write(to: url, options: .atomic)
                notify("工程已存储")
            } catch {
                notify("无法存储工程。请尝试选择其他位置。", warning: true)
            }
        }
    }

    func exportWave(repeats: Int) {
        guard !exporting else { return }
        let snapshot = project
        let panel = savePanel(type: .wav, title: "导出 WAV", name: fileName(for: snapshot))
        show(panel) { [weak self] url in
            guard let self else { return }
            exporting = true
            Task {
                do {
                    try await Task.detached(priority: .userInitiated) {
                        try WaveFile.render(snapshot, repeats: repeats).write(to: url, options: .atomic)
                    }.value
                    self.notify("已导出 \(repeats) 小节 WAV")
                } catch {
                    self.notify("无法导出 WAV。请尝试选择其他位置。", warning: true)
                }
                self.exporting = false
            }
        }
    }

    private func edit(_ next: Project) {
        guard next != project else { return }
        if continuousChange == nil { record(project) }
        replace(with: next)
        if continuousChange == nil { persist() }
    }

    private func replace(with next: Project) {
        project = next
        audio?.update(next)
    }

    private func startAudio() throws -> LiveAudio {
        let output = audio ?? LiveAudio(project: project)
        try output.start()
        audio = output
        return output
    }

    private func record(_ original: Project) {
        past.append(original)
        if past.count > 80 { past.removeFirst() }
        future.removeAll()
        updateHistory()
    }

    private func updateHistory() {
        canUndo = !past.isEmpty
        canRedo = !future.isEmpty
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: autosaveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try project.encoded().write(to: autosaveURL, options: .atomic)
        } catch {
            notify("自动保存失败。可从「工程」菜单手动存储。", warning: true, persistent: true)
        }
    }

    private func notify(_ text: String, warning: Bool = false, persistent: Bool = false) {
        messageTask?.cancel()
        message = Message(text: text, warning: warning)
        if !persistent {
            messageTask = Task {
                try? await Task.sleep(for: .seconds(warning ? 6 : 3))
                if !Task.isCancelled { message = nil }
            }
        }
    }

    private func fileName(for project: Project) -> String {
        project.name.replacingOccurrences(of: "/", with: "／").replacingOccurrences(of: ":", with: "：")
    }

    private func savePanel(type: UTType, title: String, name: String) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = title
        panel.prompt = title
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name + "." + (type.preferredFilenameExtension ?? "")
        panel.canCreateDirectories = true
        return panel
    }

    private func show(_ panel: NSSavePanel, selection: @escaping (URL) -> Void) {
        let completion: (NSApplication.ModalResponse) -> Void = { response in
            if response == .OK, let url = panel.url { selection(url) }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: completion)
        } else {
            panel.begin(completionHandler: completion)
        }
    }
}
