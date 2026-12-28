import SwiftUI

/// Сводка тренировки: тоннаж, подходы, повторения, sRPE — значения с сервера (AGENTS.md §5.6).
struct TrainingMetricsView: View {
    let training: Training

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Theme.Spacing.s) { metrics }
            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.m, verticalSpacing: Theme.Spacing.xs) {
                GridRow {
                    metric(String(localized: "calendar.metrics.tonnage"), TrainingFormat.weight(training.totalWeight))
                    metric(String(localized: "calendar.metrics.sets"), "\(training.setsCount)")
                }
                GridRow {
                    metric(String(localized: "calendar.metrics.reps"), "\(training.totalReps)")
                    metric("sRPE", "\(training.sRPE)")
                }
            }
        }
    }

    @ViewBuilder
    private var metrics: some View {
        metric(String(localized: "calendar.metrics.tonnage"), TrainingFormat.weight(training.totalWeight))
        metric(String(localized: "calendar.metrics.sets"), "\(training.setsCount)")
        metric(String(localized: "calendar.metrics.reps"), "\(training.totalReps)")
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
        .accessibilityLabel(String(localized: "calendar.metrics.accessibility", defaultValue: "\(title) \(value)"))
    }
}
