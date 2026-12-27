import SwiftUI

/// Секции упражнений с подходами для `List`: общие для живой сессии и формы редактирования тренировки.
struct SessionExerciseSections: View {
    let vm: ActiveTrainingVM
    var focus: FocusState<SetFieldID?>.Binding
    @Binding var collapsedExerciseIds: Set<Int>
    /// Алерт висит на `List` родителя (`exerciseRemovalAlert`): модификаторы секций SwiftUI раздаёт строкам.
    @Binding var exercisePendingRemoval: SessionExercise?
    let onAddExercise: () -> Void

    var body: some View {
        ForEach(vm.exercises) { exercise in
            exerciseSection(exercise)
        }
        Section {
            Button(action: onAddExercise) {
                Label("Добавить упражнение", systemImage: "plus.circle.fill")
                    .font(Theme.Font.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            }
        }
    }

    private func exerciseSection(_ exercise: SessionExercise) -> some View {
        let isExpanded = !collapsedExerciseIds.contains(exercise.id)
        return Section {
            if isExpanded {
                ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { offset, set in
                    SetRowView(vm: vm, exerciseId: exercise.id, set: set, number: offset + 1, focus: focus)
                }
                .onDelete { offsets in
                    for index in offsets {
                        vm.removeSet(exerciseId: exercise.id, setId: exercise.sets[index].id)
                    }
                }
                Button {
                    vm.addSet(exerciseId: exercise.id)
                } label: {
                    Label("Подход", systemImage: "plus")
                        .font(Theme.Font.headline)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                }
                .accessibilityLabel("Добавить подход: \(exercise.name)")
            }
        } header: {
            exerciseHeader(exercise, isExpanded: isExpanded)
        }
    }

    private func exerciseHeader(_ exercise: SessionExercise, isExpanded: Bool) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Button {
                withAnimation {
                    if isExpanded {
                        collapsedExerciseIds.insert(exercise.id)
                    } else {
                        collapsedExerciseIds.remove(exercise.id)
                    }
                }
            } label: {
                HStack(spacing: Theme.Spacing.xs) {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text(exercise.name)
                            .font(Theme.Font.headline)
                            .foregroundStyle(Theme.Palette.primary)
                            .textCase(nil)
                            .multilineTextAlignment(.leading)
                        Text(exerciseSubtitle(exercise))
                            .font(Theme.Font.caption)
                            .foregroundStyle(Theme.Palette.secondary)
                            .textCase(nil)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Theme.Size.minTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(exercise.name)
            .accessibilityValue(isExpanded ? "Развёрнуто" : "Свёрнуто")

            Button {
                focus.wrappedValue = nil
                exercisePendingRemoval = exercise
            } label: {
                Image(systemName: "trash")
                    .frame(width: Theme.Size.minTapTarget, height: Theme.Size.minTapTarget)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.Palette.destructive)
            .accessibilityLabel("Удалить упражнение \(exercise.name)")
        }
    }

    private func exerciseSubtitle(_ exercise: SessionExercise) -> String {
        let counted = exercise.countedSets
        guard !counted.isEmpty else { return "Нет подходов" }
        let tonnage = counted.reduce(0) { $0 + $1.weight * Double($1.reps) }
        return "Подходов: \(counted.count) · \(TrainingSessionFormat.weight(TrainingSessionFormat.roundedWeight(tonnage)))"
    }
}

extension View {
    func exerciseRemovalAlert(_ exercise: Binding<SessionExercise?>, vm: ActiveTrainingVM) -> some View {
        alert(
            "Удалить упражнение?",
            isPresented: Binding(
                get: { exercise.wrappedValue != nil },
                set: { if !$0 { exercise.wrappedValue = nil } }
            ),
            presenting: exercise.wrappedValue
        ) { pending in
            Button("Отмена", role: .cancel) {}
            Button("Удалить", role: .destructive) {
                HapticEngine.warning()
                vm.removeExercise(id: pending.id)
            }
        } message: { pending in
            Text("«\(pending.name)» и все его подходы будут удалены.")
        }
    }
}
