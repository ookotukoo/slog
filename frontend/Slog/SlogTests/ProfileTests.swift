import Foundation
import Testing
@testable import Slog

// MARK: - ProfileVM: загрузка

@MainActor
struct ProfileVMLoadTests {

    @Test func loadSuccessSetsLoaded() async {
        let service = StubProfileService(fetchResults: [.success(.profileFixture)])
        let vm = makeVM(service: service)
        #expect(vm.state == .idle)

        await vm.load()

        #expect(vm.state == .loaded(.profileFixture))
        #expect(vm.isEditing == false)
    }

    @Test func loadErrorThenRetryLoads() async {
        let service = StubProfileService(fetchResults: [.failure(.network), .success(.profileFixture)])
        let vm = makeVM(service: service)

        await vm.load()
        #expect(vm.state == .error(.network))

        await vm.retry()
        #expect(vm.state == .loaded(.profileFixture))
        #expect(await service.fetchCount == 2)
    }

    @Test func birthDateUsesLocale() async {
        let vm = makeVM(service: StubProfileService(fetchResults: [.success(.profileFixture)]))

        // Точный формат (пробелы, «г.») задаёт ICU и меняется между версиями iOS — проверяем смысл.
        let text = vm.birthDateText(for: .profileFixture)
        #expect(text.contains("12"))
        #expect(text.contains("апреля"))
        #expect(text.contains("1995"))
    }

    @Test(arguments: [(12, "декабря"), (1, "января"), (5, "мая")])
    func birthDateUsesRussianGenitiveMonth(month: Int, name: String) {
        let vm = ProfileVM(service: StubProfileService(), locale: Locale(identifier: "ru_RU"))
        let birthDate = DateComponents(calendar: Calendar(identifier: .gregorian), year: 1990, month: month, day: 8).date!
        let profile = UserProfile(id: 1, name: "А", lastName: nil, weight: 80, height: 180, birthDate: birthDate, gender: .male)

        let text = vm.birthDateText(for: profile)

        #expect(text.contains("8 \(name)"))
        #expect(text.contains("1990"))
    }
}

// MARK: - ProfileVM: редактирование

@MainActor
struct ProfileVMEditTests {

    @Test func startEditingFillsFormFromProfile() async {
        let vm = await loadedVM()

        vm.startEditing()

        #expect(vm.isEditing)
        #expect(vm.form.name == "Алексей")
        #expect(vm.form.lastName == "Смирнов")
        #expect(vm.form.weight == "82")
        #expect(vm.form.height == "180")
        #expect(vm.form.birthDate == UserProfile.profileFixture.birthDate)
        #expect(vm.form.gender == .male)
    }

    @Test func startEditingIgnoredUntilLoaded() {
        let vm = makeVM(service: StubProfileService())

        vm.startEditing()

        #expect(vm.isEditing == false)
    }

    @Test func cancelEditingDiscardsDraftAndKeepsState() async {
        let service = StubProfileService(fetchResults: [.success(.profileFixture)])
        let vm = await loadedVM(service: service)
        vm.startEditing()
        vm.form.name = "Пётр"

        vm.cancelEditing()

        #expect(vm.isEditing == false)
        #expect(vm.state == .loaded(.profileFixture))
        #expect(await service.updates.isEmpty)
        vm.startEditing()
        #expect(vm.form.name == "Алексей")
    }

