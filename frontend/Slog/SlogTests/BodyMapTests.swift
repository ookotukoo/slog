import CoreGraphics
import Foundation
import Testing
@testable import Slog

// MARK: - Маппинг id → регион

struct BodyRegionMappingTests {

    @Test func allEighteenGroupIdsHaveRegion() {
        let regions = (1...18).compactMap(BodyRegionId.init(muscleGroupId:))

        #expect(regions.count == 18)
        // Каждой группе — свой регион, без повторов.
        #expect(Set(regions).count == BodyRegionId.allCases.count)
    }

    @Test(arguments: [
        (1, BodyRegionId.quadriceps), (2, .hamstrings), (3, .glutes), (4, .adductors),
        (5, .calves), (6, .lowerBack), (7, .lats), (8, .traps), (9, .rhomboids),
        (10, .chest), (11, .frontDelts), (12, .sideDelts), (13, .rearDelts),
        (14, .biceps), (15, .triceps), (16, .abs), (17, .obliques), (18, .forearms)
    ])
    func idMapsToExpectedRegion(id: Int, expected: BodyRegionId) {
        #expect(BodyRegionId(muscleGroupId: id) == expected)
    }

    @Test(arguments: [0, 19, 999, -1])
    func unknownIdHasNoRegion(id: Int) {
        #expect(BodyRegionId(muscleGroupId: id) == nil)
    }
}

// MARK: - Уровни регионов

struct BodyMapSummaryTests {

    @Test func emptyResponseMakesAllRegionsGray() {
        let summary = BodyMapSummary(groups: [])

        #expect(BodyRegionId.allCases.allSatisfy { summary.level(for: $0) == .minimal })
        #expect(summary.affectedCount == 0)
        #expect(summary == .empty)
    }

    @Test func regionLevelFollowsCoefficient() {
        let summary = BodyMapSummary(groups: [
            MuscleGroupLoad(id: 10, name: "Грудь", coefficient: 24),
            MuscleGroupLoad(id: 15, name: "Трицепс", coefficient: 12),
            MuscleGroupLoad(id: 11, name: "Передняя дельта", coefficient: 5),
            MuscleGroupLoad(id: 18, name: "Предплечья", coefficient: 1.5)
        ])

        #expect(summary.level(for: .chest) == .high)
        #expect(summary.level(for: .triceps) == .medium)
        #expect(summary.level(for: .frontDelts) == .light)
        #expect(summary.level(for: .forearms) == .minimal)
        // Групп нет в ответе — нагрузки не было.
        #expect(summary.level(for: .quadriceps) == .minimal)
        #expect(summary.affectedCount == 4)
    }

    @Test func unknownIdIsShownInTableButNotOnMap() async {
        let groups = [
            MuscleGroupLoad(id: 999, name: "Шея", coefficient: 30),
            MuscleGroupLoad(id: 10, name: "Грудь", coefficient: 12)
        ]
        let vm = await HeatmapVM(service: BodyMapStubService(groups: groups))
        await vm.load()

        guard case .loaded(let table) = await vm.state else {
            Issue.record("ожидали loaded")
            return
        }
        #expect(table.map(\.id) == [999, 10])

        let summary = BodyMapSummary(groups: table)
        #expect(summary.affectedCount == 1)
        #expect(summary.levels == [.chest: .medium])
    }

    @Test func accessibilityLabelAndValue() {
        let summary = BodyMapSummary(groups: [
            MuscleGroupLoad(id: 1, name: "Квадрицепсы", coefficient: 8),
            MuscleGroupLoad(id: 3, name: "Ягодицы", coefficient: 3),
            MuscleGroupLoad(id: 999, name: "Шея", coefficient: 3)
        ])

        #expect(summary.accessibilityLabel == String(localized: "heatmap.body_map.a11y.label", defaultValue: "Схема нагрузки по мышцам за 7 дней"))
        #expect(summary.accessibilityValue == String(localized: "heatmap.body_map.a11y.value", defaultValue: "Затронуто групп: \(2) из \(18)"))
        #expect(BodyMapSummary.empty.accessibilityValue.contains("0"))
    }

