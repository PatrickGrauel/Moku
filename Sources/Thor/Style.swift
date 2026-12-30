import SwiftUI
import ThorCore

extension Color {
    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
    }
    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    /// Dark enough for white text in both modes.
    static let leaf = adaptive(light: rgb(0.11, 0.45, 0.31), dark: rgb(0.13, 0.50, 0.35))
    /// The same green for text, icons and lines.
    static let leafInk = adaptive(light: rgb(0.10, 0.43, 0.29), dark: rgb(0.45, 0.82, 0.62))
    /// Timeline fills, checked for contrast and colour blindness; height backs them up.
    static let focusFill = adaptive(light: rgb(0.106, 0.498, 0.333), dark: rgb(0.184, 0.639, 0.455))
    static let otherFill = adaptive(light: rgb(0.910, 0.455, 0.231), dark: rgb(0.878, 0.482, 0.271))
    static let skyTop = adaptive(light: rgb(0.80, 0.90, 0.94), dark: rgb(0.08, 0.13, 0.20))
    static let skyBottom = adaptive(light: rgb(0.95, 0.96, 0.90), dark: rgb(0.14, 0.24, 0.27))
    static let hill = adaptive(light: rgb(0.63, 0.77, 0.56), dark: rgb(0.14, 0.31, 0.24))
    static let hillBack = adaptive(light: rgb(0.76, 0.85, 0.71), dark: rgb(0.13, 0.26, 0.25))
}

extension Urgency {
    var nsColor: NSColor {
        switch self { case .calm: .labelColor; case .soon: .systemOrange; case .critical: .systemRed }
    }
    var ring: Color { self == .calm ? .leafInk : Color(nsColor: nsColor) }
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
        case .auto, .glass: .clear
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
        if #available(macOS 26, *) {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.25)))
        }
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
                // Glass drops its tint in inactive windows, so the main button brings its own green.
                label.background(Color.leaf.opacity(0.88), in: RoundedRectangle(cornerRadius: 11))
                    .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.28)))
            }
            else { label.background(enabled ? AnyShapeStyle(Color.leaf) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 11)) }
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
            if theme == .glass { label.modifier(GlassSurface(radius: 9)) }
            else {
                label.background(.primary.opacity(configuration.isPressed ? 0.16 : hovering && enabled ? 0.11 : 0.07),
                                 in: RoundedRectangle(cornerRadius: 9))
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
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? .primary : .secondary)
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
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.10)))
    }
}
extension View { func field() -> some View { modifier(Field()) } }
