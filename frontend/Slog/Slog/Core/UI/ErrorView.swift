import SwiftUI

struct ErrorView: View {
    let error: AppError
    let onRetry: () -> Void

    var body: some View {
        EmptyStateView(
            systemImage: "exclamationmark.triangle",
            title: "Не удалось загрузить",
            subtitle: error.message,
            action: .init(title: "Повторить", handler: onRetry)
        )
    }
}

#Preview {
    ErrorView(error: .network) {}
}
