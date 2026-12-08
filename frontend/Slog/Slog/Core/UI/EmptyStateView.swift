import SwiftUI

struct EmptyStateView: View {
    struct Action {
        let title: String
        var isEnabled = true
        let handler: () -> Void
    }

    let systemImage: String
    let title: String
    var subtitle: String?
    var actions: [Action] = []

    init(systemImage: String, title: String, subtitle: String? = nil, actions: [Action] = []) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.actions = actions
    }

    init(systemImage: String, title: String, subtitle: String? = nil, action: Action) {
        self.init(systemImage: systemImage, title: title, subtitle: subtitle, actions: [action])
    }

    var body: some View {
        // ScrollView — чтобы на SE и при accessibility-размерах шрифта контент не обрезался.
        ScrollView {
            VStack(spacing: Theme.Spacing.m) {
                Image(systemName: systemImage)
                    .font(.system(size: Theme.Size.emptyStateIcon))
                    .foregroundStyle(Theme.Palette.secondary)
                    .accessibilityHidden(true)

                VStack(spacing: Theme.Spacing.xs) {
                    Text(title)
                        .font(Theme.Font.title)
                        .foregroundStyle(Theme.Palette.primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(Theme.Font.body)
                            .foregroundStyle(Theme.Palette.secondary)
                    }
                }
                .multilineTextAlignment(.center)

                if !actions.isEmpty {
                    VStack(spacing: Theme.Spacing.s) {
                        ForEach(actions.indices, id: \.self) { index in
                            let action = actions[index]
                            Button(action: action.handler) {
                                Text(action.title)
                                    .font(Theme.Font.headline)
                                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!action.isEnabled)
                        }
                    }
                    .padding(.top, Theme.Spacing.xs)
                }
            }
            .padding(Theme.Spacing.l)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center) { length, _ in length }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

#Preview {
    EmptyStateView(
        systemImage: "tray",
        title: "Пока пусто",
        subtitle: "Раздел в разработке",
        action: .init(title: "Обновить") {}
    )
}
