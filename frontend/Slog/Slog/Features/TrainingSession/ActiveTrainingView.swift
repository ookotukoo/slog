import SwiftUI

struct ActiveTrainingView: View {
    /// Как уйти с экрана, не сохраняя.
    enum ExitStyle {
        /// Таб «Тренировка»: сессия живёт дальше, удалить — корзиной.
        case collapse
        /// Тренировка за выбранный день: сессию негде хранить, уход = отказ от неё.
        case cancel
    }

    @Bindable var vm: ActiveTrainingVM
    var exitStyle: ExitStyle = .collapse
    let onSaved: (Training) -> Void
    let onDiscard: () -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: SetFieldID?
    @State private var collapsedExerciseIds: Set<Int> = []
    @State private var isPickerPresented = false
    @State private var isSaveSheetPresented = false
    @State private var isDiscardAlertPresented = false
    @State private var exercisePendingRemoval: SessionExercise?

    var body: some View {
        content
            .navigationTitle(vm.title)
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
                ExercisePickerView(
                    title: String(localized: "training.exercise.add"),
                    excludedExerciseIds: Set(vm.exercises.map(\.id)),
                    onSelect: { exercise in
                        vm.addExercise(exercise)
                        collapsedExerciseIds.remove(exercise.id)
                    }
                )
            }
            .sheet(isPresented: $isSaveSheetPresented, onDismiss: finishIfSaved) {
                SaveTrainingSheet(vm: vm) {
                    isSaveSheetPresented = false
                }
            }
            .alert("training.discard_alert.title", isPresented: $isDiscardAlertPresented) {
                Button("training.common.cancel", role: .cancel) {}
                Button("training.common.delete", role: .destructive) {
                    HapticEngine.warning()
                    onDiscard()
                }
            } message: {
                Text("training.discard_alert.message")
            }
    }

    // MARK: - Content

    private var content: some View {
        TrafficLightBannerHost(
            isLiveTraining: TrafficLightVM.isLiveTraining(mode: vm.mode, startTime: vm.startTime)
        ) { banner in
            exercisesContent(banner: banner)
        }
    }

    /// Один `List` и для пустой тренировки: смена контейнера сдвигала бы баннер при первом упражнении.
    private func exercisesContent(banner: TrafficLightBanner?) -> some View {
        List {
            if let banner {
                // Заголовок секции, а не строка: углы строки insetGrouped обрезает система своим радиусом.
                Section {} header: {
                    banner
                        .textCase(nil)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            }
            if vm.exercises.isEmpty {
                emptyState
            } else {
                SessionExerciseSections(
                    vm: vm,
                    focus: $focusedField,
                    collapsedExerciseIds: $collapsedExerciseIds,
                    exercisePendingRemoval: $exercisePendingRemoval,
                    onAddExercise: { isPickerPresented = true }
                )
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, Theme.Spacing.s, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .exerciseRemovalAlert($exercisePendingRemoval, vm: vm)
    }

    // Не EmptyStateView: он сам ScrollView на высоту экрана и в строке списка обрезается.
    private var emptyState: some View {
        Section {
            VStack(spacing: Theme.Spacing.m) {
                Image(systemName: "dumbbell")
                    .font(.system(size: Theme.Size.emptyStateIcon))
                    .foregroundStyle(Theme.Palette.secondary)
                    .accessibilityHidden(true)
                VStack(spacing: Theme.Spacing.xs) {
                    Text("training.active.empty.title")
                        .font(Theme.Font.title)
                    Text("training.active.empty.subtitle")
                        .foregroundStyle(Theme.Palette.secondary)
                }
                .multilineTextAlignment(.center)
                Button {
                    isPickerPresented = true
                } label: {
                    Text("training.exercise.add")
                        .font(Theme.Font.headline)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, Theme.Spacing.xs)
            }
            .padding(.vertical, Theme.Spacing.xl * 2)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Bars

    private var summaryBar: some View {
        HStack(spacing: Theme.Spacing.s) {
            summaryItem(title: "training.summary.tonnage", value: TrainingSessionFormat.weight(vm.totalWeight))
            Divider().frame(height: 32)
            summaryItem(title: "training.summary.sets", value: "\(vm.setsCount)")
            Divider().frame(height: 32)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                summaryItem(
                    title: "training.summary.time",
                    value: vm.elapsedSeconds(at: context.date).map(TrainingSessionFormat.clock(seconds:)) ?? "—"
                )
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func summaryItem(title: LocalizedStringKey, value: String) -> some View {
        VStack(spacing: Theme.Spacing.xxs) {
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
                Text("training.active.finish_button")
                    .font(Theme.Font.headline)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!vm.hasCountedSets)

            if !vm.hasCountedSets {
                Text("training.active.finish_disabled_hint")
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
        switch exitStyle {
        case .collapse:
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Label("training.active.collapse", systemImage: "chevron.down")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityHint("training.active.collapse_hint")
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
                .accessibilityLabel("training.active.delete")
            }
        case .cancel:
            ToolbarItem(placement: .topBarLeading) {
                Button("training.common.cancel") {
                    focusedField = nil
                    if vm.hasChanges {
                        isDiscardAlertPresented = true
                    } else {
                        onDiscard()
                    }
                }
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("training.common.done") { focusedField = nil }
        }
    }

    private func finishIfSaved() {
        if let training = vm.savedTraining {
            onSaved(training)
        }
    }
}
