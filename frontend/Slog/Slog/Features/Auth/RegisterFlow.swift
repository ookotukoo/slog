import SwiftUI

enum RegisterRoute: Hashable {
    case profile

    /// Прерванная регистрация (учётка есть, профиля нет) открывается сразу на шаге профиля.
    static func initialPath(needsProfileSetup: Bool) -> [RegisterRoute] {
        needsProfileSetup ? [.profile] : []
    }
}

/// Двухшаговый онбординг со своим `NavigationStack`: учётка → профиль.
struct RegisterFlow: View {
    let session: AuthSession
    @State private var path: [RegisterRoute]
    @Environment(\.dismiss) private var dismiss

    init(session: AuthSession) {
        self.session = session
        _path = State(initialValue: RegisterRoute.initialPath(needsProfileSetup: session.needsProfileSetup))
    }

    var body: some View {
        NavigationStack(path: $path) {
            CredentialsView(session: session)
                .navigationDestination(for: RegisterRoute.self) { route in
                    switch route {
                    case .profile:
                        ProfileSetupView(session: session)
                    }
                }
        }
        .onChange(of: session.needsProfileSetup) { _, needsProfileSetup in
            if needsProfileSetup {
                if path.isEmpty { path.append(.profile) }
            } else if session.state == .unauthenticated {
                // «Выйти» на шаге профиля — возвращаемся на экран входа.
                dismiss()
            }
        }
    }
}
