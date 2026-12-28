import SwiftUI

struct HeatmapCard: View {
    let group: MuscleGroupLoad

    @Environment(\.colorScheme) private var colorScheme

    private var level: HeatmapColorLevel { HeatmapVM.colorLevel(for: group.coefficient) }

    // Полупрозрачная заливка поверх системного фона: текст остаётся .primary и читаем в обеих темах.
    // В тёмной теме заливка чуть плотнее, иначе на чёрном фоне цвета почти не различимы.
    private var fillOpacity: Double { colorScheme == .dark ? 0.35 : 0.22 }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(group.name)
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.Palette.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xxs) {
                Text(HeatmapFormat.load(group.coefficient))
                    .font(.system(.title, design: .rounded).weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.Palette.primary)
                Text("AU")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
            }
            // Уровень словом — цвет не единственный носитель смысла.
            Text(level.title)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Palette.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .padding(Theme.Spacing.s)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.m)
                .fill(Color(.secondarySystemBackground))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.Radius.m)
                        .fill(level.tint.opacity(fillOpacity))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.m)
                .strokeBorder(level.tint.opacity(0.6), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(group.name)
        .accessibilityValue(String(localized: "heatmap.card.a11y.value", defaultValue: "\(HeatmapFormat.load(group.coefficient)) \(level.title.lowercased())"))
    }
}

#Preview {
    HStack {
        HeatmapCard(group: MuscleGroupLoad(id: 1, name: "Грудь", coefficient: 24))
        HeatmapCard(group: MuscleGroupLoad(id: 2, name: "Трицепс", coefficient: 7.5))
    }
    .padding()
}
