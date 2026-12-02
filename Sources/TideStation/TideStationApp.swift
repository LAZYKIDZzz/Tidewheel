import SwiftUI

extension Notification.Name {
    static let openTideHelp = Notification.Name("TideStation.openHelp")
}

@main
struct TideStationApp: App {
    @StateObject private var studio = Studio()

    var body: some SwiftUI.Scene {
        Window("潮序", id: "studio") {
            StudioView(studio: studio)
        }
        .defaultSize(width: 1120, height: 785)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("新建空白工程", action: studio.blank)
                    .keyboardShortcut("n")
                Button("打开工程…", action: studio.openProject)
                    .keyboardShortcut("o")
                Button("存储工程…", action: studio.saveProject)
                    .keyboardShortcut("s")
                Divider()
                Button("导出 WAV…") { studio.exportWave(repeats: 4) }
                    .keyboardShortcut("e")
                    .disabled(studio.exporting)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("撤销", action: studio.undo)
                    .keyboardShortcut("z")
                    .disabled(!studio.canUndo)
                Button("重做", action: studio.redo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!studio.canRedo)
            }
            CommandGroup(replacing: .help) {
                Button("潮序使用指南") {
                    NotificationCenter.default.post(name: .openTideHelp, object: nil)
                }
            }
        }
    }
}
