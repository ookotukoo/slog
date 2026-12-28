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
                    .accessibilityHint("settings.profile.hint")
                }
            }

            Section {
                NavigationLink {
                    AboutView()
                } label: {
                    Label("settings.about", systemImage: "info.circle")
                }
            }

            Section {
                Button(role: .destructive) {
                    isConfirmingSignOut = true
                } label: {
                    Text("settings.sign_out")
                        .foregroundStyle(Theme.Palette.destructive)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
                }
            }
        }
        .navigationTitle("settings.title")
        .alert("settings.sign_out.confirm.title", isPresented: $isConfirmingSignOut) {
            Button("settings.sign_out", role: .destructive) {
                Task {
                    HapticEngine.warning()
                    await session.signOut()
                }
            }
            Button("common.action.cancel", role: .cancel) {}
        } message: {
            Text("settings.sign_out.confirm.message")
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
