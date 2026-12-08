import SwiftUI

struct SettingsView: View {
    let session: AuthSession
    @State private var isConfirmingSignOut = false

    var body: some View {
        List {
            if let user = session.currentUser {
                Section {
                    ProfileHeader(user: user)
                }
            }

            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    Label("О приложении", systemImage: "info.circle")
                }
            }

            Section {
                Button(role: .destructive) {
                    isConfirmingSignOut = true
                } label: {
                    Text("Выйти")
                        .foregroundStyle(Theme.Palette.destructive)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                }
            }
        }
        .navigationTitle("Настройки")
        .alert("Выйти из аккаунта?", isPresented: $isConfirmingSignOut) {
            Button("Выйти", role: .destructive) {
                Task {
                    HapticEngine.warning()
                    await session.signOut()
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Чтобы снова увидеть свои тренировки, потребуется войти.")
        }
    }
}

private struct ProfileHeader: View {
    let user: UserProfile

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
                Text("\(user.weight) кг · \(user.height) см")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.Palette.secondary)
            }
        }
        .padding(.vertical, Theme.Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}

private struct AboutView: View {
    var body: some View {
        EmptyStateView(
            systemImage: "info.circle",
            title: "О приложении",
            subtitle: "Раздел в разработке"
        )
        .navigationTitle("О приложении")
        .navigationBarTitleDisplayMode(.inline)
    }
}
