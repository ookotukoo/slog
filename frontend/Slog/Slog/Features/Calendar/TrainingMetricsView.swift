import SwiftUI

/// Сводка тренировки: тоннаж, подходы, повторения, sRPE — значения с сервера (AGENTS.md §5.6).
struct TrainingMetricsView: View {
    let training: Training

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Theme.Spacing.s) { metrics }
            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.m, verticalSpacing: Theme.Spacing.xs) {
                GridRow {
                    metric("Тоннаж", TrainingFormat.weight(training.totalWeight))
                    metric("Подходы", "\(training.setsCount)")
                }
                GridRow {
                    metric("Повторения", "\(training.totalReps)")
                    metric("sRPE", "\(training.sRPE)")
                }
            }
        }
    }

    @ViewBuilder
    private var metrics: some View {
        metric("Тоннаж", TrainingFormat.weight(training.totalWeight))
        metric("Подходы", "\(training.setsCount)")
        metric("Повторения", "\(training.totalReps)")
        metric("sRPE", "\(training.sRPE)")
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text(value)
                .font(Theme.Font.headline.monospacedDigit())
                .foregroundStyle(Theme.Palette.primary)
            Text(title)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Palette.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
    }
}
