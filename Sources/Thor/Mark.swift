import AppKit
import CoreText
import SwiftUI

/// 木, "tree", in the same Mincho as the headings. The app icon and the menu bar item. Drawn in a 100-point square.
struct KiMark: Shape {
    /// Thickens the fine strokes for small sizes, in hundredths of the size.
    var extra = 0.0

    private static let outline: Path = {
        let font = CTFontCreateWithName("HiraMinProN-W6" as CFString, 100, nil)
        var letters = Array("木".utf16), glyphs = [CGGlyph](repeating: 0, count: letters.count)
        CTFontGetGlyphsForCharacters(font, &letters, &glyphs, letters.count)
        guard let p = CTFontCreatePathForGlyph(font, glyphs[0], nil) else { return Path() }
        let b = p.boundingBoxOfPath, k = 100 / max(b.width, b.height)
        return Path(p).applying(CGAffineTransform(translationX: 50, y: 50).scaledBy(x: k, y: -k).translatedBy(x: -b.midX, y: -b.midY))
    }()

    func path(in rect: CGRect) -> Path {
        var p = Self.outline
        if extra > 0 { p = p.union(p.strokedPath(StrokeStyle(lineWidth: extra, lineJoin: .round))) }
        return p.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 100, y: rect.height / 100))
    }

    /// Without a colour it's a template image, so macOS colours it to suit the menu bar.
    static func menuBarImage(_ color: NSColor? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { r in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.addPath(KiMark(extra: 4).path(in: r.insetBy(dx: 0.5, dy: 0.5)).cgPath)
            ctx.setFillColor((color ?? .black).cgColor)
            ctx.fillPath()
            return true
        }
        image.isTemplate = color == nil
        image.accessibilityDescription = "Moku"
        return image
    }
}
