import SwiftUI

/// Отдых подхода, введённый вручную (прошлая дата и редактирование): значение ММ:СС, тап — колёса.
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
            VStack(spacing: 2) {
                Text(TrainingSessionFormat.clock(seconds: seconds))
                    .font(.system(.headline, design: .monospaced))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("Отдых")
                    .font(.caption2)
            }
            .foregroundStyle(isValid ? Theme.Palette.accent : Theme.Palette.destructive)
            .frame(minWidth: Theme.Size.stepperTapTarget, minHeight: Theme.Size.stepperTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Отдых, подход \(number)")
        .accessibilityValue(TrainingSessionFormat.clock(seconds: seconds))
        .accessibilityHint(isValid ? "Изменить отдых" : "Отдых не может быть меньше 1 секунды")
        .sheet(isPresented: $isPickerPresented) {
            RestPickerSheet(seconds: seconds, onChange: onChange)
                .presentationDetents([.height(320)])
        }
    }
}

private struct RestPickerSheet: View {
    let onChange: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Int
    @State private var seconds: Int

    init(seconds total: Int, onChange: @escaping (Int) -> Void) {
        self.onChange = onChange
        let clamped = min(max(0, total), ActiveTrainingVM.maxRestSeconds)
        _minutes = State(initialValue: clamped / 60)
        _seconds = State(initialValue: clamped % 60)
    }

    private var total: Int { minutes * 60 + seconds }

    var body: some View {
        NavigationStack {
            VStack(spacing: Theme.Spacing.xs) {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    wheel(value: $minutes, label: "Минуты")
                    Text(":")
                        .font(.title2.monospacedDigit())
                        .accessibilityHidden(true)
                    wheel(value: $seconds, label: "Секунды")
                    Spacer(minLength: 0)
                }
                .frame(height: 180)
                if total < 1 {
                    Text("Отдых — не меньше 1 секунды")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Palette.destructive)
                }
            }
            .navigationTitle("Отдых")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        onChange(total)
                        dismiss()
                    }
                    .disabled(total < 1)
                }
            }
        }
    }

    private func wheel(value: Binding<Int>, label: String) -> some View {
        Picker(label, selection: value) {
            ForEach(0...59, id: \.self) { number in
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
