import SwiftUI
import UIKit
import CoreText

// MARK: - The wave

/// Card silhouette: rounded top corners, straight sides, sine wave along the bottom.
/// The wave sits *inside* the rect — its trough touches `maxY`, its crest is `2 * amplitude` above.
struct WavyBottomShape: Shape, InsettableShape {
    var amplitude: CGFloat = 8
    var period: CGFloat = 60
    var cornerRadius: CGFloat = 20
    /// Animating this from 0 to 1 flattens the wave; animating `phase` makes it travel.
    var flatten: CGFloat = 0
    var phase: CGFloat = 0
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(phase, flatten) }
        set { phase = newValue.first; flatten = newValue.second }
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 1, r.height > 1 else { return Path() }

        let amp = max(0, amplitude * (1 - min(1, max(0, flatten))))
        let radius = min(cornerRadius, min(r.width, r.height) / 2)
        let baseline = r.maxY - amp

        func waveY(_ x: CGFloat) -> CGFloat {
            guard amp > 0.01, period > 1 else { return baseline }
            return baseline + amp * sin((x - r.minX) / period * 2 * .pi + phase)
        }

        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.minY),
                       control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + radius),
                       control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: waveY(r.maxX)))

        var x = r.maxX
        while x > r.minX {
            x = max(r.minX, x - 2)
            p.addLine(to: CGPoint(x: x, y: waveY(x)))
        }
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.closeSubpath()
        return p
    }
}

/// Tab bar silhouette: sine wave along the top, straight everywhere else.
struct WavyTopShape: Shape, InsettableShape {
    var amplitude: CGFloat = 10
    var period: CGFloat = 90
    var phase: CGFloat = 0
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard r.width > 1, r.height > 1 else { return Path() }
        let baseline = r.minY + amplitude

