import SwiftUI

// Use the property wrapper on standalone Command Line Tools, which do not ship the State macro.
typealias ViewState<Value> = SwiftUI.State<Value>

extension Color {
    init(rgb hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Theme {
    static let shell = Color(rgb: 0xE8ECE8)
    static let paper = Color(rgb: 0xF5F7F4)
    static let ink = Color(rgb: 0x172823)
    static let secondary = Color(rgb: 0x4D635B)
    static let line = Color(rgb: 0xCDD8D1)
    static let sea = Color(rgb: 0x142820)
    static let deep = Color(rgb: 0x10211D)
    static let chartText = Color(rgb: 0xEDF6E9)
    static let chartNote = Color(rgb: 0x9FB9AD)
    static let lime = Color(rgb: 0xDEEDAD)
    static let green = Color(rgb: 0x225D4A)
    static let warning = Color(rgb: 0x903B2A)
}

extension Instrument {
    var light: Color {
        switch self {
        case .undertow: Color(rgb: 0xFF9977)
        case .ripple: Color(rgb: 0xECCD7A)
        case .buoy: Color(rgb: 0xA3E9CC)
        case .mist: Color(rgb: 0xA8C7EC)
        }
    }

    var dark: Color {
        switch self {
        case .undertow: Color(rgb: 0xA74228)
        case .ripple: Color(rgb: 0x785817)
        case .buoy: Color(rgb: 0x276951)
        case .mist: Color(rgb: 0x3E5C8A)
        }
    }
}

struct SurfaceButton: ButtonStyle {
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        SurfaceButtonBody(configuration: configuration, filled: filled)
    }
}

private struct SurfaceButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let filled: Bool
    @Environment(\.isEnabled) private var enabled
    @ViewState private var hovered = false

    var body: some View {
        configuration.label
            .foregroundStyle(filled ? Color.white : Theme.ink)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(filled ? (hovered ? Theme.ink : Theme.green) : (hovered ? Theme.paper : .clear))
            }
            .overlay {
                if !filled {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line, lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .opacity(enabled ? (configuration.isPressed ? 0.68 : 1) : 0.36)
            .contentShape(.rect)
            .onHover { hovered = $0 }
    }
}

struct TidewheelMark: View {
    private static let icon: NSImage = NSImage(named: "Tidewheel") ?? NSApplication.shared.applicationIconImage

    var body: some View {
        Image(nsImage: Self.icon)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }
}
