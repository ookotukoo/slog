import SwiftUI

/// Общий вид полей Auth-форм: подпись сверху, поле, инлайн-ошибка снизу.
struct AuthField<Content: View>: View {
    let title: String
    let error: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            content
                .font(.body)
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(error == nil ? Color.clear : Color.red, lineWidth: 1)
                }
            if let error {
                InlineErrorText(message: error)
            }
        }
    }
}
