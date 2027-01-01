import SwiftUI
import ThorCore

extension Color {
    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    /// Indigo (ai), dark enough for white text in both modes.
    static let indigoFill = adaptive(light: rgb(0.153, 0.259, 0.404), dark: rgb(0.235, 0.365, 0.545))
    /// The same indigo for text, icons and lines.
    static let indigoInk = adaptive(light: rgb(0.153, 0.259, 0.404), dark: rgb(0.655, 0.757, 0.898))
    static let sprout = adaptive(light: rgb(0.10, 0.43, 0.29), dark: rgb(0.45, 0.82, 0.62))
    /// Timeline fills; height backs up the colours.
    static let focusFill = adaptive(light: rgb(0.216, 0.353, 0.541), dark: rgb(0.384, 0.545, 0.769))
    static let otherFill = adaptive(light: rgb(0.851, 0.482, 0.227), dark: rgb(0.878, 0.482, 0.271))
    /// Vermilion (shu). Only for the seal and the sun.
    static let seal = adaptive(light: rgb(0.780, 0.243, 0.169), dark: rgb(0.827, 0.318, 0.235))
    static let paper = adaptive(light: rgb(0.973, 0.961, 0.933), dark: rgb(0.086, 0.098, 0.129))
    static let paperLight = Color(red: 0.984, green: 0.965, blue: 0.925)
    static let skyTop = adaptive(light: rgb(0.592, 0.706, 0.800), dark: rgb(0.047, 0.071, 0.129))
    static let skyMiddle = adaptive(light: rgb(0.875, 0.894, 0.878), dark: rgb(0.110, 0.153, 0.243))
    static let skyBottom = adaptive(light: rgb(0.969, 0.906, 0.835), dark: rgb(0.231, 0.231, 0.322))
    static let sun = adaptive(light: rgb(0.878, 0.373, 0.267), dark: rgb(0.945, 0.910, 0.820))
    static let mist = adaptive(light: rgb(0.953, 0.918, 0.867), dark: rgb(0.204, 0.227, 0.318))
    static let ridgeFar = adaptive(light: rgb(0.612, 0.690, 0.757), dark: rgb(0.153, 0.192, 0.290))
    static let ridgeNear = adaptive(light: rgb(0.361, 0.471, 0.584), dark: rgb(0.106, 0.145, 0.231))
    static let hill = adaptive(light: rgb(0.604, 0.694, 0.529), dark: rgb(0.169, 0.271, 0.247))
    static let snow = adaptive(light: rgb(0.965, 0.969, 0.969), dark: rgb(0.333, 0.384, 0.471))
    static let earth = adaptive(light: rgb(0.776, 0.667, 0.482), dark: rgb(0.278, 0.243, 0.239))
}

extension Font {
    /// Mincho, the Japanese counterpart of a book serif. For headings only.
    static func heading(_ size: CGFloat) -> Font { .custom("HiraMinProN-W6", size: size) }
}

extension Urgency {
    var nsColor: NSColor {
        switch self { case .calm: .labelColor; case .soon: .systemOrange; case .critical: .systemRed }
    }
    var ring: Color { self == .calm ? .indigoInk : Color(nsColor: nsColor) }
}

extension Theme {
    /// Forced appearance. Auto and Glass follow the Mac.
    var appearance: NSAppearance? {
        switch self {
        case .white: NSAppearance(named: .aqua)
        case .black: NSAppearance(named: .darkAqua)
        case .auto, .glass: nil
        }
    }
    /// Solid backing for White and Black; the others show the popover's own material.
    var background: Color {
        switch self {
        case .white: .white
        case .black: .black
        case .auto: .paper
        case .glass: .clear
        }
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.auto }
extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Real Liquid Glass where the system has it, a translucent material before that.
struct GlassSurface: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        // Older developer tools don't know Liquid Glass, so they build without it.
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            content.glassEffect(.regular.interactive(), in: shape)
        } else { translucent(content, shape) }
        #else
        translucent(content, shape)
        #endif
    }

    private func translucent(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content.background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.25)))
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10).padding(.horizontal, 14)
            .foregroundStyle(enabled ? Color.white : .secondary)
        Group {
            if theme == .glass && enabled { 
                // Glass drops its tint in inactive windows, so the main button brings its own indigo.
                label.background(Color.indigoFill.opacity(0.88), in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.28)))
            }
            else { label.background(enabled ? AnyShapeStyle(Color.indigoFill) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 6)) }
        }
            .brightness(configuration.isPressed ? -0.06 : hovering && enabled ? 0.04 : 0)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

struct SoftButton: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8).padding(.horizontal, 10)
        Group {
            if theme == .glass { label.modifier(GlassSurface(radius: 6)) }
            else {
                label.background(.primary.opacity(configuration.isPressed ? 0.16 : hovering && enabled ? 0.11 : 0.07),
                                 in: RoundedRectangle(cornerRadius: 6))
            }
        }
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

struct IconButton: View {
    let symbol: String, label: String
    /// Full contrast, for icons that sit on a picture.
    var isProminent = false
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering || isProminent ? .primary : .secondary)
                .frame(width: 26, height: 26)
                .background(.primary.opacity(hovering ? 0.09 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
        .onHover { hovering = $0 }
    }
}

struct Field: ViewModifier {
    func body(content: Content) -> some View {
        content.textFieldStyle(.plain)
            .padding(.vertical, 8).padding(.horizontal, 11)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.10)))
    }
}
extension View { func field() -> some View { modifier(Field()) } }

extension IconColor {
    /// nil for Auto. Red and yellow are bright enough to read on both light and dark menu bars.
    var nsColor: NSColor? {
        switch self {
        case .auto: nil
        case .white: .white
        case .black: .black
        case .red: NSColor(srgbRed: 0.90, green: 0.24, blue: 0.18, alpha: 1)
        case .yellow: NSColor(srgbRed: 0.98, green: 0.76, blue: 0.10, alpha: 1)
        }
    }
}
