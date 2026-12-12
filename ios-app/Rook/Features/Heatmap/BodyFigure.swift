import RookModels
import SwiftUI

/// Original vector body figures for the muscle heatmap (front and back), drawn in a 100 × 200 space.
///
/// Every region is defined once, for the figure's right-hand side as the viewer sees it (x ≥ 50), and
/// mirrored about x = 50; outlines are smoothed with Catmull-Rom curves so the polygons read as muscles.
enum BodyFigure {
    static let size = CGSize(width: 100, height: 200)

    enum Side: CaseIterable { case front, back }

    struct Region {
        let muscle: HeatmapMuscle
        let points: [CGPoint]
    }

    /// The neutral body the muscles sit on: torso and neck span the midline (drawn once)…
    static let torso: [CGPoint] = mirroredOutline([
        p(50, 23), p(56, 23), p(64, 26), p(70, 29), p(67, 45), p(65, 58), p(62, 71), p(66, 84), p(66, 94), p(50, 97),
    ])
    /// …and the limbs are one side each (mirrored when drawn).
    static let limbs: [[CGPoint]] = [
        [p(69, 29), p(75, 31), p(78, 38), p(78, 50), p(76, 60), p(70, 60), p(68, 48), p(67, 38)], // upper arm
        [p(70, 59), p(76, 59), p(80, 68), p(82, 82), p(79, 85), p(76, 85), p(72, 72)], // forearm
        [p(76.5, 84), p(81.5, 84), p(82.5, 91), p(79, 96), p(76, 92)], // hand
        [p(51, 92), p(66, 86), p(68, 100), p(67, 118), p(64, 134), p(56, 134), p(52, 118)], // thigh
        [p(55, 132), p(65, 132), p(66, 146), p(64, 166), p(62, 180), p(57, 180), p(55, 165), p(54, 146)], // shin
        [p(56, 179), p(63, 179), p(67, 187), p(55, 188)], // foot
    ]

    static let neck: [CGPoint] = mirroredOutline([p(50, 17), p(54, 17), p(55, 25), p(50, 25)])
    static let headCenter = p(50, 10.5)
    static let headRadii = CGSize(width: 7.5, height: 9)

    static let front: [Region] = [
        Region(muscle: .traps, points: [p(54.5, 23.5), p(62, 25.5), p(66, 28), p(57, 28.5)]),
        Region(muscle: .sideDeltoids, points: [p(71, 29), p(75.5, 31), p(78, 37), p(77, 44), p(73.5, 45), p(72, 36)]),
        Region(muscle: .frontDeltoids, points: [p(64, 29), p(70, 29), p(72.5, 34), p(71.5, 42), p(67.5, 44), p(64.5, 37)]),
        Region(muscle: .upperChest, points: [p(51, 29.5), p(63, 29.5), p(64.5, 32.5), p(64, 36), p(51, 36)]),
        Region(muscle: .middleChest, points: [p(51, 36.8), p(64, 36.8), p(65.5, 40), p(64, 43), p(51, 43)]),
        Region(muscle: .lowerChest, points: [p(51, 43.8), p(63.5, 43.8), p(62, 47), p(56, 49), p(51, 48.5)]),
        Region(muscle: .serratusAnterior, points: [p(62, 49.5), p(66, 46.5), p(65.5, 57.5), p(62, 58.5)]),
        Region(muscle: .abs, points: [p(51, 50), p(57, 50), p(58, 62), p(57.5, 76), p(55, 82), p(51, 84)]),
        Region(muscle: .obliques, points: [p(58.7, 51), p(61, 50.5), p(63.5, 60), p(62, 71), p(64.5, 79), p(58.7, 80), p(58.7, 64)]),
        Region(muscle: .biceps, points: [p(70, 45.5), p(75, 45.5), p(77, 51), p(75.5, 58), p(71, 58), p(69, 51)]),
        Region(muscle: .forearms, points: [p(71, 61), p(76, 60.5), p(79.5, 68), p(81, 80), p(77.5, 82.5), p(73, 72)]),
        Region(muscle: .hipFlexors, points: [p(57, 85.5), p(63.5, 83.5), p(62.5, 89.5), p(57, 93.5)]),
        Region(muscle: .hipAbductors, points: [p(65, 83), p(67, 87), p(67.3, 97), p(64.8, 93)]),
        Region(muscle: .adductors, points: [p(51.8, 95.5), p(56, 94), p(58, 104), p(56, 116), p(53, 118.5), p(51.8, 108)]),
        Region(muscle: .quads, points: [p(58.2, 95.5), p(63.8, 90.5), p(66.6, 97), p(67, 112), p(64, 130), p(58.5, 132), p(56.5, 118), p(58.8, 106)]),
        Region(muscle: .tibialisAnterior, points: [p(58, 138), p(61, 137), p(61.5, 150), p(60, 168), p(58, 168), p(57, 150)]),
        Region(muscle: .calves, points: [p(62.6, 138.5), p(65, 140.5), p(65.4, 150), p(63.5, 162), p(62.4, 150)]),
    ]

