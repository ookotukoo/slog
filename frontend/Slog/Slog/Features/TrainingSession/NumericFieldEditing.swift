import Foundation

/// Правила текста числового поля при фокусе и его потере — решаются только по значению.
nonisolated enum NumericFieldEditing {
    /// Ноль — значение по умолчанию: стираем, чтобы не набирать «060». Ненулевое пользователь правит сам.
    static func text<Value: Numeric>(onFocus value: Value, currentText: String) -> String {
        value == .zero ? "" : currentText
    }

    /// Пустое поле при потере фокуса — снова ноль; нечисловой ввод откатывается к текущему значению.
    static func value<Value: Numeric>(onBlur text: String, current: Value, parse: (String) -> Value?) -> Value {
        if text.trimmingCharacters(in: .whitespaces).isEmpty { return .zero }
        return parse(text) ?? current
    }
}
