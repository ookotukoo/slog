import CoreGraphics

enum BodyFigureSide: CaseIterable, Sendable {
    case front
    case back
}

/// Многоугольник региона в координатах холста фигуры (`BodyMapGeometry.canvasSize`).
struct BodyRegionShape: Sendable {
    let region: BodyRegionId
    let points: [CGPoint]
}

/// Деталь силуэта; силуэт — объединение деталей, они могут перекрываться.
enum BodySilhouettePart: Sendable {
    case polygon([CGPoint])
    case ellipse(CGRect)
}

/// Координаты схемы тела. Холст 100 × 210: при ширине фигуры ~165–190 pt единица ≈ 1,65–1,9 pt,
/// поэтому зазор между соседними регионами 1–1,2 ед. даёт на экране ~2 pt.
/// Левая половина задаётся вручную, правая — зеркально относительно x = 50.
enum BodyMapGeometry {
    static let canvasSize = CGSize(width: 100, height: 210)

    static let silhouette: [BodySilhouettePart] = {
        let torso: [CGPoint] = [
            p(32, 34), p(44, 28), p(56, 28), p(68, 34), p(71, 46),
            p(68, 104), p(64, 114), p(36, 114), p(32, 104), p(29, 46)
        ]
        let leftLimbs: [[CGPoint]] = [
            // Плечо
            [p(17, 44), p(20, 36), p(26, 32), p(33, 33), p(33, 50), p(28, 54), p(18, 54)],
            // Плечевая часть руки — отведена от корпуса книзу
            [p(17, 52), p(29, 52), p(24, 86), p(13, 86)],
            // Предплечье
            [p(13, 85), p(24, 85), p(17, 124), p(8, 124)],
            // Бедро
            [p(31, 120), p(32, 104), p(49.5, 108), p(48, 160), p(36, 160)],
            // Голень
            [p(36, 158), p(48, 158), p(46, 198), p(39, 198)],
            // Стопа
            [p(37, 196), p(47, 196), p(48, 205), p(34, 205)]
        ]
        let leftHand = CGRect(x: 7, y: 122, width: 9, height: 14)
        return [
            .ellipse(CGRect(x: 40.5, y: 0, width: 19, height: 24)),
            .polygon([p(45, 20), p(55, 20), p(55, 30), p(45, 30)]),
            .polygon(torso),
            .ellipse(leftHand),
            .ellipse(CGRect(x: canvasSize.width - leftHand.maxX, y: leftHand.minY, width: leftHand.width, height: leftHand.height))
        ]
            + leftLimbs.map { .polygon($0) }
            + leftLimbs.map { .polygon(mirrored($0)) }
    }()

    static func regions(for side: BodyFigureSide) -> [BodyRegionShape] {
        switch side {
        case .front: frontRegions
        case .back: backRegions
        }
    }

    // MARK: - Front

    private static let frontRegions: [BodyRegionShape] = {
        let paired: [(BodyRegionId, [CGPoint])] = [
            (.chest, [p(34, 37), p(49.4, 37), p(49.4, 56), p(37, 56), p(33.5, 51.5)]),
            (.frontDelts, [p(27, 34.5), p(32, 35), p(32, 53), p(27, 53)]),
            (.sideDelts, sideDelt),
            (.biceps, upperArm),
            (.forearms, [p(14.5, 85.5), p(22.8, 85.5), p(16.5, 121), p(9.5, 121)]),
            (.obliques, [p(31.5, 57.3), p(41.8, 57.3), p(41.8, 103), p(33, 100)]),
            (.quadriceps, [p(32.5, 114), p(42.5, 114), p(43, 157), p(37.5, 157), p(32, 125)]),
            (.adductors, [p(43.7, 114), p(49, 114), p(48.2, 145), p(44.2, 150)])
        ]
        // Пресс — три сегмента по центру, как «кубики».
        let abs = [(57.3, 71.5), (72.7, 86.9), (88.1, 103.0)].map { top, bottom in
            BodyRegionShape(region: .abs, points: [p(43, top), p(57, top), p(57, bottom), p(43, bottom)])
        }
        return symmetric(paired) + abs
    }()

    // MARK: - Back

    private static let backRegions: [BodyRegionShape] = {
        let paired: [(BodyRegionId, [CGPoint])] = [
            (.traps, [p(44.8, 29.5), p(49.4, 29.5), p(49.4, 45), p(33.8, 36.9), p(35.2, 34.4)]),
            (.rearDelts, [p(27, 34.5), p(32.6, 35), p(32.6, 53), p(27, 53)]),
            (.sideDelts, sideDelt),
            (.triceps, upperArm),
            // Широчайшие обходят заднюю дельту снизу и сходятся к центру над поясницей.
            (.lats, [
                p(34.45, 38.6), p(40, 41.5), p(39.3, 55.4), p(49.4, 67.1),
                p(49.4, 82.2), p(31.4, 82.2), p(30.2, 54.2), p(33.8, 54.2)
            ]),
            (.glutes, [p(32.6, 99.7), p(49.4, 99.7), p(49, 116.5), p(40, 119), p(33.5, 113)]),
            (.hamstrings, [p(32.2, 121), p(40, 120.4), p(48.8, 118), p(47.9, 157), p(36.8, 157)]),
            (.calves, [p(36.8, 158.4), p(47.6, 158.4), p(46.6, 180), p(43, 192), p(40, 192), p(38, 180)])
        ]
        let rhomboids = BodyRegionShape(region: .rhomboids, points: [
            p(41.5, 42.3), p(50, 46.4), p(58.5, 42.3), p(59.5, 55), p(50, 66), p(40.5, 55)
        ])
        let lowerBack = BodyRegionShape(region: .lowerBack, points: [
            p(31.9, 83.4), p(68.1, 83.4), p(67.7, 98.5), p(32.3, 98.5)
        ])
        return symmetric(paired) + [rhomboids, lowerBack]
    }()

    // MARK: - Общие для обеих фигур

    private static let sideDelt = [p(19, 44), p(21.5, 37.5), p(25.8, 35), p(25.8, 53), p(19, 53)]
    /// Спереди — бицепс, сзади — трицепс: одна и та же зона руки.
    private static let upperArm = [p(18.3, 54.2), p(27.6, 54.2), p(23, 84.3), p(15, 84.3)]

    private static func symmetric(_ leftHalves: [(BodyRegionId, [CGPoint])]) -> [BodyRegionShape] {
        leftHalves.flatMap { region, points in
            [BodyRegionShape(region: region, points: points), BodyRegionShape(region: region, points: mirrored(points))]
        }
    }

    private static func mirrored(_ points: [CGPoint]) -> [CGPoint] {
        points.map { CGPoint(x: canvasSize.width - $0.x, y: $0.y) }
    }

    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: x, y: y)
    }
}
