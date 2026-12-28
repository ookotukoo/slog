import SwiftUI

/// Схема нагрузки: фигура спереди слева, сзади справа. Для VoiceOver — один элемент, регионы не озвучиваются.
struct BodyMapView: View {
    let summary: BodyMapSummary

    // Выше — схема вытесняет сетку карточек с экрана; ниже — регионы на SE становятся слишком мелкими.
    private static let maxHeight: CGFloat = 380

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            ForEach(BodyFigureSide.allCases, id: \.self) { side in
                BodyFigureView(side: side, summary: summary)
                    .aspectRatio(BodyMapGeometry.canvasSize, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: Self.maxHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.accessibilityLabel)
        .accessibilityValue(summary.accessibilityValue)
    }
}

private struct BodyFigureView: View {
    let side: BodyFigureSide
    let summary: BodyMapSummary

    @Environment(\.colorScheme) private var colorScheme

    // Как в HeatmapCard: в тёмной теме заливка плотнее, иначе на чёрном фоне цвета почти не различимы.
    private var fillOpacity: Double { colorScheme == .dark ? 0.35 : 0.22 }

    var body: some View {
        Canvas { context, size in
            let scale = min(
                size.width / BodyMapGeometry.canvasSize.width,
                size.height / BodyMapGeometry.canvasSize.height
            )
            let transform = CGAffineTransform(scaleX: scale, y: scale)

            for part in BodyMapGeometry.silhouette(for: side) {
                context.fill(Path(BodyMapGeometry.path(for: part)).applying(transform), with: .color(Color(.systemGray5)))
            }
            // Глаза и пальцы — не регионы: системные серые, контрастные к systemGray5 в обеих темах.
            context.stroke(
                Path(BodyMapGeometry.markLines(for: side)).applying(transform),
                with: .color(Color(.systemGray3)),
                // Толще — веко заливается целиком и глаз «светится» в тёмной теме.
                style: StrokeStyle(lineWidth: 0.75, lineCap: .round, lineJoin: .round)
            )
            context.fill(Path(BodyMapGeometry.markFills(for: side)).applying(transform), with: .color(Color(.systemGray)))
            for shape in BodyMapGeometry.regions(for: side) {
                let tint = summary.level(for: shape.region).tint
                // Масштабируем сам контур, а не контекст, чтобы толщина обводки не зависела от размера фигуры.
                let path = Path(BodyMapGeometry.path(for: shape)).applying(transform)
                context.fill(path, with: .color(tint.opacity(fillOpacity)))
                context.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 1.25, lineJoin: .round))
            }
        }
    }
}

#Preview {
    BodyMapView(summary: BodyMapSummary(groups: [
        MuscleGroupLoad(id: 10, name: "Грудь", coefficient: 24),
        MuscleGroupLoad(id: 15, name: "Трицепс", coefficient: 12),
        MuscleGroupLoad(id: 11, name: "Передняя дельта", coefficient: 7)
    ]))
    .padding()
}
