import SwiftUI
import Testing
@testable import Slog

@MainActor
struct ShellTests {

    @Test func mainTabViewBuildsBody() {
        let session = AuthSession(service: ShellStubAuthService(), tokenStorage: ShellEmptyTokenStorage())
        let view = MainTabView(session: session)

        _ = view.body
        #expect(MainTabView.Tab.allCases == [.calendar, .training, .templates, .analytics, .settings])
    }

    @Test func viewStateCoversAllCases() {
        struct Workout: Equatable { let name: String }
        let states: [ViewState<Workout>] = [
            .idle, .loading, .loaded(Workout(name: "Ноги")), .empty, .error(.network)
        ]

        #expect(Set(states.map(caseName)) == ["idle", "loading", "loaded", "empty", "error"])
        #expect(ViewState.loaded(Workout(name: "Ноги")) == .loaded(Workout(name: "Ноги")))
        #expect(ViewState<Workout>.loaded(Workout(name: "Ноги")) != .loaded(Workout(name: "Спина")))
        #expect(ViewState<Workout>.error(.network) != .error(.unknown))
        #expect(ViewState<Workout>.idle != .loading)
    }

    private func caseName<T>(_ state: ViewState<T>) -> String {
        switch state {
        case .idle: return "idle"
        case .loading: return "loading"
        case .loaded: return "loaded"
        case .empty: return "empty"
        case .error: return "error"
        }
    }
}

private struct ShellEmptyTokenStorage: TokenStoring {
    func accessToken() async -> String? { nil }
    func refreshToken() async -> String? { nil }
    func save(_ tokens: AuthTokens) async throws {}
    func login() async -> String? { nil }
    func saveLogin(_ login: String?) async throws {}
    func clear() async throws {}
}

private struct ShellStubAuthService: AuthService {
    func login(credentials: UserCredentialsInput) async throws -> Token { throw AppError.unknown }
    func signUpCredentials(login: String, password: String) async throws -> Token { throw AppError.unknown }
    func refresh(refreshToken: String) async throws -> Token { throw AppError.unknown }
    func loadProfile() async throws -> UserProfile { throw AppError.unknown }
    func createProfile(_ profile: UserProfileInput) async throws -> UserProfile { throw AppError.unknown }
}
