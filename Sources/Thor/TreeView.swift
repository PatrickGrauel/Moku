import SwiftUI
import ThorCore

/// A tree drawn from one number (0...1). It is always the same tree, only older, so growth is continuous.
struct TreeView: View {
    let size: Double
    var season = Season(Date())
    /// Size before the session being celebrated. Leaves that are new since then glow.
    var from: Double?
    var glow: Double = 0
    /// 0...1 while the very first tree comes out of the seed.
    var emerged: Double = 1
    /// Seconds, moves the branches slightly. Zero stands still.
    var sway: Double = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { ctx, area in
            let base = CGPoint(x: area.width / 2, y: area.height * 0.87)
            if size <= 0 || emerged <= 0 { drawSeed(ctx, at: base, unit: area.height / 170) }
            else { drawTree(ctx, at: base, height: area.height * (0.6 + 0.4 * emerged)) }
        }
        .accessibilityLabel("Your tree, \(Int(size * 100)) percent grown")
    }

    // MARK: Skeleton

    private struct Leaf {
        let along, dx, dy, birth, depth, angle, scale, tone: Double
    }
    private final class Node {
        let level: Int, bend: Double, stretch: Double
        var leaves: [Leaf] = []
        var children: [(turn: Double, scale: Double, node: Node)] = []

        init(level: Int, noise: inout Noise) {
            self.level = level
            bend = (noise.next() - 0.5) * 0.4
            stretch = 0.88 + noise.next() * 0.24
            for _ in 0..<(level < 2 ? 8 : 11) {
                let a = noise.next() * 2 * .pi, r = noise.next().squareRoot()
                leaves.append(Leaf(along: level > 0 ? 0.25 + noise.next() * 0.85 : 0.9 + noise.next() * 0.2,
                                   dx: cos(a) * r, dy: sin(a) * r * 0.85,
                                   birth: Double(level) + 0.12 + noise.next() * 1.1, depth: noise.next(),
                                   angle: noise.next() * .pi, scale: 0.7 + noise.next() * 0.6, tone: noise.next()))
            }
            guard level < 7 else { return }
            let side: Double = level % 2 == 0 ? 1 : -1
            children.append((side * (0.3 + noise.next() * 0.2), 0.84, Node(level: level + 1, noise: &noise)))
            children.append((-side * (0.42 + noise.next() * 0.24), 0.8, Node(level: level + 1, noise: &noise)))
            if level > 0, level < 4, noise.next() < 0.45 {
                children.append((side * (0.7 + noise.next() * 0.2), 0.58, Node(level: level + 1, noise: &noise)))
            }
        }
    }
    private struct Noise {
        var state: UInt32 = 11
        mutating func next() -> Double {
            state = state &* 1664525 &+ 1013904223
            return Double(state) / 4294967296
        }
    }
    private static let root: Node = { var n = Noise(); return Node(level: 0, noise: &n) }()

    // MARK: Drawing

    private struct Limb { let a, mid, b: CGPoint; let w0, w1, angle0, angle1: Double; let isTrunk: Bool }
    private struct Placed { let leaf: Leaf; let at: CGPoint; let grown: Double; let isNew: Bool }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func age(_ size: Double) -> Double { 1.45 + size * 6.1 }

    /// How far a leaf has unfolded. A young tree carries only some of its leaves, so it stays tidy.
    private static func unfolded(_ leaf: Leaf, age: Double) -> Double {
        clamp((age - leaf.birth) / 0.07) * clamp((0.3 + 0.7 * clamp((age - 1.5) / 2) - leaf.tone) / 0.1 + 1)
    }

    private func drawTree(_ ctx: GraphicsContext, at base: CGPoint, height h: Double) {
        let age = Self.age(size), oldAge = from.map { $0 > 0 ? Self.age($0) : 0 }
        let spread = h * (0.03 + 0.042 * size)
        var limbs: [Limb] = [], leaves: [Placed] = []

        func grow(_ n: Node, from p: CGPoint, angle: Double, width: Double, length: Double) {
            let level = Double(n.level)
            let raw = Self.clamp(age - level), m = raw * raw * (3 - 2 * raw)
            guard m > 0.01 else { return }
            var a = angle + (-.pi / 2 - angle) * 0.1
            if sway != 0 { a += sin(sway / 1.4 + level * 0.7 + p.x * 0.02) * 0.007 * level }
            let half = length * n.stretch * m / 2, a0 = a - n.bend * 0.4, a1 = a + n.bend * 0.5
            let mid = CGPoint(x: p.x + cos(a0) * half, y: p.y + sin(a0) * half)
            let end = CGPoint(x: mid.x + cos(a1) * half, y: mid.y + sin(a1) * half)
            let end1 = width * 0.74, young = 0.35 + 0.65 * m
            limbs.append(Limb(a: p, mid: mid, b: end, w0: width * young, w1: end1 * young, angle0: a, angle1: a1, isTrunk: n.level == 0))
            // Thick old branches lose their leaves.
            let keep = Self.clamp(1 - (age - level - 2.7) / 0.9)
            if keep > 0 {
                for l in n.leaves {
                    let g = Self.unfolded(l, age: age) * keep
                    guard g > 0 else { continue }
                    let t = Self.clamp(l.along)
                    leaves.append(Placed(leaf: l, at: CGPoint(x: p.x + (end.x - p.x) * t + l.dx * spread, y: p.y + (end.y - p.y) * t + l.dy * spread),
                                         grown: g, isNew: oldAge.map { Self.unfolded(l, age: $0) < 0.5 } ?? false))
                }
            }
            for c in n.children {
                grow(c.node, from: end, angle: a1 + c.turn, width: end1 * (0.62 + c.scale * 0.36), length: length * c.scale)
            }
        }
        grow(Self.root, from: base, angle: -.pi / 2 + 0.03, width: h * (0.02 + 0.055 * size), length: h * (0.118 + 0.062 * size))

        let xs = leaves.map(\.at.x), ys = leaves.map(\.at.y)
        let x0 = xs.min() ?? base.x, x1 = xs.max() ?? base.x, y0 = ys.min() ?? base.y, y1 = ys.max() ?? base.y

        let shadow = max(h * 0.05, (x1 - x0) * 0.42), flat = h * (0.014 + 0.012 * size)
        ctx.fill(Path(ellipseIn: CGRect(x: base.x + h * 0.02 - shadow, y: base.y + 1 - flat, width: shadow * 2, height: flat * 2)),
                 with: .color(.black.opacity(scheme == .dark ? 0.3 : 0.13)))

        // One path per shade keeps this cheap enough to animate.
        let shades = season.leaves
        let radius = h * max(0.0135 + 0.005 * size, 0.019 - 0.012 * size)
        var back = [Path](repeating: Path(), count: shades.count), front = back
        var fresh = Path()
        for p in leaves {
            let l = p.leaf
            let light = 1 - (p.at.y - y0) / (y1 - y0 + 1) * 0.62 - (p.at.x - x0) / (x1 - x0 + 1) * 0.28
                - l.dy * 0.22 - l.dx * 0.1 + (l.tone - 0.5) * 0.35 - (l.depth < 0.4 ? 0.42 : 0)
            let shade = min(shades.count - 1, max(0, Int((light * Double(shades.count)).rounded(.down))))
            let r = radius * l.scale * p.grown * (p.isNew ? 1 + 0.45 * glow : 1)
            let place = CGAffineTransform(translationX: p.at.x, y: p.at.y).rotated(by: l.angle)
            let oval = CGRect(x: -r * 1.25, y: -r * 0.8, width: r * 2.5, height: r * 1.6)
            if l.depth < 0.4 { back[shade].addEllipse(in: oval, transform: place) }
            else { front[shade].addEllipse(in: oval, transform: place) }
            if p.isNew && glow > 0 { fresh.addEllipse(in: oval, transform: place) }
        }
        for (path, color) in zip(back, shades) { ctx.fill(path, with: .color(color)) }

        let bark = scheme == .dark ? Color(red: 0.365, green: 0.267, blue: 0.2) : Color(red: 0.392, green: 0.275, blue: 0.184)
        let lit = scheme == .dark ? Color(red: 0.49, green: 0.373, blue: 0.282) : Color(red: 0.541, green: 0.396, blue: 0.275)
        for l in limbs {
            ctx.fill(outline(l, share: 1, shift: 0), with: .color(bark))
            ctx.fill(Path(ellipseIn: CGRect(x: l.b.x - l.w1 / 2, y: l.b.y - l.w1 / 2, width: l.w1, height: l.w1)), with: .color(bark))
        }
        for l in limbs where l.w0 > 2.5 { ctx.fill(outline(l, share: 0.32, shift: -0.22), with: .color(lit)) }

        for (path, color) in zip(front, shades) { ctx.fill(path, with: .color(color)) }
        if glow > 0 { ctx.fill(fresh, with: .color(Color(red: 1, green: 0.95, blue: 0.66).opacity(0.6 * glow))) }
    }

    /// A curved branch, thinner towards its end. `share` and `shift` cut out the lit strip.
    private func outline(_ l: Limb, share: Double, shift: Double) -> Path {
        let n0 = l.angle0 + .pi / 2, n1 = l.angle1 + .pi / 2
        let r0 = l.w0 * share / 2 * (l.isTrunk && share == 1 ? 1.35 : 1), r1 = l.w1 * share / 2, rm = (l.w0 + l.w1) * share / 4
        func at(_ p: CGPoint, _ n: Double, _ r: Double, _ w: Double) -> CGPoint { CGPoint(x: p.x + shift * w + cos(n) * r, y: p.y + sin(n) * r) }
        var path = Path()
        path.move(to: at(l.a, n0, r0, l.w0))
        path.addQuadCurve(to: at(l.b, n1, r1, l.w1), control: at(l.mid, n0, rm, l.w0))
        path.addLine(to: at(l.b, n1, -r1, l.w1))
        path.addQuadCurve(to: at(l.a, n0, -r0, l.w0), control: at(l.mid, n0, -rm, l.w0))
        path.closeSubpath()
        return path
    }

    /// A seed just breaking the ground. Stays shorter than the smallest tree, so the first session is visible growth.
    private func drawSeed(_ ctx: GraphicsContext, at base: CGPoint, unit u: Double) {
        let tip = CGPoint(x: base.x + 1.5 * u, y: base.y - 11 * u)
        var stem = Path()
        stem.move(to: CGPoint(x: base.x, y: base.y - 4 * u))
        stem.addQuadCurve(to: tip, control: CGPoint(x: base.x - 1.5 * u, y: base.y - 8 * u))
        ctx.stroke(stem, with: .color(.sprout), style: StrokeStyle(lineWidth: 2 * u, lineCap: .round))
        var leaf = Path()
        let end = CGPoint(x: tip.x + 6 * u, y: tip.y - 3 * u)
        leaf.move(to: tip)
        leaf.addQuadCurve(to: end, control: CGPoint(x: tip.x + 1.5 * u, y: tip.y - 5 * u))
        leaf.addQuadCurve(to: tip, control: CGPoint(x: tip.x + 4.5 * u, y: tip.y + 2 * u))
        ctx.fill(leaf, with: .color(.sprout))
        ctx.fill(Path(ellipseIn: CGRect(x: base.x - 6 * u, y: base.y - 6 * u, width: 12 * u, height: 8 * u)),
                 with: .color(Color(red: 0.43, green: 0.30, blue: 0.20)))
    }
}

