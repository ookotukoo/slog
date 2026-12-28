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
    /// Гладкий замкнутый контур через опорные точки.
    case outline([CGPoint])
    case ellipse(CGRect)
}

/// Координаты схемы тела. Холст 100 × 210: при ширине фигуры ~165–190 pt единица ≈ 1,65–1,9 pt,
/// поэтому зазор между соседними регионами 1–1,2 ед. даёт на экране ~2 pt.
/// Левая половина задаётся вручную, правая — зеркально относительно x = 50.
enum BodyMapGeometry {
    static let canvasSize = CGSize(width: 100, height: 210)

    /// Радиус скругления углов региона, ед. холста (≈ 8–9 pt на SE 3 и iPhone 13 Pro).
    /// На коротких рёбрах отступ ограничен половиной ребра, поэтому узкие регионы не исчезают, а становятся капсулами.
    static let regionCornerRadius: CGFloat = 5

    static func path(for shape: BodyRegionShape) -> CGPath {
        roundedPolygon(shape.points, radius: regionCornerRadius)
    }

    static func path(for part: BodySilhouettePart) -> CGPath {
        switch part {
        case .outline(let points): smoothClosedCurve(points)
        case .ellipse(let rect): CGPath(ellipseIn: rect, transform: nil)
        }
    }

    static let head = CGRect(x: 40.5, y: 0, width: 19, height: 24)

    /// Силуэт фигуры: общий корпус плюс стопы, которые у front и back разные.
    static func silhouette(for side: BodyFigureSide) -> [BodySilhouettePart] {
        let foot = switch side {
        case .front: frontFoot
        case .back: backFoot
        }
        return commonSilhouette + [.outline(foot), .outline(mirrored(foot))]
    }

    private static let commonSilhouette: [BodySilhouettePart] = {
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
            [p(36, 158), p(48, 158), p(46, 198), p(39, 198)]
        ]
        let leftHand = CGRect(x: 7, y: 122, width: 9, height: 14)
        return [
            .ellipse(head),
            .outline([p(45, 20), p(55, 20), p(55, 30), p(45, 30)]),
            .outline(torso),
            .ellipse(leftHand),
            .ellipse(CGRect(x: canvasSize.width - leftHand.maxX, y: leftHand.minY, width: leftHand.width, height: leftHand.height))
        ]
            + leftLimbs.map { .outline($0) }
            + leftLimbs.map { .outline(mirrored($0)) }
    }()

    // MARK: - Опознавательные детали (перед / спина)

    /// Спереди носки развёрнуты к зрителю: стопа шире книзу, большой палец — с внутренней стороны.
    private static let frontFoot = [
        p(38, 194), p(46.5, 194), p(48, 199), p(49, 204), p(47.8, 206.6),
        p(41, 207.2), p(34.6, 206.6), p(33.6, 204.6), p(36, 200)
    ]
    /// Сзади видна только пятка: уже и короче, низ — полукруг.
    private static let backFoot = [
        p(39, 193), p(46, 193), p(47, 198.5), p(45.8, 203.4), p(42.5, 205),
        p(39.2, 203.4), p(38, 198.5)
    ]

    /// Миндалевидный глаз (левый для зрителя) ≈ 1/5 ширины головы: верхнее веко выпуклее нижнего.
    private static let eyeCenter = p(45.7, 11.6)
    private static let eyeHalfWidth: CGFloat = 1.9

    private static func eyelids(center: CGPoint) -> CGPath {
        let path = CGMutablePath()
        let inner = p(center.x - eyeHalfWidth, center.y)
        let outer = p(center.x + eyeHalfWidth, center.y)
        path.move(to: inner)
        path.addQuadCurve(to: outer, control: p(center.x, center.y - 1.7))
        path.addQuadCurve(to: inner, control: p(center.x, center.y + 1.1))
        path.closeSubpath()
        return path
    }

    private static var eyeCenters: [CGPoint] {
        [eyeCenter, p(canvasSize.width - eyeCenter.x, eyeCenter.y)]
    }

    /// Контуры, которые обводятся линией: веки и граница большого пальца на front. У back деталей нет — пятку отличает форма.
    static func markLines(for side: BodyFigureSide) -> CGPath {
        let path = CGMutablePath()
        guard side == .front else { return path }
        for center in eyeCenters {
            path.addPath(eyelids(center: center))
        }
        for toes in [toeLines, toeLines.map(mirrored)] {
            for line in toes {
                path.addLines(between: line)
            }
        }
        return path
    }

    /// Заливаемые детали: радужки, обрезанные веками, как у настоящего глаза.
    static func markFills(for side: BodyFigureSide) -> CGPath {
        let path = CGMutablePath()
        guard side == .front else { return path }
        for center in eyeCenters {
            let iris = CGPath(ellipseIn: CGRect(x: center.x - 0.75, y: center.y - 0.9, width: 1.5, height: 1.5), transform: nil)
            path.addPath(iris.intersection(eyelids(center: center)))
        }
        return path
    }

    /// Одна короткая насечка у переднего края отделяет большой палец; две и больше на этом масштабе читаются как когти.
    private static let toeLines: [[CGPoint]] = [
        [p(45, 204.4), p(45.2, 206.4)]
    ]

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

    // MARK: - Построение контуров

    /// В каждой вершине отступаем по обоим рёбрам и соединяем точки квадратичной кривой с вершиной в роли контрольной точки.
    static func roundedPolygon(_ points: [CGPoint], radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let count = points.count
        guard count >= 3 else { return path }
        for index in points.indices {
            let vertex = points[index]
            let start = step(from: vertex, toward: points[(index + count - 1) % count], limit: radius)
            let end = step(from: vertex, toward: points[(index + 1) % count], limit: radius)
            if index == 0 { path.move(to: start) } else { path.addLine(to: start) }
            path.addQuadCurve(to: end, control: vertex)
        }
        path.closeSubpath()
        return path
    }

    /// Замкнутый сплайн Катмулла — Рома: проходит через все точки без изломов.
    /// На выпуклом контуре кривая не заходит внутрь многоугольника, поэтому регионы остаются внутри силуэта.
    static func smoothClosedCurve(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        let count = points.count
        guard count >= 3 else { return path }
        path.move(to: points[0])
        for index in points.indices {
            let previous = points[(index + count - 1) % count]
            let current = points[index]
            let next = points[(index + 1) % count]
            let afterNext = points[(index + 2) % count]
            let control1 = CGPoint(x: current.x + (next.x - previous.x) / 6, y: current.y + (next.y - previous.y) / 6)
            let control2 = CGPoint(x: next.x - (afterNext.x - current.x) / 6, y: next.y - (afterNext.y - current.y) / 6)
            path.addCurve(to: next, control1: control1, control2: control2)
        }
        path.closeSubpath()
        return path
    }

    /// Не дальше середины ребра — иначе скругления соседних углов налезут друг на друга.
    private static func step(from vertex: CGPoint, toward target: CGPoint, limit: CGFloat) -> CGPoint {
        let dx = target.x - vertex.x
        let dy = target.y - vertex.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 0 else { return vertex }
        let distance = min(limit, length / 2)
        return CGPoint(x: vertex.x + dx / length * distance, y: vertex.y + dy / length * distance)
    }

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
