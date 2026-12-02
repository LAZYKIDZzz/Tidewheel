import Combine
import SwiftUI

struct StudioView: View {
    @ObservedObject var studio: Studio
    @ViewState private var renaming = false
    @ViewState private var draftName = ""
    @ViewState private var showingHelp = false

    var body: some View {
        VStack(spacing: 13) {
            header

            HStack(alignment: .top, spacing: 14) {
                OrbitChart(project: studio.project, playing: studio.isPlaying, playhead: studio.playhead) {
                    studio.toggle($0, step: $1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                MixerView(studio: studio)
                    .frame(width: 288)
                    .frame(maxHeight: .infinity)
            }

            TransportView(studio: studio)
            footer
        }
        .padding(.horizontal, 22)
        .padding(.top, 29)
        .padding(.bottom, 12)
        .frame(minWidth: 890, minHeight: 680)
        .background(Theme.shell)
        .preferredColorScheme(.light)
        .task(id: studio.isPlaying) {
            guard studio.isPlaying else { return }
            while !Task.isCancelled {
                studio.tick()
                try? await Task.sleep(for: .milliseconds(33))
            }
        }
        .onDisappear { studio.stop() }
        .alert("重命名工程", isPresented: $renaming) {
            TextField("工程名称", text: $draftName)
            Button("取消", role: .cancel) {}
            Button("保存") { studio.rename(draftName) }
                .keyboardShortcut(.defaultAction)
                .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .sheet(isPresented: $showingHelp) {
            HelpView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openTideHelp)) { _ in showingHelp = true }
    }

    private var header: some View {
        HStack(spacing: 12) {
            TidewheelMark().frame(width: 41, height: 41)

            VStack(alignment: .leading, spacing: 2) {
                Text("潮序 · Tidewheel")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                Text("环形音序器")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()

            HStack(spacing: 5) {
                smallButton("撤销", symbol: "arrow.uturn.backward", action: studio.undo)
                    .disabled(!studio.canUndo)
                smallButton("重做", symbol: "arrow.uturn.forward", action: studio.redo)
                    .disabled(!studio.canRedo)
            }

            Menu {
                Button("新建空白工程", action: studio.blank)
                Button("重命名工程…") {
                    draftName = studio.project.name
                    renaming = true
                }
                Divider()
                Button("打开工程…", action: studio.openProject)
                Button("存储工程…", action: studio.saveProject)
            } label: {
                Label("工程", systemImage: "folder")
            }
            .toolbarMenu()

            Menu {
                ForEach([1, 4, 8, 16], id: \.self) { count in
                    Button("\(count) 小节") { studio.exportWave(repeats: count) }
                }
            } label: {
                Label(studio.exporting ? "正在导出" : "导出 WAV", systemImage: "arrow.down.to.line")
            }
            .toolbarMenu()
            .disabled(studio.exporting)
            .help("导出可循环播放的立体声 WAV")
        }
    }

    private func smallButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 32, height: 32)
        }
        .buttonStyle(SurfaceButton())
        .accessibilityLabel(title)
        .help(title)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            let message = studio.message
            Image(systemName: message?.warning == true ? "exclamationmark.circle" : "internaldrive")
                .accessibilityHidden(true)
            Text(message?.text ?? "工程自动保存在此 Mac")
            Spacer()
            Button {
                showingHelp = true
            } label: {
                Label("使用指南", systemImage: "questionmark.circle")
            }
            .buttonStyle(.plain)
            .help("查看操作与快捷键")
        }
        .font(.system(size: 11))
        .foregroundStyle(studio.message?.warning == true ? Theme.warning : Theme.secondary)
        .padding(.horizontal, 2)
    }
}

private struct MixerView: View {
    @ObservedObject var studio: Studio
    @ViewState private var choosingScene = false

    private var activeScene: Scene? { Scene.allCases.first { $0.project == studio.project } }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("场景").sectionTitle()
            sceneMenu

