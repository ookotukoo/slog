import SwiftUI

/// Ошибка под полем формы: красный текст с иконкой, чтобы смысл не держался только на цвете.
struct InlineFieldError: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle.fill")
            .font(Theme.Font.caption)
            .foregroundStyle(Theme.Palette.destructive)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    InlineFieldError(message: "Отдых — не меньше 1 секунды")
        .padding()
}
