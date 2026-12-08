import SwiftUI

struct SettingsView: View {
    let session: AuthSession
    @State private var isConfirmingSignOut = false

    var body: some View {
        List {
            if let user = session.currentUser {
                Section {
                    NavigationLink {
                        ProfileView(session: session)
                    } label: {
                        ProfileHeaderView(user: user, login: session.login)
                    }
                    .accessibilityHint("Открыть профиль")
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
