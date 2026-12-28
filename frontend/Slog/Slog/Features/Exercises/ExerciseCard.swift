import SwiftUI

struct ExerciseCard: View {
    let exercise: Exercise
    let typeName: String

    private var groupNames: String {
        exercise.muscleGroupInExercise.map(\.name).joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                HStack(spacing: Theme.Spacing.xs) {
                    Text(exercise.name)
                        .font(Theme.Font.headline)
                        .foregroundStyle(Theme.Palette.primary)
                    if exercise.isGlobal {
                        Image(systemName: "globe")
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Palette.secondary)
                            .accessibilityLabel("exercises.card.a11y.system")
                    }
                }
                Text(typeName)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
                if !groupNames.isEmpty {
                    Text(groupNames)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Palette.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(Theme.Font.caption.weight(.semibold))
                .foregroundStyle(Theme.Palette.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Theme.Spacing.xxs)
        .frame(minHeight: Theme.Size.minTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
