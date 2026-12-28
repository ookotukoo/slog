import SwiftUI

struct ErrorView: View {
    let error: AppError
    let onRetry: () -> Void

    var body: some View {
        EmptyStateView(
            systemImage: "exclamationmark.triangle",
            title: String(localized: "common.error.load_failed"),
            subtitle: error.message,
            action: .init(title: String(localized: "common.action.retry"), handler: onRetry)
        )
    }
}

#Preview {
    ErrorView(error: .network) {}
}
