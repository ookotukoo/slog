import SwiftUI

/// Длительность, sRPE и комментарий для `Form`/`List`: общие для шита сохранения и формы редактирования.
struct TrainingDraftSections: View {
    @Bindable var vm: ActiveTrainingVM
    var isCommentFocused: FocusState<Bool>.Binding

    var body: some View {
        if vm.showsDurationPicker {
            durationSection
        }
        sRPESection
        commentSection
    }

    private var durationSection: some View {
        Section {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                wheel(DurationParts.hourRange, value: vm.durationParts.hours, label: "training.wheel.hours") { hours in
                    vm.setDuration(DurationParts(hours: hours, minutes: vm.durationParts.minutes, seconds: vm.durationParts.seconds))
                }
                separator
                wheel(DurationParts.minuteRange, value: vm.durationParts.minutes, label: "training.wheel.minutes") { minutes in
                    vm.setDuration(DurationParts(hours: vm.durationParts.hours, minutes: minutes, seconds: vm.durationParts.seconds))
                }
                separator
                wheel(DurationParts.secondRange, value: vm.durationParts.seconds, label: "training.wheel.seconds") { seconds in
                    vm.setDuration(DurationParts(hours: vm.durationParts.hours, minutes: vm.durationParts.minutes, seconds: seconds))
                }
                Spacer(minLength: 0)
            }
            .frame(height: 216)
            if (vm.isDurationEdited || vm.isEditing) && !vm.isDurationValid {
                InlineFieldError(message: String(localized: "training.duration.error.min"))
            }
        } header: {
            Text("training.duration.header")
        } footer: {
            if vm.showsShortTrainingWarning {
                Label(
                    String(localized: "training.duration.short_warning", defaultValue: "\(AppConfig.shortTrainingThresholdMinutes)"),
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.orange)
            }
        }
    }

    private func wheel(_ range: ClosedRange<Int>, value: Int, label: LocalizedStringKey, onChange: @escaping (Int) -> Void) -> some View {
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
            Picker("training.srpe.picker", selection: $vm.draftSRPE) {
                Text("—").tag(Int?.none)
                ForEach(1...10, id: \.self) { value in
                    Text("\(value)").tag(Int?.some(value))
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 150)
            .accessibilityLabel("training.srpe.accessibility")
        } header: {
            Text("training.srpe.header")
        } footer: {
            Text("training.srpe.footer")
        }
    }

    private var commentSection: some View {
        Section("training.comment.header") {
            ZStack(alignment: .topLeading) {
                if vm.draftComment.isEmpty {
                    Text("training.comment.placeholder")
                        .foregroundStyle(Theme.Palette.secondary)
                        // Совпадает с внутренним отступом текста TextEditor, иначе подсказка «прыгает» при вводе.
                        .padding(.top, Theme.Spacing.xs)
                        .padding(.leading, 5)
                        .accessibilityHidden(true)
                }
                TextEditor(text: $vm.draftComment)
                    .focused(isCommentFocused)
                    .frame(minHeight: 80)
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel("training.comment.accessibility")
            }
        }
    }
}
