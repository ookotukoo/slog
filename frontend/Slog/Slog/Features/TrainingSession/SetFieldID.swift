import Foundation

/// Фокус числовых полей сессии — один на экран, чтобы «Готово» над клавиатурой закрывало любое поле.
struct SetFieldID: Hashable {
    enum Kind: Hashable {
        case weight, reps
    }

    let setId: UUID
    let kind: Kind
}