    static let back: [Region] = [
        Region(muscle: .upperBack, points: [p(54, 40), p(60, 33), p(66, 31), p(68, 39), p(65, 46), p(56, 47)]),
        Region(muscle: .lats, points: [p(56, 48.5), p(65, 45.8), p(68, 42.5), p(67, 55), p(63, 66), p(57, 72), p(54.5, 64)]),
        Region(muscle: .traps, points: [p(50, 19.5), p(54, 21.5), p(58, 26), p(66, 28.2), p(60, 32), p(55.5, 40), p(50, 53)]),
        Region(muscle: .rearDeltoids, points: [p(65.5, 29), p(71, 29), p(74, 33), p(73, 40), p(68.5, 40.5)]),
        Region(muscle: .sideDeltoids, points: [p(72.5, 29.5), p(76, 32), p(78, 39), p(77, 44), p(74.5, 42), p(74.5, 34)]),
        Region(muscle: .triceps, points: [p(69, 44.5), p(76, 44.5), p(78, 50), p(76, 59), p(71, 59), p(68, 50)]),
        Region(muscle: .forearms, points: [p(71, 61), p(76, 60.5), p(79.5, 68), p(81, 80), p(77.5, 82.5), p(73, 72)]),
        Region(muscle: .lowerBack, points: [p(51, 61), p(54.5, 61.5), p(56, 72), p(55, 82), p(51, 84)]),
        Region(muscle: .hipAbductors, points: [p(58, 80.5), p(64, 78.5), p(66.8, 83), p(66, 89.5), p(60, 87.5)]),
        Region(muscle: .glutes, points: [p(51, 85.5), p(58, 83.5), p(65, 87), p(67, 96), p(64, 104), p(56, 106), p(51, 103)]),
        Region(muscle: .adductors, points: [p(51.6, 106), p(53.8, 107), p(54.6, 118), p(52.4, 122)]),
        Region(muscle: .hamstrings, points: [p(54.5, 108), p(58, 106.8), p(64, 105.5), p(66.5, 112), p(65, 128), p(60, 133), p(56, 132), p(54.5, 120)]),
        Region(muscle: .calves, points: [p(56, 136), p(64, 136), p(66, 146), p(64, 160), p(60, 166.5), p(56, 160), p(54.5, 146)]),
    ]

    static func regions(_ side: Side) -> [Region] { side == .front ? front : back }

    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// A closed outline that crosses the midline: the right half followed by its mirror image, reversed.
    private static func mirroredOutline(_ right: [CGPoint]) -> [CGPoint] {
        right + right.reversed().map { CGPoint(x: 100 - $0.x, y: $0.y) }.dropFirst().dropLast()
    }
}

/// A region (or silhouette part) drawn on both sides of the figure, scaled from 100 × 200 into the rect.
struct MirroredBlob: Shape {
    let points: [CGPoint]
    var mirrored = true

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / BodyFigure.size.width, rect.height / BodyFigure.size.height)
        let offset = CGPoint(
            x: rect.minX + (rect.width - BodyFigure.size.width * scale) / 2,
            y: rect.minY + (rect.height - BodyFigure.size.height * scale) / 2
        )
        func place(_ pts: [CGPoint]) -> [CGPoint] {
            pts.map { CGPoint(x: offset.x + $0.x * scale, y: offset.y + $0.y * scale) }
        }
        var path = Path()
        path.addPath(Self.smoothClosed(place(points)))
        if mirrored {
            path.addPath(Self.smoothClosed(place(points.map { CGPoint(x: 100 - $0.x, y: $0.y) })))
        }
        return path
    }

    /// Closed Catmull-Rom spline through the points, as cubic Béziers.
    static func smoothClosed(_ pts: [CGPoint]) -> Path {
        var path = Path()
        let n = pts.count
        guard n > 2 else { return path }
        path.move(to: pts[0])
        for i in 0..<n {
            let p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        path.closeSubpath()
        return path
    }
}

/// The head: an ellipse in figure space.
struct FigureHead: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / BodyFigure.size.width, rect.height / BodyFigure.size.height)
        let originX = rect.minX + (rect.width - BodyFigure.size.width * scale) / 2
        let originY = rect.minY + (rect.height - BodyFigure.size.height * scale) / 2
        let c = BodyFigure.headCenter, r = BodyFigure.headRadii
        return Path(ellipseIn: CGRect(
            x: originX + (c.x - r.width) * scale, y: originY + (c.y - r.height) * scale,
            width: 2 * r.width * scale, height: 2 * r.height * scale
        ))
    }
}
