import SwiftUI

struct ActiveTrainingView: View {
    @Bindable var vm: ActiveTrainingVM
    let onSaved: (Training) -> Void
    let onDiscard: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.apiClient) private var apiClient
    @FocusState private var focusedField: SetFieldID?
    @State private var collapsedExerciseIds: Set<Int> = []
    @State private var isPickerPresented = false
    @State private var isSaveSheetPresented = false
    @State private var exercisePendingRemoval: SessionExercise?
    @State private var isDiscardAlertPresented = false

    var body: some View {
        content
            .navigationTitle("Свободная тренировка")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar { toolbar }
            .safeAreaInset(edge: .top, spacing: 0) { summaryBar }
            // При вводе панель уезжала бы над клавиатуру, а List ставит поле в фокусе впритык к клавиатуре —
            // то есть под панель. Пока клавиатура открыта, «Завершить» скрыта; закрыть — «Готово».
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if focusedField == nil {
                    finishBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: focusedField == nil)
            .sheet(isPresented: $isPickerPresented) {
                ExercisePickerView(apiClient: apiClient, isAdded: vm.containsExercise(id:)) { exercise in
                    vm.addExercise(exercise)
                    collapsedExerciseIds.remove(exercise.id)
                    isPickerPresented = false
                }
            }
            .sheet(isPresented: $isSaveSheetPresented, onDismiss: finishIfSaved) {
                SaveTrainingSheet(vm: vm) {
                    isSaveSheetPresented = false
                }
            }
            .alert("Удалить тренировку?", isPresented: $isDiscardAlertPresented) {
                Button("Отмена", role: .cancel) {}
                Button("Удалить", role: .destructive) {
                    HapticEngine.warning()
                    onDiscard()
                }
            } message: {
                Text("Данные будут потеряны")
            }
            .alert(
                "Удалить упражнение?",
                isPresented: Binding(
                    get: { exercisePendingRemoval != nil },
                    set: { if !$0 { exercisePendingRemoval = nil } }
                ),
                presenting: exercisePendingRemoval
            ) { exercise in
                Button("Отмена", role: .cancel) {}
                Button("Удалить", role: .destructive) {
                    HapticEngine.warning()
                    vm.removeExercise(id: exercise.id)
                }
            } message: { exercise in
                Text("«\(exercise.name)» и все его подходы будут удалены.")
            }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if vm.exercises.isEmpty {
            EmptyStateView(
                systemImage: "dumbbell",
                title: "Добавьте упражнение",
                subtitle: "Выберите упражнение и записывайте подходы",
                action: .init(title: "Добавить упражнение") { isPickerPresented = true }
            )
        } else {
            List {
                ForEach(vm.exercises) { exercise in
                    exerciseSection(exercise)
                }
                Section {
                    Button {
                        isPickerPresented = true
                    } label: {
                        Label("Добавить упражнение", systemImage: "plus.circle.fill")
                            .font(Theme.Font.headline)
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func exerciseSection(_ exercise: SessionExercise) -> some View {
        let isExpanded = !collapsedExerciseIds.contains(exercise.id)
        return Section {
            if isExpanded {
                ForEach(Array(exercise.sets.enumerated()), id: \.element.id) { offset, set in
                    SetRowView(vm: vm, exerciseId: exercise.id, set: set, number: offset + 1, focus: $focusedField)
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
                    VStack(alignment: .leading, spacing: 2) {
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
                focusedField = nil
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

    // MARK: - Bars

    private var summaryBar: some View {
        HStack(spacing: Theme.Spacing.s) {
            summaryItem(title: "Тоннаж", value: TrainingSessionFormat.weight(vm.totalWeight))
            Divider().frame(height: 32)
            summaryItem(title: "Подходы", value: "\(vm.setsCount)")
            Divider().frame(height: 32)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                summaryItem(
                    title: "Время",
                    value: vm.elapsedSeconds(at: context.date).map(TrainingSessionFormat.clock(seconds:)) ?? "—"
                )
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func summaryItem(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Theme.Font.headline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Palette.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var finishBar: some View {
        VStack(spacing: Theme.Spacing.xxs) {
            Button {
                focusedField = nil
                vm.prepareForFinish()
                isSaveSheetPresented = true
            } label: {
                Text("Завершить")
                    .font(Theme.Font.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!vm.hasCountedSets)

            if !vm.hasCountedSets {
                Text("Добавьте хотя бы один подход")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .background(.bar)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                dismiss()
            } label: {
                Label("Свернуть", systemImage: "chevron.down")
                    .labelStyle(.titleAndIcon)
            }
            .accessibilityHint("Тренировка продолжится, вернуться можно с экрана «Тренировка»")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                focusedField = nil
                isDiscardAlertPresented = true
            } label: {
                Image(systemName: "trash")
                    .frame(minWidth: Theme.Size.minTapTarget, minHeight: Theme.Size.minTapTarget)
            }
            .tint(Theme.Palette.destructive)
            .accessibilityLabel("Удалить тренировку")
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Готово") { focusedField = nil }
        }
    }

    private func finishIfSaved() {
        if let training = vm.savedTraining {
            onSaved(training)
        }
    }
}
