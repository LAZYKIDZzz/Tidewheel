import SwiftUI

struct OrbitChart: View {
    let project: Project
    let playing: Bool
    let playhead: Int?
    let toggle: (Instrument, Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(project.name)
                        .font(.custom("Songti SC", size: 38, relativeTo: .largeTitle).weight(.semibold))
                        .tracking(0.5)
                        .foregroundStyle(Theme.chartText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.58)
                        .accessibilityAddTraits(.isHeader)
                    Text(Scene.allCases.first { $0.project == project }?.subtitle ?? "四条音轨 · 一小节循环")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.chartNote)
                }
                Spacer(minLength: 0)
                HStack(spacing: 7) {
                    Circle().fill(playing ? Theme.lime : Theme.chartNote.opacity(0.75))
                        .frame(width: 6, height: 6)
                    Text(playing ? "播放中" : (playhead == nil ? "待播放" : "已暂停"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.chartText)
                        .fixedSize()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.chartNote.opacity(0.10), in: Capsule())
                .padding(.top, 3)
            }
            .padding(.horizontal, 24)
            .padding(.top, 19)
            .padding(.bottom, 1)

            OrbitPlot(tracks: project.tracks, playhead: playhead, playing: playing, toggle: toggle)
                .padding(.horizontal, 9)

            HStack(spacing: 9) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
                Text("从 01 顺时针播放，点击圆点编辑")
                    .font(.system(size: 11))
                Spacer()
                Text("\(project.noteCount) / 64")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .accessibilityLabel("已点亮 \(project.noteCount) 个音符")
            }
            .foregroundStyle(Theme.chartNote)
            .padding(.horizontal, 24)
            .padding(.bottom, 17)
        }
        .background {
            ZStack {
                Theme.sea
                SeaContours()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

private struct OrbitGeometry {
    let center: CGPoint
    let radius: CGFloat

    init(_ size: CGSize) {
        center = CGPoint(x: size.width / 2, y: size.height / 2)
        radius = max(48, min(size.width, size.height) / 2 - 32)
    }

    func radius(for instrument: Instrument) -> CGFloat {
        radius * (1 - CGFloat(instrument.rawValue) * 0.207)
    }

    func angle(at step: Double) -> Double { .pi * (step / 8 - 0.5) }

    func position(of step: Double, radius: CGFloat) -> CGPoint {
        let angle = angle(at: step)
        return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }

    func circle(radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

private struct OrbitPlot: View {
    let tracks: [Track]
    let playhead: Int?
    let playing: Bool
    let toggle: (Instrument, Int) -> Void

    var body: some View {
        GeometryReader { proxy in
            let geometry = OrbitGeometry(proxy.size)
            ZStack(alignment: .topLeading) {
                OrbitGrid(geometry: geometry, position: playhead, playing: playing)
                    .accessibilityHidden(true)

                VStack(spacing: 0) {
                    Text(String(format: "%02d", (playhead ?? 0) + 1))
                        .font(.system(size: geometry.radius * 0.217, weight: .light, design: .monospaced))
                        .foregroundStyle(playing ? Theme.lime : Theme.chartText)
                        .minimumScaleFactor(0.6)
                    Text("/ 16")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.chartNote)
                }
                .frame(width: geometry.radius * 0.65)
                .position(geometry.center)
                .accessibilityLabel("第 \((playhead ?? 0) + 1) 步，共 16 步")

                ForEach(Instrument.allCases) { instrument in
                    let track = tracks[instrument.rawValue]
                    ForEach(0..<Project.steps, id: \.self) { step in
                        let enabled = track.contains(step)
                        let size = min(28, geometry.radius * 0.14)
                        Button {
                            toggle(instrument, step)
                        } label: {
                            Color.clear.frame(width: size, height: size)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(OrbitCellStyle(
                            color: instrument.light,
                            enabled: enabled,
                            muted: track.muted,
                            current: step == playhead,
                            accented: step.isMultiple(of: 4)
                        ))
                        .position(geometry.position(of: Double(step), radius: geometry.radius(for: instrument)))
                        .accessibilityLabel("\(instrument.name)，第 \(step + 1) 步")
                        .accessibilityValue(enabled ? "已点亮" : "未点亮")
                        .accessibilityAddTraits(enabled ? .isSelected : [])
                        .help("\(instrument.name) / 第 \(step + 1) 步 / \(enabled ? "点击熄灭" : "点击点亮")")
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("环形音序图")
    }
}

private struct OrbitCellStyle: ButtonStyle {
    let color: Color
    let enabled: Bool
    let muted: Bool
    let current: Bool
    let accented: Bool

    func makeBody(configuration: Configuration) -> some View {
        Cell(configuration: configuration, style: self)
    }

    private struct Cell: View {
        let configuration: Configuration
        let style: OrbitCellStyle
        @ViewState private var hover = false

        var body: some View {
            let dot: CGFloat = style.enabled ? (style.accented ? 14 : 11) : (style.accented ? 6 : 4.5)
            let strength = style.muted ? 0.28 : 1.0
            configuration.label
                .overlay {
                    if style.current || hover {
                        Circle()
                            .strokeBorder(style.color.opacity(hover ? 0.75 : 0.45), lineWidth: 1)
                            .frame(width: style.enabled ? 24 : 19, height: style.enabled ? 24 : 19)
                            .allowsHitTesting(false)
                    }

                    Circle()
                        .fill(style.color.opacity(style.enabled ? strength : (hover ? 0.60 : 0.21)))
                        .frame(width: dot, height: dot)
                        .shadow(color: style.enabled && !style.muted ? style.color.opacity(style.current ? 0.62 : 0.25) : .clear, radius: 5)
                        .scaleEffect(configuration.isPressed ? 0.73 : 1)
                        .allowsHitTesting(false)
                }
                .onHover { hover = $0 }
        }
    }
}

private struct OrbitGrid: View {
    let geometry: OrbitGeometry
    let position: Int?
    let playing: Bool

    var body: some View {
        Canvas { context, _ in
            let g = geometry
            let outer = g.radius + 13
            context.stroke(g.circle(radius: outer), with: .color(Theme.chartNote.opacity(0.33)), lineWidth: 1)
            context.fill(g.circle(radius: g.radius * 0.315), with: .color(Theme.deep.opacity(0.82)))
            context.stroke(g.circle(radius: g.radius * 0.315), with: .color(Theme.chartNote.opacity(0.24)), lineWidth: 1)

            for instrument in Instrument.allCases {
                let radius = g.radius(for: instrument)
                context.stroke(g.circle(radius: radius), with: .color(instrument.light.opacity(0.21)), lineWidth: 1)
                if instrument != .mist {
                    let midway = radius - g.radius * 0.102
                    context.stroke(g.circle(radius: midway), with: .color(Theme.chartNote.opacity(0.095)),
                                   style: StrokeStyle(lineWidth: 1, dash: [1, 4]))
                }
            }

            for i in 0..<Project.steps {
                let major = i.isMultiple(of: 4)
                var ray = Path()
                ray.move(to: g.position(of: Double(i), radius: g.radius * 0.321))
                ray.addLine(to: g.position(of: Double(i), radius: outer + (major ? 5 : 2)))
                context.stroke(ray, with: .color(Theme.chartNote.opacity(major ? 0.21 : 0.10)),
                               style: StrokeStyle(lineWidth: 1, dash: major ? [] : [2, 5]))
                var text = context.resolve(Text(String(format: "%02d", i + 1))
                    .font(.system(size: major ? 10 : 9, weight: major ? .semibold : .regular, design: .monospaced)))
                text.shading = .color(major || i == position ? Theme.chartText : Theme.chartNote)
                context.draw(text, at: g.position(of: Double(i), radius: outer + 13))
            }

            if let position {
                let step = Double(position)
                let color = Theme.lime.opacity(playing ? 1 : 0.48)
                let edge = outer + 1
                var sweep = Path()
                sweep.move(to: g.position(of: step - 0.57, radius: g.radius * 0.322))
                sweep.addLine(to: g.position(of: step - 0.57, radius: edge))
                sweep.addArc(center: g.center, radius: edge,
                             startAngle: .radians(g.angle(at: step - 0.57)),
                             endAngle: .radians(g.angle(at: step)),
                             clockwise: false)
                sweep.addLine(to: g.position(of: step, radius: g.radius * 0.322))
                sweep.closeSubpath()
                context.fill(sweep, with: .color(color.opacity(0.15)))

                var cursor = Path()
                cursor.move(to: g.position(of: step, radius: g.radius * 0.322))
                cursor.addLine(to: g.position(of: step, radius: edge))
                context.stroke(cursor, with: .color(color.opacity(0.75)), lineWidth: 1)
                let point = g.position(of: step, radius: edge)
                context.fill(Path(ellipseIn: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)),
                             with: .color(color))
            }
        }
    }
}

private struct SeaContours: View {
    var body: some View {
        Canvas { context, size in
            var grid = Path()
            for x in stride(from: 20.0, to: size.width, by: 20) {
                for y in stride(from: 20.0, to: size.height, by: 20) {
                    grid.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                }
            }
            context.fill(grid, with: .color(Theme.chartNote.opacity(0.145)))

            // A pair of bathymetric contours frame the flat instrument grid.
            for side in 0..<2 {
                let origin = CGPoint(x: size.width * (side == 0 ? 0.03 : 1.04), y: size.height * (side == 0 ? 0.88 : 0.06))
                let base = min(size.width, size.height) * 0.115
                for index in 0..<9 {
                    let radius = base + CGFloat(index) * 16
                    var contour = Path()
                    for point in 0...120 {
                        let angle = Double(point) * .pi / 60
                        let deform = 1 + 0.19 * sin(3 * angle + 0.43 * Double(side)) + 0.08 * cos(5 * angle + Double(index) * 0.12)
                        let x = origin.x + cos(angle) * radius * deform * 1.05
                        let y = origin.y + sin(angle) * radius * deform * 0.81
                        if point == 0 { contour.move(to: CGPoint(x: x, y: y)) }
                        else { contour.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    contour.closeSubpath()
                    context.stroke(contour, with: .color(Theme.chartNote.opacity(index.isMultiple(of: 4) ? 0.13 : 0.075)), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
