import SwiftUI

private struct ErrorAlertModifier: ViewModifier {
    @Binding var error: AppError?
    let onRetry: (() -> Void)?

    func body(content: Content) -> some View {
        content.alert(
            "common.error.title",
            isPresented: Binding(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            ),
            presenting: error
        ) { _ in
            if let onRetry {
                Button("common.action.retry", action: onRetry)
                Button("common.action.cancel", role: .cancel) {}
            } else {
                Button("common.action.ok", role: .cancel) {}
            }
        } message: { error in
            Text(error.message)
        }
    }
}

extension View {
    func errorAlert(_ error: Binding<AppError?>, onRetry: (() -> Void)? = nil) -> some View {
        modifier(ErrorAlertModifier(error: error, onRetry: onRetry))
    }
}
