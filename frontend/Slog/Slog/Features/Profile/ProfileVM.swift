import Foundation
import Observation

@Observable
@MainActor
final class ProfileVM {
    private(set) var state: ViewState<UserProfile> = .idle
    private(set) var isEditing = false
    /// Черновик редактирования; заполняется из загруженного профиля в `startEditing()`.
    var form = ProfileForm()
    private(set) var isSaving = false
    /// Ошибка сохранения: показывается поверх формы, черновик и `state` не меняются.
    var saveError: AppError?

    @ObservationIgnored private let service: any ProfileService
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let onProfileUpdated: (UserProfile) -> Void
    @ObservationIgnored private let birthDateFormatter: DateFormatter

    /// - Parameter onProfileUpdated: сообщает сессии новый профиль после успешного `PUT /user/`.
    init(
        service: any ProfileService,
        locale: Locale = AppLocale.current,
        now: @escaping () -> Date = { .now },
        onProfileUpdated: @escaping (UserProfile) -> Void = { _ in }
    ) {
        self.service = service
        self.now = now
        self.onProfileUpdated = onProfileUpdated
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        birthDateFormatter = formatter
    }

    var canSave: Bool {
        !isSaving && !form.hasEmptyRequiredFields
    }

    func error(for field: ProfileForm.Field) -> String? {
        form.error(for: field, now: now())
    }

    func birthDateText(for profile: UserProfile) -> String {
        birthDateFormatter.string(from: profile.birthDate)
    }

    func load() async {
        state = .loading
        do {
            state = .loaded(try await service.fetchProfile())
        } catch is CancellationError {
            return
        } catch {
            state = .error(error as? AppError ?? .unknown)
        }
    }

    func retry() async {
        await load()
    }

    func startEditing() {
        guard case .loaded(let profile) = state else { return }
        form = ProfileForm(profile: profile)
        saveError = nil
        isEditing = true
    }

    func cancelEditing() {
        guard !isSaving else { return }
        isEditing = false
        saveError = nil
    }

    /// `true` — профиль сохранён, режим редактирования закрыт.
    @discardableResult
    func save() async -> Bool {
        guard canSave, let input = form.makeInput(now: now()) else { return false }
        isSaving = true
        defer { isSaving = false }
        do {
            let updated = try await service.updateProfile(input)
            state = .loaded(updated)
            isEditing = false
            onProfileUpdated(updated)
            return true
        } catch {
            saveError = error as? AppError ?? .unknown
            return false
        }
    }
}