        func waveY(_ x: CGFloat) -> CGFloat {
            baseline + amplitude * sin((x - r.minX) / period * 2 * .pi + phase)
        }

        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: waveY(r.minX)))
        var x = r.minX
        while x < r.maxX {
            x = min(r.maxX, x + 2)
            p.addLine(to: CGPoint(x: x, y: waveY(x)))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Water rising in a container: fills from the bottom to `progress` of the height,
/// with a wavy top edge. Used for the active tab and for meters.
struct RisingWaveFill: Shape {
    var progress: CGFloat
    var amplitude: CGFloat = 5
    var period: CGFloat = 56
    var phase: CGFloat = 0

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = min(1, max(0, progress))
        guard clamped > 0.001, rect.width > 1 else { return Path() }
        let surface = rect.maxY - rect.height * clamped

        func waveY(_ x: CGFloat) -> CGFloat {
            surface + amplitude * sin((x - rect.minX) / period * 2 * .pi + phase)
        }

        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: waveY(rect.minX)))
        var x = rect.minX
        while x < rect.maxX {
            x = min(rect.maxX, x + 2)
            p.addLine(to: CGPoint(x: x, y: waveY(x)))
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// A bar of the hour ribbon: flat bottom, rounded top.
struct RibbonBarShape: Shape, InsettableShape {
    var cornerRadius: CGFloat = 7
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in bounds: CGRect) -> Path {
        let rect = bounds.insetBy(dx: insetAmount, dy: insetAmount)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let radius = min(cornerRadius, rect.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        p.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY),
                       control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + radius),
                       control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Bathymetry

/// Nested closed contours, the way depth is drawn on a marine chart.
/// Deterministic for a given seed so it never jitters between redraws.
struct Bathymetry: View {
    var rings: Int = 6
    var seed: Int = 1
    var color: Color = Palette.anchor
    var opacity: Double = 0.15
    var lineWidth: CGFloat = 2
    var center: UnitPoint = .center
    var spread: CGFloat = 1.0

    var body: some View {
        Canvas { context, size in
            let origin = CGPoint(x: size.width * center.x, y: size.height * center.y)
            // Contours are squashed to 0.72 vertically, and the wobble adds up to a
            // quarter again — size the outermost ring so it still closes inside the frame.
            let maxRadius = min(size.width / 2, size.height / 1.44) * 0.78 * spread
            for ring in 0..<rings {
                let t = CGFloat(ring + 1) / CGFloat(rings)
                let base = maxRadius * t
                context.stroke(
                    Bathymetry.contour(center: origin, base: base, seed: seed + ring * 7, index: ring),
                    with: .color(color.opacity(opacity)),
                    lineWidth: lineWidth
                )
            }
        }
        .allowsHitTesting(false)
    }

    static func contour(center: CGPoint, base: CGFloat, seed: Int, index: Int) -> Path {
        let a = CGFloat((seed * 37) % 100) / 100
        let b = CGFloat((seed * 61) % 100) / 100
        let c = CGFloat((seed * 89) % 100) / 100
        var p = Path()
        let steps = 120
        for step in 0...steps {
            let theta = CGFloat(step) / CGFloat(steps) * 2 * .pi
            let wobble = 1
                + 0.13 * sin(3 * theta + a * 6.28)
                + 0.07 * sin(5 * theta + b * 6.28)
                + 0.04 * sin(7 * theta + c * 6.28)
            let radius = base * wobble
            let point = CGPoint(x: center.x + cos(theta) * radius,
                                y: center.y + sin(theta) * radius * 0.72)
            if step == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

// MARK: - Outline lettering

/// Real glyph outlines from CoreText, so the background shows through the letters.
/// Nothing else in the app draws unfilled type.
struct GlyphOutlineShape: Shape {
    var text: String
    var fontSize: CGFloat
    var weight: UIFont.Weight

    /// Room for the stroke, which is drawn centred on the path and would otherwise
    /// be clipped along the left edge and the cap line.
    var strokeInset: CGFloat = 2

    func path(in rect: CGRect) -> Path {
        let cached = GlyphOutlineCache.shared.path(text: text, fontSize: fontSize, weight: weight)
        let box = cached.boundingBoxOfPath
        guard box.width > 0, box.height > 0 else { return Path() }
        let area = rect.insetBy(dx: strokeInset, dy: strokeInset)
        guard area.width > 0, area.height > 0 else { return Path() }
        let scale = min(area.width / box.width, area.height / box.height)
        var transform = CGAffineTransform(translationX: area.minX, y: area.minY)
            .scaledBy(x: scale, y: scale)
        guard let scaled = cached.copy(using: &transform) else { return Path() }
        return Path(scaled)
    }

    var naturalSize: CGSize {
        GlyphOutlineCache.shared.path(text: text, fontSize: fontSize, weight: weight)
            .boundingBoxOfPath.size
    }
}

private final class GlyphOutlineCache {
    static let shared = GlyphOutlineCache()
    private var storage: [String: CGPath] = [:]
    private let lock = NSLock()

    func path(text: String, fontSize: CGFloat, weight: UIFont.Weight) -> CGPath {
        let key = "\(text)|\(fontSize)|\(weight.rawValue)"
        lock.lock()
        defer { lock.unlock() }
        if let hit = storage[key] { return hit }
        let built = GlyphOutlineCache.build(text: text, fontSize: fontSize, weight: weight)
        storage[key] = built
        return built
    }

    private static func build(text: String, fontSize: CGFloat, weight: UIFont.Weight) -> CGPath {
        let font = UIFont.systemFont(ofSize: fontSize, weight: weight)
        let lines = text.components(separatedBy: "\n")
        let combined = CGMutablePath()
        let lineStep = fontSize * 1.02

        for (lineIndex, lineText) in lines.enumerated() {
            guard !lineText.isEmpty else { continue }
            let attributed = NSAttributedString(string: lineText, attributes: [.font: font])
            let ctLine = CTLineCreateWithAttributedString(attributed)
            guard let runs = CTLineGetGlyphRuns(ctLine) as? [CTRun] else { continue }
            let ctFont = unsafeBitCast(font, to: CTFont.self)
            for run in runs {
                let count = CTRunGetGlyphCount(run)
                guard count > 0 else { continue }
                var glyphs = [CGGlyph](repeating: 0, count: count)
                var positions = [CGPoint](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRangeMake(0, 0), &glyphs)
                CTRunGetPositions(run, CFRangeMake(0, 0), &positions)
                for index in 0..<count {
                    guard let glyphPath = CTFontCreatePathForGlyph(ctFont, glyphs[index], nil) else { continue }
                    let move = CGAffineTransform(
                        translationX: positions[index].x,
                        y: positions[index].y - CGFloat(lineIndex) * lineStep
                    )
                    combined.addPath(glyphPath, transform: move)
                }
            }
        }

        let bounds = combined.boundingBoxOfPath
        guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else {
            return combined
        }
        // CoreText draws with y up; normalise to a top-left origin, y down.
        var normalise = CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY)
        guard let moved = combined.copy(using: &normalise) else { return combined }
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height)
        return moved.copy(using: &flip) ?? moved
    }
}

/// Screen title. Uppercase, unfilled, stroked in the anchor colour.
struct OutlineTitle: View {
    let text: String
    var size: CGFloat = 38
    var lineWidth: CGFloat = 2.5
    var color: Color? = nil

    @Environment(\.tideTheme) private var theme

    var body: some View {
        let inset = lineWidth
        let shape = GlyphOutlineShape(text: text.uppercased(), fontSize: size,
                                      weight: .black, strokeInset: inset)
        let natural = shape.naturalSize
        let boxed = CGSize(width: natural.width + inset * 2, height: natural.height + inset * 2)
        let ratio = boxed.height > 0 ? boxed.width / boxed.height : 4

        shape
            .stroke(color ?? theme.titleStroke,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .aspectRatio(ratio, contentMode: .fit)
            .frame(maxWidth: boxed.width, maxHeight: boxed.height, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(Text(text))
    }
}
