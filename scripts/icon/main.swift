// Draws Assets/AppIcon.icns from the mark in the app. Run scripts/make-icon.sh after changing it.
import SwiftUI

struct Icon: View {
    let pixels: CGFloat
    var body: some View {
        // Apple's grid: the tile fills 824 of 1024.
        let tile = pixels * 824 / 1024, shape = RoundedRectangle(cornerRadius: tile * 0.225, style: .continuous)
        KiMark(extra: pixels <= 32 ? 5 : pixels <= 128 ? 2.5 : 1).fill(Color(red: 0.984, green: 0.965, blue: 0.925))
            .padding(tile * (pixels <= 32 ? 0.16 : 0.2)).frame(width: tile, height: tile)
            .background(Color(red: 0.780, green: 0.243, blue: 0.169), in: shape)
            .compositingGroup().shadow(color: .black.opacity(0.28), radius: pixels * 0.01, y: pixels * 0.01)
            .frame(width: pixels, height: pixels)
    }
}

MainActor.assumeIsolated {
    let folder = URL(fileURLWithPath: CommandLine.arguments[1])
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let r = ImageRenderer(content: Icon(pixels: CGFloat(size * scale)))
            let rep = NSBitmapImageRep(cgImage: r.cgImage!)
            try! rep.representation(using: .png, properties: [:])!
                .write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
        }
    }
}