            Divider().overlay(Theme.line)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("音轨").sectionTitle()
                    Spacer()
                    Text("由外到内")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.secondary)
                }
                .padding(.bottom, 3)

                ForEach(Instrument.allCases) { instrument in
                    trackRow(instrument)
                    if instrument != .mist { Divider().overlay(Theme.line.opacity(0.58)) }
                }
            }

            Spacer(minLength: 1)

            Divider().overlay(Theme.line)
            HStack {
                Text("调性").sectionTitle()
                Spacer()
                Menu {
                    ForEach(Project.roots.indices, id: \.self) { root in
                        Button { studio.setRoot(root) } label: {
                            if studio.project.root == root {
                                Label(Project.roots[root], systemImage: "checkmark")
                            } else {
                                Text(Project.roots[root])
                            }
                        }
                    }
                } label: {
                    selector(Project.roots[studio.project.root], min: 38)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("主音 \(Project.roots[studio.project.root])")
                .help("主音")

                Menu {
                    ForEach(Scale.allCases) { scale in
                        Button { studio.setScale(scale) } label: {
                            if scale == studio.project.scale {
                                Label(scale.name, systemImage: "checkmark")
                            } else {
                                Text(scale.name)
                            }
                        }
                    }
                } label: {
                    selector(studio.project.scale.name, min: 55)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("音阶 \(studio.project.scale.name)")
                .help("音阶")
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity)
        .background(Theme.paper, in: RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(Theme.line, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var sceneMenu: some View {
        Button {
            choosingScene.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: activeScene?.symbol ?? "waveform.path")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.green)
                    .frame(width: 34, height: 34)
                    .background(Color(rgb: 0xDCE8DF), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(activeScene?.name ?? "自定义工程")
                        .font(.system(size: 13, weight: .semibold))
                    Text("切换场景")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
            }
            .foregroundStyle(Theme.ink)
            .padding(8)
        }
        .buttonStyle(SurfaceButton())
        .background(Theme.shell.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel("场景，\(activeScene?.name ?? "自定义工程")")
        .popover(isPresented: $choosingScene, arrowEdge: .leading) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Scene.allCases) { scene in
                    Button {
                        studio.load(scene)
                        choosingScene = false
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: scene.symbol)
                                .foregroundStyle(Theme.green)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(scene.name).font(.system(size: 12, weight: .semibold))
                                Text(scene.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.secondary)
                            }
                            Spacer(minLength: 5)
                            if scene == activeScene {
                                Image(systemName: "checkmark").foregroundStyle(Theme.green)
                            }
                            Text("\(scene.project.tempo) BPM")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(Theme.secondary)
                        }
                        .padding(8)
                    }
                    .buttonStyle(SurfaceButton())
                }
                Button {
                    studio.blank()
                    choosingScene = false
                } label: {
                    Label("新建空白工程", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .buttonStyle(SurfaceButton())
            }
            .frame(width: 248)
            .padding(11)
            .background(Theme.paper)
        }
    }

    private func trackRow(_ instrument: Instrument) -> some View {
        let track = studio.project[instrument]
        return VStack(spacing: 6) {
            HStack(spacing: 9) {
                Button { studio.audition(instrument) } label: {
                    Image(systemName: instrument.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(instrument.dark)
                        .frame(width: 30, height: 30)
                        .background(instrument.light.opacity(0.40), in: Circle())
                        .opacity(track.muted ? 0.48 : 1)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(studio.isPlaying || track.muted || track.volume == 0)
                .accessibilityLabel("试听\(instrument.name)")
                .help("试听\(instrument.name)")

                VStack(alignment: .leading, spacing: 2) {
                    Text(instrument.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text(instrument.description)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.secondary)
                }

                Spacer()

                Button { studio.toggleMute(instrument) } label: {
                    Image(systemName: track.muted ? "speaker.slash.fill" : "speaker.wave.1")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(track.muted ? Theme.warning : Theme.secondary)
                        .frame(width: 25, height: 25)
                        .background(track.muted ? Theme.warning.opacity(0.09) : .clear,
                                    in: RoundedRectangle(cornerRadius: 5))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(track.muted ? "取消静音\(instrument.name)" : "静音\(instrument.name)")
                .help(track.muted ? "取消静音" : "静音")

                Menu {
                    Button("顺时针移一格") { studio.rotate(instrument, clockwise: true) }
                    Button("逆时针移一格") { studio.rotate(instrument, clockwise: false) }
                    Divider()
                    Button("清空此轨") { studio.clear(instrument) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 21, height: 25)
                        .contentShape(.rect)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("\(instrument.name)轨道操作")
            }

            HStack(spacing: 7) {
                Slider(
                    value: Binding(get: { Double(studio.project[instrument].volume) },
                                   set: { studio.setVolume(Int($0.rounded()), for: instrument) }),
                    in: 0...100, onEditingChanged: studio.continuousEditing
                )
                .controlSize(.mini)
                .tint(instrument.dark)
                .accessibilityLabel("\(instrument.name)音量")
                .accessibilityValue("\(track.volume)%")

                Text("\(track.volume)%")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 31, alignment: .trailing)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 39)
        }
        .padding(.vertical, 4)
    }

    private func selector(_ label: String, min: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(label)
            Spacer(minLength: 0)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 7)
        .frame(minWidth: min, minHeight: 28)
        .background(Theme.shell.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line, lineWidth: 1) }
    }
}