    @Test func accessibilityStringsAreTranslated() {
        #expect(TestL10n.ru("heatmap.body_map.a11y.label") == "Схема нагрузки по мышцам за 7 дней")
        #expect(TestL10n.en("heatmap.body_map.a11y.label") == "Muscle load map for the last 7 days")
        #expect(TestL10n.ru("heatmap.body_map.a11y.value", "\(5) \(18)") == "Затронуто групп: 5 из 18")
        #expect(TestL10n.en("heatmap.body_map.a11y.value", "\(5) \(18)") == "Groups engaged: 5 of 18")
    }
}

// MARK: - Геометрия

struct BodyMapGeometryTests {
    /// Минимальный зазор между регионами в единицах холста (≈ 1,65–1,9 pt на экране).
    private static let minGap: CGFloat = 0.9

    @Test(arguments: BodyFigureSide.allCases)
    func everyRegionIsDrawnOnItsSide(side: BodyFigureSide) {
        let expected: Set<BodyRegionId> = switch side {
        case .front: [.chest, .frontDelts, .sideDelts, .biceps, .abs, .obliques, .quadriceps, .adductors, .forearms]
        case .back: [.traps, .rhomboids, .lats, .lowerBack, .rearDelts, .sideDelts, .triceps, .hamstrings, .glutes, .calves]
        }
        #expect(Set(BodyMapGeometry.regions(for: side).map(\.region)) == expected)
    }

    @Test func bothSidesCoverAllRegions() {
        let drawn = Set(BodyFigureSide.allCases.flatMap { BodyMapGeometry.regions(for: $0).map(\.region) })
        #expect(drawn == Set(BodyRegionId.allCases))
    }

    @Test(arguments: BodyFigureSide.allCases)
    func regionsStayInsideSilhouette(side: BodyFigureSide) {
        let silhouette = Self.silhouettePath(side)
        for (index, shape) in BodyMapGeometry.regions(for: side).enumerated() {
            let outside = BodyMapGeometry.path(for: shape).subtracting(silhouette)
            #expect(Self.area(outside) < 0.01, "регион \(shape.region) #\(index) выходит за силуэт")
        }
    }

    @Test(arguments: BodyFigureSide.allCases)
    func regionsDoNotTouch(side: BodyFigureSide) {
        let shapes = BodyMapGeometry.regions(for: side)
        let paths = shapes.map(BodyMapGeometry.path(for:))
        let expanded = paths.map { path in
            path.union(path.copy(strokingWithWidth: Self.minGap, lineCap: .round, lineJoin: .round, miterLimit: 1))
        }
        for i in shapes.indices {
            for j in shapes.indices where j > i {
                let overlap = expanded[i].intersection(paths[j])
                #expect(Self.area(overlap) < 0.01, "\(shapes[i].region) #\(i) и \(shapes[j].region) #\(j) ближе \(Self.minGap)")
            }
        }
    }

    /// Скругление меняет только углы: регион не сдвигается и не «съедается».
    @Test(arguments: BodyFigureSide.allCases)
    func roundingKeepsRegionPlaceAndSize(side: BodyFigureSide) {
        for (index, shape) in BodyMapGeometry.regions(for: side).enumerated() {
            let original = Self.polygon(shape.points).boundingBoxOfPath
            let rounded = BodyMapGeometry.path(for: shape).boundingBoxOfPath
            #expect(original.insetBy(dx: -0.01, dy: -0.01).contains(rounded), "\(shape.region) #\(index) вышел за свои границы")
            #expect(rounded.width >= original.width * 0.7, "\(shape.region) #\(index) слишком сузился")
            #expect(rounded.height >= original.height * 0.7, "\(shape.region) #\(index) слишком сузился")
        }
    }

    @Test func eyesAreOnlyOnFrontAndInsideHead() {
        #expect(BodyMapGeometry.markLines(for: .back).isEmpty)
        #expect(BodyMapGeometry.markFills(for: .back).isEmpty)

        let head = CGPath(ellipseIn: BodyMapGeometry.head, transform: nil)
        let eyeLines = BodyMapGeometry.markLines(for: .front)
            .copy(strokingWithWidth: 0.6, lineCap: .round, lineJoin: .round, miterLimit: 1)
            .intersection(CGPath(rect: BodyMapGeometry.head, transform: nil))
        #expect(Self.area(eyeLines.subtracting(head)) < 0.01, "веки выходят за голову")
        #expect(Self.area(BodyMapGeometry.markFills(for: .front).subtracting(head)) < 0.01, "радужки выходят за голову")

        // Глаз ≈ 1/5 ширины головы, как у человека, а не мультяшный.
        let leftHalf = CGRect(x: 0, y: 0, width: BodyMapGeometry.canvasSize.width / 2, height: BodyMapGeometry.head.maxY)
        let eyeWidth = eyeLines.intersection(CGPath(rect: leftHalf, transform: nil)).boundingBoxOfPath.width
        #expect(eyeWidth > BodyMapGeometry.head.width * 0.15)
        #expect(eyeWidth < BodyMapGeometry.head.width * 0.3)
    }

