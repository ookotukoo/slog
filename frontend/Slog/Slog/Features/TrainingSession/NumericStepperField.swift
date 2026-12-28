import SwiftUI

/// Числовое поле с «−»/«+» для веса и повторений.
struct NumericStepperField<Value: Numeric>: View {
    let value: Value
    let unit: String
    let keyboard: UIKeyboardType
    let accessibilityName: String
    let format: (Value) -> String
    let parse: (String) -> Value?
    let onChange: (Value) -> Void
    let onDecrement: () -> Void
    let onIncrement: () -> Void
    let canDecrement: Bool
    let fieldID: SetFieldID
    var focus: FocusState<SetFieldID?>.Binding

    @State private var text = ""

    var body: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            stepButton(systemImage: "minus", label: String(localized: "training.stepper.decrement", defaultValue: "\(accessibilityName)"), action: onDecrement)
                .disabled(!canDecrement)

            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xxs) {
                TextField("0", text: $text)
                    .keyboardType(keyboard)
                    .focused(focus, equals: fieldID)
                    .multilineTextAlignment(.trailing)
                    .font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                    .minimumScaleFactor(0.6)
                    .accessibilityLabel(accessibilityName)
                Text(unit)
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
                    .fixedSize()
            }
            .padding(.horizontal, Theme.Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.s).fill(Color(.tertiarySystemFill)))
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = fieldID }

            stepButton(systemImage: "plus", label: String(localized: "training.stepper.increment", defaultValue: "\(accessibilityName)"), action: onIncrement)
        }
        .onAppear { text = format(value) }
        .onChange(of: value) { _, newValue in
            // Не переписываем текст, пока пользователь набирает то же число («2,» → «2,5»).
            if parse(text) != newValue {
                text = format(newValue)
            }
        }
        .onChange(of: text) { _, newText in
            if let parsed = parse(newText), parsed != value {
                onChange(parsed)
            }
        }
        .onChange(of: focus.wrappedValue) { oldFocus, newFocus in
            if newFocus == fieldID, oldFocus != fieldID {
                text = NumericFieldEditing.text(onFocus: value, currentText: text)
            } else if oldFocus == fieldID, newFocus != fieldID {
                let committed = NumericFieldEditing.value(onBlur: text, current: value, parse: parse)
                if committed != value {
                    onChange(committed)
                }
                text = format(committed)
            }
        }
    }

    private func stepButton(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(Theme.Font.headline)
                .frame(width: Theme.Size.stepperTapTarget, height: Theme.Size.stepperTapTarget)
                .background(Circle().fill(Color(.secondarySystemFill)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