private struct TransportView: View {
    @ObservedObject var studio: Studio

    var body: some View {
        HStack(spacing: 15) {
            HStack(spacing: 7) {
                Button(action: studio.togglePlayback) {
                    Label(studio.isPlaying ? "暂停" : "播放", systemImage: studio.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 95, height: 39)
                }
                .buttonStyle(SurfaceButton(filled: true))
                .keyboardShortcut(.space, modifiers: [])
                .help(studio.isPlaying ? "暂停（空格）" : "播放（空格）")

                Button(action: studio.stop) {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 35, height: 39)
                }
                .buttonStyle(SurfaceButton())
                .accessibilityLabel("停止并回到开头")
                .help("停止并回到开头")
                .disabled(!studio.isPlaying && studio.playhead == nil)
            }

            Rectangle().fill(Theme.line).frame(width: 1, height: 29)
            slider(
                "速度", reading: "\(studio.project.tempo) BPM",
                value: Binding(get: { Double(studio.project.tempo) }, set: { studio.setTempo(Int($0.rounded())) }),
                range: Double(Project.tempoRange.lowerBound)...Double(Project.tempoRange.upperBound)
            )
            Rectangle().fill(Theme.line).frame(width: 1, height: 29)
            slider(
                "摇摆", reading: "\(studio.project.swing)%",
                value: Binding(get: { Double(studio.project.swing) }, set: { studio.setSwing(Int($0.rounded())) }),
                range: Double(Project.swingRange.lowerBound)...Double(Project.swingRange.upperBound)
            )
            .help("推迟偶数步，让节奏有长短变化")

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Text("空格")
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Theme.shell, in: RoundedRectangle(cornerRadius: 4))
                Text("播放 / 暂停")
                    .font(.system(size: 10))
            }
            .foregroundStyle(Theme.secondary)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private func slider(_ label: String, reading: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(label).font(.system(size: 11, weight: .semibold))
                Spacer()
                Text(reading)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            .foregroundStyle(Theme.ink)
            .accessibilityHidden(true)

            Slider(value: value, in: range, onEditingChanged: studio.continuousEditing)
                .controlSize(.mini)
                .tint(Theme.green)
                .accessibilityLabel(label)
                .accessibilityValue(reading)
        }
        .frame(minWidth: 92, idealWidth: 125, maxWidth: 165)
    }
}

private struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 10) {
                TidewheelMark().frame(width: 44, height: 44)
                Text("潮序使用指南")
                    .font(.system(size: 24, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            Text("从「场景」选择一段循环，再按空格播放。圆点从 01 开始顺时针扫过一圈，每圈是一小节。")
            Text("点击圆点可加入或移除声音。音轨从外到内对应低潮、碎浪、浮标和雾层。暂停时，可以点击音轨图标试听。")
            Text("拖动摇摆滑块可推迟偶数步。用音轨旁的菜单移动或清空这一轨。")
            Divider()
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
                shortcut("空格", "播放或暂停")
                shortcut("⌘ Z / ⇧ ⌘ Z", "撤销或重做")
                shortcut("⌘ O / ⌘ S", "打开或存储工程")
                shortcut("⌘ E", "导出四小节 WAV")
            }
            Divider()
            HStack {
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(Theme.ink)
        .frame(width: 370, alignment: .leading)
        .padding(25)
        .background(Theme.paper)
    }

    private func shortcut(_ key: String, _ action: String) -> some View {
        GridRow {
            Text(key).font(.system(size: 12, weight: .medium, design: .monospaced)).foregroundStyle(Theme.secondary)
            Text(action)
        }
    }
}

private extension Text {
    func sectionTitle() -> some View {
        font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

private extension View {
    func toolbarMenu() -> some View {
        menuStyle(.borderlessButton)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Theme.ink)
            .fixedSize()
            .padding(.horizontal, 7)
            .frame(height: 32)
            .background(Theme.paper.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