    @Test func saveSuccessUpdatesStateAndLeavesEditing() async {
        let updated = UserProfile(
            id: 7, name: "Пётр", lastName: nil, weight: 90, height: 185,
            birthDate: UserProfile.profileFixture.birthDate, gender: .female
        )
        let service = StubProfileService(fetchResults: [.success(.profileFixture)], updateResults: [.success(updated)])
        var reported: [UserProfile] = []
        let vm = makeVM(service: service) { reported.append($0) }
        await vm.load()
        vm.startEditing()
        vm.form.name = "  Пётр "
        vm.form.lastName = "  "
        vm.form.weight = "90"
        vm.form.height = "185"
        vm.form.gender = .female

        let saved = await vm.save()

        #expect(saved)
        #expect(vm.state == .loaded(updated))
        #expect(vm.isEditing == false)
        #expect(vm.saveError == nil)
        #expect(vm.isSaving == false)
        #expect(reported == [updated])
        #expect(await service.updates == [UserProfileInput(
            name: "Пётр", lastName: nil, weight: 90, height: 185,
            birthDate: UserProfile.profileFixture.birthDate, gender: .female
        )])
    }

    @Test func saveErrorKeepsStateAndDraftAndShowsError() async {
        let service = StubProfileService(
            fetchResults: [.success(.profileFixture)],
            updateResults: [.failure(.server("Ошибка БД"))]
        )
        var reported: [UserProfile] = []
        let vm = makeVM(service: service) { reported.append($0) }
        await vm.load()
        vm.startEditing()
        vm.form.weight = "95"

        let saved = await vm.save()

        #expect(saved == false)
        #expect(vm.state == .loaded(.profileFixture))
        #expect(vm.isEditing)
        #expect(vm.form.weight == "95")
        #expect(vm.saveError == .server("Ошибка БД"))
        #expect(vm.isSaving == false)
        #expect(reported.isEmpty)
    }

    @Test func saveRetryAfterErrorSucceeds() async {
        let service = StubProfileService(
            fetchResults: [.success(.profileFixture)],
            updateResults: [.failure(.network), .success(.profileFixture)]
        )
        let vm = await loadedVM(service: service)
        vm.startEditing()

        await vm.save()
        #expect(vm.saveError == .network)

        let saved = await vm.save()
        #expect(saved)
        #expect(vm.isEditing == false)
        #expect(await service.updates.count == 2)
    }

    @Test func invalidFormDoesNotCallServer() async {
        let service = StubProfileService(fetchResults: [.success(.profileFixture)])
        let vm = await loadedVM(service: service)
        vm.startEditing()
        vm.form.weight = "700"

        let saved = await vm.save()

        #expect(saved == false)
        #expect(vm.isEditing)
        #expect(vm.error(for: .weight) == String(localized: "auth.validation.weight.out_of_range", defaultValue: "\(1) \(699)"))
        #expect(await service.updates.isEmpty)
    }

    @Test func canSaveRequiresFilledRequiredFields() async {
        let vm = await loadedVM()
        vm.startEditing()
        #expect(vm.canSave)

        vm.form.lastName = ""
        #expect(vm.canSave, "фамилия необязательна")

        for field in [\ProfileForm.name, \.weight, \.height] {
            let original = vm.form[keyPath: field]
            vm.form[keyPath: field] = "  "
            #expect(vm.canSave == false)
            vm.form[keyPath: field] = original
        }
    }
}

// MARK: - Валидация

@MainActor
struct ProfileValidationTests {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func emptyNameIsError() {
        var form = ProfileForm(profile: .profileFixture)
        form.name = "   "

        #expect(form.error(for: .name, now: now) == String(localized: "auth.validation.name.empty"))
        #expect(form.makeInput(now: now) == nil)
    }

    @Test(arguments: [
        ("0", false), ("1", true), ("699", true), ("700", false), ("-5", false), ("82.5", false), ("", false)
    ])
    func weightBounds(raw: String, isValid: Bool) {
        var form = ProfileForm(profile: .profileFixture)
        form.weight = raw

        #expect((form.error(for: .weight, now: now) == nil) == isValid)
        #expect((form.makeInput(now: now) != nil) == isValid)
    }

    @Test(arguments: [("30", false), ("31", true), ("299", true), ("300", false)])
    func heightBounds(raw: String, isValid: Bool) {
        var form = ProfileForm(profile: .profileFixture)
        form.height = raw

        #expect((form.error(for: .height, now: now) == nil) == isValid)
    }

    @Test func futureBirthDateIsError() {
        var form = ProfileForm(profile: .profileFixture)
        form.birthDate = now.addingTimeInterval(86_400)

        #expect(form.error(for: .birthDate, now: now) == String(localized: "auth.validation.birth_date.future"))
        #expect(form.makeInput(now: now) == nil)
    }

    @Test func unknownGenderFromServerMustBeChosen() {
        var form = ProfileForm(profile: .profileFixture)
        form.gender = .unknown("X")

        #expect(form.error(for: .gender, now: now) == String(localized: "auth.validation.gender.empty"))
        #expect(form.makeInput(now: now) == nil)
    }

    @Test func tooLongLastNameIsError() {
        var form = ProfileForm(profile: .profileFixture)
        form.lastName = String(repeating: "я", count: 71)

        #expect(form.error(for: .lastName, now: now) != nil)
    }