/// The tree in motion: it sways, and plays back the growth of a finished session. Stands still while nobody sees it.
struct LivingTree: View {
    let size: Double
    let season: Season
    var growth: Growth?
    let isVisible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if isVisible && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1 / 30)) { frame(at: $0.date) }
        } else {
            TreeView(size: growth?.after ?? size, season: season)
        }
    }

    func frame(at now: Date) -> TreeView {
        let sway = now.timeIntervalSinceReferenceDate
        guard let g = growth, !g.isOver(at: now) else { return TreeView(size: growth?.after ?? size, season: season, sway: sway) }
        let p = g.progress(at: now)
        return TreeView(size: g.before + (g.after - g.before) * p, season: season, from: g.before, glow: g.glow(at: now),
                        emerged: g.before > 0 ? 1 : min(1, p * 1.5), sway: sway)
    }
}

/// Sun, two ridges fading into mist, and the hill the tree stands on, layered like a woodblock print.
struct Hills: View {
    let season: Season
    var back = 0.70, front = 0.80
    /// Where the sun stands, as a share of the width.
    var sun = 0.80, sunSize = 0.15
    @Environment(\.theme) private var theme

    var body: some View {
        let glass = theme == .glass
        Canvas { ctx, s in
            let w = s.width, h = s.height
            let r = h * sunSize, c = CGPoint(x: w * sun, y: h * (back - 0.30))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.sun.opacity(glass ? 0.7 : 0.9)))
            ridge(ctx, s, [(0, 0.02), (0.13, -0.10), (0.24, -0.03), (0.40, -0.17), (0.56, -0.02), (0.70, -0.09), (0.86, 0.0), (1, -0.07)], top: back, .ridgeFar, glass)
            ridge(ctx, s, [(0, -0.05), (0.12, 0.0), (0.27, -0.07), (0.45, 0.05), (0.62, 0.02), (0.80, -0.055), (0.92, 0.0), (1, -0.02)], top: back + 0.05, .ridgeNear, glass)
            let ground: Color = switch season { case .winter: .snow; case .autumn: .earth; default: .hill }
            ctx.fill(Path(ellipseIn: CGRect(x: -w * 0.25, y: h * front, width: w * 1.8, height: h)), with: .color(ground.opacity(glass ? 0.7 : 1)))
        }
    }

    private func ridge(_ ctx: GraphicsContext, _ s: CGSize, _ points: [(Double, Double)], top: Double, _ color: Color, _ glass: Bool) {
        let p = points.map { CGPoint(x: $0.0 * s.width, y: (top + $0.1) * s.height) }
        var path = Path()
        path.move(to: CGPoint(x: 0, y: s.height)); path.addLine(to: p[0])
        for i in 1..<p.count {
            let mid = (p[i - 1].x + p[i].x) / 2, bend = (p[i].x - p[i - 1].x) * 0.12
            path.addCurve(to: p[i], control1: CGPoint(x: mid - bend, y: p[i - 1].y), control2: CGPoint(x: mid + bend, y: p[i].y))
        }
        path.addLine(to: CGPoint(x: s.width, y: s.height)); path.closeSubpath()
        let fade = Gradient(colors: [color.opacity(glass ? 0.6 : 0.95), glass ? color.opacity(0) : .mist])
        ctx.fill(path, with: .linearGradient(fade, startPoint: CGPoint(x: 0, y: (top - 0.12) * s.height), endPoint: CGPoint(x: 0, y: (top + 0.15) * s.height)))
    }
}

extension Season {
    /// Dark to light. In winter the light side carries snow; the leaves stay, because a bare tree would look like lost progress.
    var leaves: [Color] {
        func c(_ v: UInt32) -> Color { Color(red: Double(v >> 16) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
        switch self {
        case .spring: return [c(0x4f7a3f), c(0x6d9a4c), c(0x8db85f), c(0xe9a9bd), c(0xf8d3de)]
        case .summer: return [c(0x24553a), c(0x33704a), c(0x488a52), c(0x67a65c), c(0x8fc26c)]
        case .autumn: return [c(0x7d3b1e), c(0xa9521f), c(0xcc7327), c(0xe09a35), c(0xefc05a)]
        case .winter: return [c(0x1f4a40), c(0x2d6152), c(0x43796a), c(0x9dbcb8), c(0xeef5f6)]
        }
    }
}