    @Test(arguments: BodyFigureSide.allCases)
    func marksStayInsideSilhouetteAndOffRegions(side: BodyFigureSide) {
        let silhouette = Self.silhouettePath(side)
        let lines = BodyMapGeometry.markLines(for: side)
            .copy(strokingWithWidth: 0.6, lineCap: .round, lineJoin: .round, miterLimit: 1)
        let marks = lines.union(BodyMapGeometry.markFills(for: side))
        #expect(Self.area(marks.subtracting(silhouette)) < 0.01)
        for shape in BodyMapGeometry.regions(for: side) {
            #expect(Self.area(marks.intersection(BodyMapGeometry.path(for: shape))) < 0.01, "деталь накрывает \(shape.region)")
        }
    }

    /// Спереди стопа с пальцами шире и длиннее пятки сзади — по этому и читается сторона.
    @Test func frontFeetAreWiderThanBackHeels() {
        let front = Self.feetBox(.front)
        let back = Self.feetBox(.back)
        #expect(front.width >= back.width + 4)
        #expect(front.maxY > back.maxY)
    }

    @Test func roundedPolygonCutsCornersByRadius() {
        let square = [CGPoint(x: 0, y: 0), CGPoint(x: 20, y: 0), CGPoint(x: 20, y: 20), CGPoint(x: 0, y: 20)]
        let path = BodyMapGeometry.roundedPolygon(square, radius: 5)

        #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 20, height: 20))
        #expect(!path.contains(CGPoint(x: 0.5, y: 0.5)))
        #expect(path.contains(CGPoint(x: 10, y: 0.5)))
        #expect(path.contains(CGPoint(x: 3, y: 3)))
    }

    @Test func roundedPolygonLimitsOffsetToHalfEdge() {
        // Рёбра 4 ед. при радиусе 5: отступ ограничен половиной, фигура не выворачивается.
        let narrow = [CGPoint(x: 0, y: 0), CGPoint(x: 4, y: 0), CGPoint(x: 4, y: 4), CGPoint(x: 0, y: 4)]
        let path = BodyMapGeometry.roundedPolygon(narrow, radius: 5)

        #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 4, height: 4))
        #expect(path.contains(CGPoint(x: 2, y: 2)))
    }

    @Test func silhouetteOutlineHasNoCorners() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 30), CGPoint(x: 0, y: 30)]
        var elements: [CGPathElementType] = []
        BodyMapGeometry.smoothClosedCurve(points).applyWithBlock { elements.append($0.pointee.type) }

        #expect(elements.filter { $0 == .addLineToPoint }.isEmpty)
        #expect(elements.filter { $0 == .addCurveToPoint }.count == points.count)
    }

    private static func polygon(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }

    /// Стопы — последние две детали силуэта стороны.
    private static func feetBox(_ side: BodyFigureSide) -> CGRect {
        BodyMapGeometry.silhouette(for: side).suffix(2)
            .map { BodyMapGeometry.path(for: $0).boundingBoxOfPath }
            .reduce(CGRect.null) { $0.union($1) }
    }

    private static func silhouettePath(_ side: BodyFigureSide) -> CGPath {
        BodyMapGeometry.silhouette(for: side).reduce(CGMutablePath() as CGPath) { result, part in
            result.union(BodyMapGeometry.path(for: part))
        }
    }

    /// Площадь по ограничивающему прямоугольнику — достаточно, чтобы отличить пустое пересечение от непустого.
    private static func area(_ path: CGPath) -> CGFloat {
        guard !path.isEmpty else { return 0 }
        let box = path.boundingBoxOfPath
        return box.width * box.height
    }
}

// MARK: - Helpers

private struct BodyMapStubService: HeatmapService {
    let groups: [MuscleGroupLoad]

    func fetchMuscleGroupLoad() async throws -> [MuscleGroupLoad] { groups }
}
