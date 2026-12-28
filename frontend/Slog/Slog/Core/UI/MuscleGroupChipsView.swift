import SwiftUI

/// Горизонтальный single-select фильтр по группе мышц. Повторный тап снимает выбор.
struct MuscleGroupChipsView: View {
    let groups: [MuscleGroup]
    @Binding var selectedId: Int?

    var body: some View {
        if !groups.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.xs) {
                    chip(
                        title: String(localized: "common.chips.all"),
                        isSelected: selectedId == nil,
                        label: String(localized: "common.chips.all.accessibility")
                    ) {
                        selectedId = nil
                    }
                    ForEach(groups) { group in
                        chip(title: group.name, isSelected: selectedId == group.id, label: String(localized: "common.chips.filter.accessibility", defaultValue: "\(group.name)")) {
                            selectedId = selectedId == group.id ? nil : group.id
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.xs)
            }
            .sensoryFeedback(.selection, trigger: selectedId)
        }
    }

    private func chip(title: String, isSelected: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Theme.Font.body)
                .padding(.horizontal, Theme.Spacing.m)
                .frame(minHeight: Theme.Size.minTapTarget)
                .background(
                    Capsule().fill(isSelected ? Theme.Palette.accent : Color(.secondarySystemFill))
                )
                .foregroundStyle(isSelected ? Color.white : Theme.Palette.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    MuscleGroupChipsView(
        groups: [MuscleGroup(id: 1, name: "Грудь"), MuscleGroup(id: 2, name: "Спина")],
        selectedId: .constant(1)
    )
}
