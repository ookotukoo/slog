import SwiftUI

/// Фокус полей формы шаблона — один на экран, чтобы «Готово» над клавиатурой закрывало любое поле.
struct TemplateFieldID: Hashable {
    enum Kind: Hashable {
        case weight, repetitions, rest
    }

    let setId: UUID
    let kind: Kind
}

/// Крупное числовое поле с единицей измерения. Пустое поле — `nil`; обязательное пустое поле
/// обведено красным. Нечисловой ввод при потере фокуса откатывается к последнему значению.
struct TemplateNumberField<Value: Equatable>: View {
    let value: Value?
    let unit: String
    let keyboard: UIKeyboardType
    let accessibilityName: String
    let isRequired: Bool
    let format: (Value) -> String
    let parse: (String) -> Value?
    let onChange: (Value?) -> Void
    let fieldID: TemplateFieldID
    var focus: FocusState<TemplateFieldID?>.Binding

    @State private var text = ""

    private var isHighlighted: Bool { isRequired && value == nil }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xxs) {
            TextField("—", text: $text)
                .keyboardType(keyboard)
                .focused(focus, equals: fieldID)
                .multilineTextAlignment(.trailing)
                .font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit())
                .minimumScaleFactor(0.6)
                .accessibilityLabel(accessibilityName)
                .accessibilityValue(isHighlighted ? String(localized: "templates.field.required_empty") : "")
            Text(unit)
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.Palette.secondary)
                .fixedSize()
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.s).fill(Color(.tertiarySystemFill)))
        .overlay {
            if isHighlighted {
                RoundedRectangle(cornerRadius: Theme.Radius.s)
                    .stroke(Theme.Palette.destructive, lineWidth: 1.5)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = fieldID }
        .onAppear { text = displayText(value) }
        .onChange(of: value) { _, newValue in
            // Не переписываем текст, пока пользователь набирает то же число («2,» → «2,5»).
            if parsedText != newValue {
                text = displayText(newValue)
            }
        }
        .onChange(of: text) { _, _ in
            if isTextEmpty {
                if value != nil { onChange(nil) }
            } else if let parsed = parse(text), parsed != value {
                onChange(parsed)
            }
        }
        .onChange(of: focus.wrappedValue) { oldFocus, newFocus in
            if oldFocus == fieldID, newFocus != fieldID {
                text = displayText(value)
            }
        }
    }

    private var isTextEmpty: Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var parsedText: Value? {
        isTextEmpty ? nil : parse(text)
    }

    private func displayText(_ value: Value?) -> String {
        value.map(format) ?? ""
    }
}
