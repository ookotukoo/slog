import SwiftUI

struct LoadingView: View {
    var title: String = "Загрузка…"

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            ProgressView()
                .controlSize(.large)
            Text(title)
                .font(Theme.Font.body)
                .foregroundStyle(Theme.Palette.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LoadingView()
}
