import SwiftUI

struct SaveTrainingSheet: View {
    @Bindable var vm: ActiveTrainingVM
    let onClose: () -> Void

    @FocusState private var isCommentFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                summarySection
                if vm.showsDurationPicker {
                    durationSection
                }
                sRPESection
                commentSection
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Завершить тренировку")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена", action: onClose)
                        .disabled(vm.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if vm.isSaving {
                        ProgressView()
                    } else {
                        Button("Сохранить") { save() }
                            .disabled(!vm.canSave)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Готово") { isCommentFocused = false }
                }
            }
            .errorAlert($vm.saveError, onRetry: save)
        }
        .interactiveDismissDisabled(vm.isSaving)
        .onChange(of: vm.savedTraining) { _, training in
            if training != nil { onClose() }
        }
    }

    private func save() {
        isCommentFocused = false
        Task { await vm.saveDraft() }
    }

    // MARK: - Sections

    private var summarySection: some View {
        Section {
            LabeledContent("Тоннаж", value: TrainingSessionFormat.weight(vm.totalWeight))
            LabeledContent("Подходы", value: "\(vm.setsCount)")
            LabeledContent("Упражнения", value: "\(vm.exercises.filter { !$0.countedSets.isEmpty }.count)")
            LabeledContent("Время", value: TrainingSessionFormat.clock(seconds: vm.actualTimeAtFinish ?? vm.durationParts.totalSeconds))
        }
        .monospacedDigit()
    }

    private var durationSection: some View {
        Section {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                wheel(DurationParts.hourRange, value: vm.durationParts.hours, label: "Часы") { hours in
                    vm.setDuration(DurationParts(hours: hours, minutes: vm.durationParts.minutes, seconds: vm.durationParts.seconds))
                }
                separator
                wheel(DurationParts.minuteRange, value: vm.durationParts.minutes, label: "Минуты") { minutes in
                    vm.setDuration(DurationParts(hours: vm.durationParts.hours, minutes: minutes, seconds: vm.durationParts.seconds))
                }
                separator
                wheel(DurationParts.secondRange, value: vm.durationParts.seconds, label: "Секунды") { seconds in
                    vm.setDuration(DurationParts(hours: vm.durationParts.hours, minutes: vm.durationParts.minutes, seconds: seconds))
                }
                Spacer(minLength: 0)
            }
            .frame(height: 216)
            if vm.isDurationEdited && !vm.isDurationValid {
                Text("Длительность — не меньше 1 минуты")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.destructive)
            }
        } header: {
            Text("Длительность")
        } footer: {
            if vm.showsShortTrainingWarning {
                Label(
                    "Тренировка короче \(AppConfig.shortTrainingThresholdMinutes) минут — проверьте время",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }
        }
    }

    private func wheel(_ range: ClosedRange<Int>, value: Int, label: String, onChange: @escaping (Int) -> Void) -> some View {
        Picker(label, selection: Binding(get: { value }, set: onChange)) {
            ForEach(Array(range), id: \.self) { number in
                Text(String(format: "%02d", number))
                    .monospacedDigit()
                    .tag(number)
            }
        }
        .pickerStyle(.wheel)
        .frame(width: 60)
        .clipped()
        .accessibilityLabel(label)
    }

    private var separator: some View {
        Text(":")
            .font(.title2.monospacedDigit())
            .accessibilityHidden(true)
    }

    private var sRPESection: some View {
        Section {
            Picker("Тяжесть", selection: $vm.draftSRPE) {
                Text("—").tag(Int?.none)
                ForEach(1...10, id: \.self) { value in
                    Text("\(value)").tag(Int?.some(value))
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 150)
            .accessibilityLabel("Тяжесть тренировки от 1 до 10")
        } header: {
            Text("Тяжесть (sRPE)")
        } footer: {
            Text("Насколько тяжело было? (1 — легко, 10 — тяжело)")
        }
    }

    private var commentSection: some View {
        Section("Комментарий") {
            ZStack(alignment: .topLeading) {
                if vm.draftComment.isEmpty {
                    Text("Как прошло? (необязательно)")
                        .foregroundStyle(Theme.Palette.secondary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .accessibilityHidden(true)
                }
                TextEditor(text: $vm.draftComment)
                    .focused($isCommentFocused)
                    .frame(minHeight: 80)
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel("Комментарий")
            }
        }
    }
}
