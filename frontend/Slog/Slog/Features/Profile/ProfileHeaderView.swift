import SwiftUI

/// Шапка профиля: имя, фамилия и логин. Общая для настроек и экрана профиля.
struct ProfileHeaderView: View {
    let user: UserProfile
    /// Пустой — логин неизвестен (вход был до того, как его начали хранить); строку не показываем.
    let login: String

    private var fullName: String {
        [user.name, user.lastName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: Theme.Size.emptyStateIcon))
                .foregroundStyle(Theme.Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(fullName)
                    .font(Theme.Font.title)
                    .foregroundStyle(Theme.Palette.primary)
                if !login.isEmpty {
                    Text(login)
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.Palette.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}
