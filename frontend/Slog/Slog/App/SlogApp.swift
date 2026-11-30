//
//  SlogApp.swift
//  Slog
//
//  Created by Доровской Лёша on 29.11.2026.
//

import SwiftUI

@main
struct SlogApp: App {
    @State private var session = AuthSession.live()

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
        }
    }
}

private struct RootView: View {
    let session: AuthSession

    var body: some View {
        Group {
            switch session.state {
            case .checking:
                ProgressView("Загрузка…")
            case .unauthenticated:
                LoginView(session: session)
            case .authenticated(let user):
                // Плейсхолдер до Task 4 (MainTabView).
                VStack(spacing: 24) {
                    Text("Привет, \(user.name)")
                        .font(.title.bold())
                    Button("Выйти", role: .destructive) {
                        Task { await session.signOut() }
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                }
                .padding()
            }
        }
        // Только вход/регистрация: восстановление сессии при запуске (`.checking` →) без вибрации.
        .sensoryFeedback(trigger: session.state) { oldState, newState in
            if oldState == .unauthenticated, case .authenticated = newState { return .success }
            return nil
        }
    }
}