    @Test func formRoundTripsProfile() {
        let form = ProfileForm(profile: .profileFixture)

        #expect(form.makeInput(now: now) == UserProfileInput(
            name: "Алексей", lastName: "Смирнов", weight: 82, height: 180,
            birthDate: UserProfile.profileFixture.birthDate, gender: .male
        ))
    }
}

// MARK: - Сериализация и запросы

struct ProfileRequestTests {

    @Test func fetchRequestMatchesContract() {
        let request = LiveProfileService.fetchRequest

        #expect(request.method == .get)
        #expect(request.path == "/user/")
        #expect(request.requiresAuth)
    }

    @Test func updateRequestIsPutWithAllFields() throws {
        let input = UserProfileInput(
            name: "Алексей", lastName: "Смирнов", weight: 82, height: 180,
            birthDate: UserProfile.profileFixture.birthDate, gender: .female
        )
        let request = LiveProfileService.updateRequest(input)

        #expect(request.method == .put)
        #expect(request.path == "/user/")
        #expect(request.requiresAuth)
        guard case .json(let body) = request.body else {
            Issue.record("Ожидалось JSON-тело")
            return
        }
        let json = try jsonObject(body)
        #expect(Set(json.keys) == ["name", "last_name", "weight", "height", "age", "gender"])
        #expect(json["name"] as? String == "Алексей")
        #expect(json["last_name"] as? String == "Смирнов")
        #expect(json["weight"] as? Int == 82)
        #expect(json["height"] as? Int == 180)
        #expect(json["age"] as? String == "1995-04-12")
        #expect(json["gender"] as? String == "F")
    }

    /// PUT — полная замена: пустая фамилия должна уйти явным `null`, а не пропасть из тела.
    @Test func updateRequestSendsExplicitNullLastName() throws {
        let input = UserProfileInput(
            name: "Алексей", lastName: nil, weight: 82, height: 180,
            birthDate: UserProfile.profileFixture.birthDate, gender: .male
        )
        guard case .json(let body) = LiveProfileService.updateRequest(input).body else {
            Issue.record("Ожидалось JSON-тело")
            return
        }
        let json = try jsonObject(body)

        #expect(json.keys.contains("last_name"))
        #expect(json["last_name"] is NSNull)
    }

    private func jsonObject(_ body: any Encodable & Sendable) throws -> [String: Any] {
        let data = try JSONCoding.makeEncoder().encode(body)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}

// MARK: - Helpers

@MainActor
private func makeVM(
    service: StubProfileService,
    onProfileUpdated: @escaping (UserProfile) -> Void = { _ in }
) -> ProfileVM {
    ProfileVM(
        service: service,
        locale: Locale(identifier: "ru_RU"),
        now: { Date(timeIntervalSince1970: 1_800_000_000) },
        onProfileUpdated: onProfileUpdated
    )
}

@MainActor
private func loadedVM(service: StubProfileService? = nil) async -> ProfileVM {
    let vm = makeVM(service: service ?? StubProfileService(fetchResults: [.success(.profileFixture)]))
    await vm.load()
    return vm
}

private extension UserProfile {
    static let profileFixture = UserProfile(
        id: 7, name: "Алексей", lastName: "Смирнов", weight: 82, height: 180,
        birthDate: DateComponents(calendar: Calendar(identifier: .gregorian), year: 1995, month: 4, day: 12).date!,
        gender: .male
    )
}

private actor StubProfileService: ProfileService {
    private var fetchResults: [Result<UserProfile, AppError>]
    private var updateResults: [Result<UserProfile, AppError>]
    private(set) var fetchCount = 0
    private(set) var updates: [UserProfileInput] = []

    init(
        fetchResults: [Result<UserProfile, AppError>] = [],
        updateResults: [Result<UserProfile, AppError>] = []
    ) {
        self.fetchResults = fetchResults
        self.updateResults = updateResults
    }

    func fetchProfile() async throws -> UserProfile {
        fetchCount += 1
        guard !fetchResults.isEmpty else { throw AppError.unknown }
        return try fetchResults.removeFirst().get()
    }

    func updateProfile(_ profile: UserProfileInput) async throws -> UserProfile {
        updates.append(profile)
        guard !updateResults.isEmpty else { throw AppError.unknown }
        return try updateResults.removeFirst().get()
    }
}
