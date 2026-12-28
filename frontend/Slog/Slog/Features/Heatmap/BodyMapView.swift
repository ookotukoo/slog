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

            for part in BodyMapGeometry.silhouette {
                context.fill(Self.path(part).applying(transform), with: .color(Color(.systemGray5)))
            }
            for shape in BodyMapGeometry.regions(for: side) {
                let tint = summary.level(for: shape.region).tint
                // Масштабируем сам контур, а не контекст, чтобы толщина обводки не зависела от размера фигуры.
                let path = Path { $0.addLines(shape.points); $0.closeSubpath() }.applying(transform)
                context.fill(path, with: .color(tint.opacity(fillOpacity)))
                context.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 1.25, lineJoin: .round))
            }
        }
    }

    private static func path(_ part: BodySilhouettePart) -> Path {
        switch part {
        case .polygon(let points):
            Path { $0.addLines(points); $0.closeSubpath() }
        case .ellipse(let rect):
            Path(ellipseIn: rect)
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
