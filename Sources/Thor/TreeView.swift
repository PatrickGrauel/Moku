import SwiftUI

/// A tree drawn from one number (0...1). The same size always gives the same tree.
struct TreeView: View {
    let size: Double

    private struct Noise {
        var state: UInt64 = 7
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 33) / Double(1 << 31)
        }
    }

    var body: some View {
        Canvas { ctx, area in
            let ground = area.height * 0.87
            let base = CGPoint(x: area.width / 2, y: ground)
            guard size > 0 else {
                ctx.fill(Path(ellipseIn: CGRect(x: base.x - 5, y: base.y - 7, width: 10, height: 8)), with: .color(.brown))
                return
            }
            var noise = Noise()
            var leaves: [(CGPoint, Double)] = []
            let levels = 1.5 + size * 6.5
            branch(ctx, from: base, angle: -.pi / 2, length: area.height * (0.09 + 0.115 * size),
                   width: (3 + 10 * size) * area.height / 170, levels: levels, noise: &noise, leaves: &leaves)
            for (p, tone) in leaves {
                let r = (3.5 + 2.5 * size) * area.height / 170
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                         with: .color(Color(hue: 0.28 + tone * 0.09, saturation: 0.6, brightness: 0.5 + tone * 0.28).opacity(0.85)))
            }
        }
        .accessibilityLabel("Your tree, \(Int(size * 100)) percent grown")
    }

    private func branch(_ ctx: GraphicsContext, from: CGPoint, angle: Double, length: Double, width: Double,
                        levels: Double, noise: inout Noise, leaves: inout [(CGPoint, Double)]) {
        // The outermost level grows in gradually, so every session visibly changes the tree.
        let len = length * min(1, levels)
        let to = CGPoint(x: from.x + cos(angle) * len, y: from.y + sin(angle) * len)
        var line = Path()
        line.move(to: from)
        line.addLine(to: to)
        ctx.stroke(line, with: .color(Color(red: 0.43, green: 0.30, blue: 0.20)),
                   style: StrokeStyle(lineWidth: max(1, width), lineCap: .round))
        if levels <= 3 { leaves.append((to, noise.next())) }
        guard levels > 1 else { return }
        for side in [-1.0, 1.0] {
            let turn = side * (0.30 + noise.next() * 0.28)
            let shrink = 0.72 + noise.next() * 0.12
            branch(ctx, from: to, angle: angle + turn, length: length * shrink, width: width * 0.66,
                   levels: levels - 1, noise: &noise, leaves: &leaves)
        }
    }
}
