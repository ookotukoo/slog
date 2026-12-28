import SwiftUI

/// Отдых подхода с ручной правкой (прошлая дата, редактирование, остановленный таймер): значение ММ:СС, тап — колёса.
struct RestField: View {
    let seconds: Int
    let number: Int
    let onChange: (Int) -> Void

    @State private var isPickerPresented = false

    private var isValid: Bool { seconds >= 1 }

    var body: some View {
        Button {
            isPickerPresented = true
        } label: {
            VStack(spacing: Theme.Spacing.xxs) {
                Text(TrainingSessionFormat.clock(seconds: seconds))
                    .font(.system(.headline, design: .monospaced))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("training.rest.label")
                    .font(.caption2)
                    // Колонка отдыха фиксированной ширины: на accessibility-размерах слово иначе обрезается до «От…».
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            .foregroundStyle(isValid ? Theme.Palette.accent : Theme.Palette.destructive)
            .frame(minWidth: Theme.Size.stepperTapTarget, minHeight: Theme.Size.stepperTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "training.rest.accessibility", defaultValue: "\(number)"))
        .accessibilityValue(TrainingSessionFormat.clock(seconds: seconds))
        .accessibilityHint(isValid
            ? LocalizedStringKey("training.rest.edit_hint")
            : LocalizedStringKey("training.rest.invalid_hint"))
        .sheet(isPresented: $isPickerPresented) {
            RestPickerSheet(seconds: seconds, onChange: onChange)
                .presentationDetents([.height(320)])
        }
    }
}

private struct RestPickerSheet: View {
    let onChange: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var input: RestInput

    init(seconds: Int, onChange: @escaping (Int) -> Void) {
        self.onChange = onChange
        _input = State(initialValue: RestInput(totalSeconds: seconds))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.xs) {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    wheel(value: $input.minutes, label: "training.wheel.minutes")
                    Text(":")
                        .font(.title2.monospacedDigit())
                        .accessibilityHidden(true)
                    wheel(value: $input.seconds, label: "training.wheel.seconds")
                    Spacer(minLength: 0)
                }
                .frame(height: 180)
                if !input.isValid {
                    InlineFieldError(message: String(localized: "training.rest.error.min"))
                }
            }
            .navigationTitle("training.rest.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("training.common.cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("training.common.done") {
                        onChange(input.totalSeconds)
                        dismiss()
                    }
                    .disabled(!input.isValid)
                }
            }
        }
    }

    private func wheel(value: Binding<Int>, label: LocalizedStringKey) -> some View {
        Picker(label, selection: value) {
            ForEach(Array(RestInput.range), id: \.self) { number in
                Text(String(format: "%02d", number))
                    .monospacedDigit()
                    .tag(number)
            }
        }
        .pickerStyle(.wheel)
        .frame(width: 80)
        .clipped()
        .accessibilityLabel(label)
    }
}
