import SwiftUI

struct CalendarDayCell: View {
    let day: MonthGrid.Day
    let isToday: Bool
    let trainingCount: Int
    let calendar: Calendar
    let onTap: () -> Void

    private static let dotSize: CGFloat = 6
    private static let circleSize: CGFloat = 36

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Theme.Spacing.xxs) {
                Text("\(calendar.component(.day, from: day.date))")
                    .font(.body.monospacedDigit())
                    .fontWeight(isToday ? .bold : .regular)
                    // Кружок фиксирован шириной колонки (7 в ряд): на крупном шрифте число уменьшаем, а не обрезаем.
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(numberColor)
                    .frame(width: Self.circleSize, height: Self.circleSize)
                    .background {
                        if isToday {
                            Circle().fill(Theme.Palette.accent)
                        }
                    }
                Circle()
                    .fill(Theme.Palette.accent)
                    .frame(width: Self.dotSize, height: Self.dotSize)
                    .opacity(trainingCount > 0 ? (day.isInMonth ? 1 : 0.4) : 0)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isToday ? .isSelected : [])
    }

    private var numberColor: Color {
        if isToday { return .white }
        return day.isInMonth ? Theme.Palette.primary : Theme.Palette.secondary.opacity(0.5)
    }

    private var accessibilityText: String {
        var parts = [DayTitleFormatter.dayMonth(from: day.date)]
        if isToday { parts.append(String(localized: "calendar.day_cell.today")) }
        if trainingCount > 0 { parts.append(String(localized: "calendar.day_cell.trainings_count", defaultValue: "\(trainingCount)")) }
        return parts.joined(separator: ", ")
    }
}
