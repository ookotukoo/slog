import Foundation
import Testing
@testable import Slog

// MARK: - DraftStorage (файл)

struct DraftStorageFileTests {

    @Test func saveLoadDeleteRoundTrip() async throws {
        let storage = DraftStorage(fileURL: makeTempURL())

        try await storage.save(.sample)
        #expect(try await storage.load() == .sample)

        try await storage.delete()
        #expect(try await storage.load() == nil)
    }

    @Test func missingFileLoadsNil() async throws {
        let storage = DraftStorage(fileURL: makeTempURL())

        #expect(try await storage.load() == nil)
        // Удаление несуществующего черновика — не ошибка.
        try await storage.delete()
    }

    @Test func corruptedFileLoadsNil() async throws {
        let url = makeTempURL()
        try Data("{\"version\": 1, \"exercises\": [".utf8).write(to: url)

        #expect(try await DraftStorage(fileURL: url).load() == nil)
    }

    @Test func unknownVersionLoadsNil() async throws {
        let url = makeTempURL()
        var draft = TrainingDraft.sample
        draft.version = 99
        try DraftStorage.makeEncoder().encode(draft).write(to: url)

        #expect(try await DraftStorage(fileURL: url).load() == nil)
    }

    @Test func saveOverwritesPreviousDraft() async throws {
        let storage = DraftStorage(fileURL: makeTempURL())
        var newer = TrainingDraft.sample
        newer.comment = "Новый"

        try await storage.save(.sample)
        try await storage.save(newer)

        #expect(try await storage.load() == newer)
    }

    @Test func jsonKeepsAllFields() throws {
        let data = try DraftStorage.makeEncoder().encode(TrainingDraft.sample)
        let decoded = try DraftStorage.makeDecoder().decode(TrainingDraft.self, from: data)

        #expect(decoded == .sample)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["version"] as? Int == 1)
        #expect(json["userId"] as? Int == 7)
        #expect(json["sRPE"] as? Int == 8)
        #expect(json["comment"] as? String == "Тяжёлый день")
        let exercises = try #require(json["exercises"] as? [[String: Any]])
        let sets = try #require(exercises.first?["sets"] as? [[String: Any]])
        #expect(sets.count == 3)
        #expect(sets[0]["weight"] as? Double == 62.5)
        #expect(sets[0]["repetitions"] as? Int == 8)
        #expect(sets[0]["rest"] as? Int == 95)
        #expect(sets[0]["isCompleted"] as? Bool == true)
        // nil не пишется в файл, а при чтении снова становится nil.
        #expect(sets[2]["rest"] == nil)
        #expect(decoded.exercises[0].sets[2].rest == nil)
    }

    @Test func startTimeKeepsSubseconds() throws {
        var draft = TrainingDraft.sample
        draft.startTime = Date(timeIntervalSince1970: 1_800_000_000.25)

        let data = try DraftStorage.makeEncoder().encode(draft)
        let decoded = try DraftStorage.makeDecoder().decode(TrainingDraft.self, from: data)

        #expect(decoded.startTime == draft.startTime)
    }

    @Test func nilSRPESurvivesRoundTrip() throws {
        var draft = TrainingDraft.sample
        draft.sRPE = nil

        let data = try DraftStorage.makeEncoder().encode(draft)

        #expect(try DraftStorage.makeDecoder().decode(TrainingDraft.self, from: data).sRPE == nil)
    }

    private func makeTempURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "draft-\(UUID().uuidString).json")
    }
}

// MARK: - Возраст черновика

struct DraftRestorableTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func twentyThreeHoursIsRestorable() {
        #expect(DraftStorage.isRestorable(draft(startedHoursAgo: 23), now: now))
    }

    @Test func justUnderDayIsRestorable() {
        #expect(DraftStorage.isRestorable(draft(startedSecondsAgo: 24 * 3600 - 1), now: now))
    }

    /// Граница: ровно 24 часа — уже не восстанавливаем.
    @Test func exactlyDayIsNotRestorable() {
        #expect(!DraftStorage.isRestorable(draft(startedHoursAgo: 24), now: now))
    }

    @Test func dayAndMinuteIsNotRestorable() {
        #expect(!DraftStorage.isRestorable(draft(startedSecondsAgo: 24 * 3600 + 60), now: now))
    }

    @Test func startInFutureIsNotRestorable() {
        #expect(!DraftStorage.isRestorable(draft(startedSecondsAgo: -60), now: now))
    }

    private func draft(startedHoursAgo hours: Double) -> TrainingDraft {
        draft(startedSecondsAgo: hours * 3600)
    }

    private func draft(startedSecondsAgo seconds: TimeInterval) -> TrainingDraft {
        var draft = TrainingDraft.sample
        draft.startTime = now.addingTimeInterval(-seconds)
        return draft
    }
}

// MARK: - Проверка при запуске

struct DraftLaunchCheckTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func freshOwnDraftIsOffered() async {
        let storage = SpyDraftStorage(stored: draft(startedHoursAgo: 1, userId: 7))

        let found = await storage.takeRestorableDraft(userId: 7, now: now)

        #expect(found == draft(startedHoursAgo: 1, userId: 7))
        #expect(await storage.deleteCount == 0)
    }

    @Test func noDraftIsNotOffered() async {
        let storage = SpyDraftStorage()

        #expect(await storage.takeRestorableDraft(userId: 7, now: now) == nil)
        #expect(await storage.deleteCount == 0)
    }

    @Test func staleDraftIsDeletedSilently() async {
        let storage = SpyDraftStorage(stored: draft(startedHoursAgo: 25, userId: 7))

        #expect(await storage.takeRestorableDraft(userId: 7, now: now) == nil)
        #expect(await storage.stored == nil)
        #expect(await storage.deleteCount == 1)
    }

    @Test func foreignDraftIsDeleted() async {
        let storage = SpyDraftStorage(stored: draft(startedHoursAgo: 1, userId: 99))

        #expect(await storage.takeRestorableDraft(userId: 7, now: now) == nil)
        #expect(await storage.stored == nil)
    }

    @Test func corruptedFileIsNotOffered() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "draft-\(UUID().uuidString).json")
        try Data("not json".utf8).write(to: url)

        #expect(await DraftStorage(fileURL: url).takeRestorableDraft(userId: 7, now: now) == nil)
    }

    private func draft(startedHoursAgo hours: Double, userId: Int) -> TrainingDraft {
        var draft = TrainingDraft.sample
        draft.userId = userId
        draft.startTime = now.addingTimeInterval(-hours * 3600)
        return draft
    }
}

// MARK: - Автосохранение в ActiveTrainingVM

@MainActor
struct DraftAutosaveTests {

    @Test func seriesOfChangesSavesOnlyLastState() async throws {
        let storage = SpyDraftStorage()
        let vm = makeLiveSession(storage: storage, debounce: .seconds(1))

        vm.addExercise(.draftBench)
        vm.addSet(exerciseId: Exercise.draftBench.id)
        let setId = try #require(vm.exercises.first?.sets.first?.id)
        vm.updateSet(exerciseId: Exercise.draftBench.id, setId: setId, weight: 80, reps: 5)
        vm.draftComment = "Лёгкая"
        vm.draftSRPE = 6

        // Изменения не ждут диска: пока не прошёл debounce, записи нет.
        #expect(await storage.saved.isEmpty)

        await vm.pendingDraftWrite?.value

        let saved = await storage.saved
        #expect(saved.count == 1)
        let draft = try #require(saved.last)
        #expect(draft.userId == 7)
        #expect(draft.comment == "Лёгкая")
        #expect(draft.sRPE == 6)
        #expect(draft.exercises == [
            DraftExercise(id: Exercise.draftBench.id, name: "Жим лёжа", sets: [
                DraftSet(weight: 80, repetitions: 5, rest: nil, isCompleted: false)
            ])
        ])
    }

    @Test func spacedChangesSaveEach() async {
        let storage = SpyDraftStorage()
        let vm = makeLiveSession(storage: storage)

        vm.addExercise(.draftBench)
        await vm.pendingDraftWrite?.value
        vm.removeExercise(id: Exercise.draftBench.id)
        await vm.pendingDraftWrite?.value

        let saved = await storage.saved
        #expect(saved.count == 2)
        #expect(saved.last?.exercises.isEmpty == true)
    }

    @Test func restTimerAndCompletionAreSaved() async throws {
        let clock = DraftTestClock()
        let storage = SpyDraftStorage()
        let vm = makeLiveSession(storage: storage, clock: clock)
        vm.addExercise(.draftBench)
        vm.addSet(exerciseId: Exercise.draftBench.id)
        let setId = try #require(vm.exercises.first?.sets.first?.id)
        vm.updateSet(exerciseId: Exercise.draftBench.id, setId: setId, weight: 60, reps: 10)

        vm.startRestTimer(exerciseId: Exercise.draftBench.id, setId: setId)
        await vm.pendingDraftWrite?.value
        // Бегущий таймер в черновик не попадает: подход выполнен, отдых ещё не замерен.
        #expect(await storage.saved.last?.exercises.first?.sets.first
            == DraftSet(weight: 60, repetitions: 10, rest: nil, isCompleted: true))

        clock.advance(90)
        vm.stopRestTimer(exerciseId: Exercise.draftBench.id, setId: setId)
        await vm.pendingDraftWrite?.value
        #expect(await storage.saved.last?.exercises.first?.sets.first?.rest == 90)
    }

    @Test func successfulSaveDeletesDraft() async throws {
        let storage = SpyDraftStorage()
        let service = DraftStubTrainingService(result: .success(.draftSaved))
        let clock = DraftTestClock()
        // Длинный debounce: запись гарантированно ещё ждёт, когда приходит ответ сервера.
        let vm = makeLiveSession(storage: storage, service: service, clock: clock, debounce: .seconds(30))
        vm.addExercise(.draftBench)
        vm.addSet(exerciseId: Exercise.draftBench.id)
        let setId = try #require(vm.exercises.first?.sets.first?.id)
        vm.updateSet(exerciseId: Exercise.draftBench.id, setId: setId, weight: 60, reps: 10)
        clock.advance(1200)

        await vm.save(sRPE: 7, comment: nil)
        await vm.pendingDraftWrite?.value

        #expect(vm.savedTraining == .draftSaved)
        #expect(await storage.deleteCount == 1)
        #expect(await storage.stored == nil)
        // Отложенная запись, запланированная до сохранения, черновик не воскрешает.
        #expect(await storage.saved.isEmpty)
    }

    @Test func failedSaveKeepsDraft() async throws {
        let storage = SpyDraftStorage()
        let service = DraftStubTrainingService(result: .failure(.network))
        let clock = DraftTestClock()
        let vm = makeLiveSession(storage: storage, service: service, clock: clock)
        vm.addExercise(.draftBench)
        vm.addSet(exerciseId: Exercise.draftBench.id)
        let setId = try #require(vm.exercises.first?.sets.first?.id)
        vm.updateSet(exerciseId: Exercise.draftBench.id, setId: setId, weight: 60, reps: 10)
        clock.advance(1200)

        await vm.save(sRPE: 7, comment: nil)
        await vm.pendingDraftWrite?.value

        #expect(await storage.deleteCount == 0)
        #expect(await storage.stored != nil)
    }

    @Test func discardDeletesDraft() async {
        let storage = SpyDraftStorage()
        let home = TrainingHomeVM(userId: 7, draftStorage: storage, draftDebounce: .milliseconds(10))
        home.startFreeTraining(service: DraftStubTrainingService())
        let session = home.activeSession
        session?.addExercise(.draftBench)
        await session?.pendingDraftWrite?.value
        #expect(await storage.stored != nil)

        home.discardSession()
        await session?.pendingDraftWrite?.value

        #expect(await storage.stored == nil)
        #expect(await storage.deleteCount == 1)
        #expect(home.screen == .start)
    }

    @Test func editModeDoesNotTouchDraft() async {
        let storage = SpyDraftStorage()
        let vm = ActiveTrainingVM(
            editing: .draftSaved,
            service: DraftStubTrainingService(),
            feedback: .silent
        )

        vm.addExercise(.draftBench)
        vm.draftComment = "Правка"
        vm.deleteDraft()
        await vm.pendingDraftWrite?.value

        #expect(vm.pendingDraftWrite == nil)
        #expect(await storage.saved.isEmpty)
        #expect(await storage.deleteCount == 0)
    }

    @Test func pastDateSessionDoesNotSaveDraft() async {
        let storage = SpyDraftStorage()
        let clock = DraftTestClock()
        let vm = ActiveTrainingVM(
            trainingDate: clock.now.addingTimeInterval(-3 * 86_400),
            service: DraftStubTrainingService(),
            feedback: .silent,
            now: { clock.now },
            draftAutosave: .init(userId: 7, storage: storage, debounce: .milliseconds(10))
        )

        vm.addExercise(.draftBench)
        await vm.pendingDraftWrite?.value

        #expect(await storage.saved.isEmpty)
    }

    @Test func sessionWithoutOwnerDoesNotSaveDraft() async {
        let home = TrainingHomeVM()
        home.startFreeTraining(service: DraftStubTrainingService())

        home.activeSession?.addExercise(.draftBench)

        #expect(home.activeSession?.pendingDraftWrite == nil)
    }
}

// MARK: - Создание из календаря / DayDetail

@MainActor
struct DraftCreateFlowTests {

    @Test func todayFreeTrainingSavesDraft() async {
        let storage = SpyDraftStorage()
        let clock = DraftTestClock()
        let flow = TrainingCreateFlow(feedback: .silent, now: { clock.now })

        flow.begin(date: clock.now)
        flow.choose(.free, service: DraftStubTrainingService(), draftAutosave: autosave(storage))
        flow.session?.addExercise(.draftBench)
        await flow.session?.pendingDraftWrite?.value

        let saved = await storage.saved.last
        #expect(saved?.userId == 7)
        #expect(saved?.startTime == clock.now)
        #expect(saved?.exercises.map(\.id) == [Exercise.draftBench.id])
    }

    @Test func todayTemplateTrainingSavesDraft() async {
        let storage = SpyDraftStorage()
        let clock = DraftTestClock()
        let flow = TrainingCreateFlow(feedback: .silent, now: { clock.now })

        flow.begin(date: clock.now)
        flow.choose(.template, service: DraftStubTrainingService())
        flow.pickTemplate(.draftTemplate, exerciseName: { _ in "Жим лёжа" },
                          service: DraftStubTrainingService(), draftAutosave: autosave(storage))
        flow.templatePickerDidDismiss()
        // Подходы шаблона бережём сразу, до первой правки.
        await flow.session?.pendingDraftWrite?.value

        #expect(await storage.saved.last?.exercises.first?.sets.count == 2)
    }

    @Test func pastDateFromCalendarDoesNotSaveDraft() async {
        let storage = SpyDraftStorage()
        let clock = DraftTestClock()
        let flow = TrainingCreateFlow(feedback: .silent, now: { clock.now })

        flow.begin(date: clock.now.addingTimeInterval(-2 * 86_400))
        flow.choose(.free, service: DraftStubTrainingService(), draftAutosave: autosave(storage))
        flow.session?.addExercise(.draftBench)
        await flow.session?.pendingDraftWrite?.value

        #expect(await storage.saved.isEmpty)
    }

    @Test func cancelDeletesOwnDraft() async {
        let storage = SpyDraftStorage()
        let clock = DraftTestClock()
        let flow = TrainingCreateFlow(feedback: .silent, now: { clock.now })
        flow.begin(date: clock.now)
        flow.choose(.free, service: DraftStubTrainingService(), draftAutosave: autosave(storage))
        let session = flow.session
        session?.addExercise(.draftBench)
        await session?.pendingDraftWrite?.value

        flow.discard()
        await session?.pendingDraftWrite?.value

        #expect(flow.session == nil)
        #expect(await storage.stored == nil)
    }

    /// Файл один: «Отмена» в календаре не стирает черновик другой сессии (таба «Тренировка»).
    @Test func cancelKeepsForeignSessionDraft() async {
        let storage = SpyDraftStorage(stored: .sample)
        let clock = DraftTestClock()
        let flow = TrainingCreateFlow(feedback: .silent, now: { clock.now })
        flow.begin(date: clock.now)
        flow.choose(.free, service: DraftStubTrainingService(), draftAutosave: autosave(storage))
        let session = flow.session

        flow.discard()
        await session?.pendingDraftWrite?.value

        #expect(await storage.stored == .sample)
        #expect(await storage.deleteCount == 0)
    }

    private func autosave(_ storage: SpyDraftStorage) -> ActiveTrainingVM.DraftAutosave {
        .init(userId: 7, storage: storage, debounce: .milliseconds(10))
    }
}

// MARK: - Восстановление

@MainActor
struct DraftRestoreTests {

    @Test func restoreLoadsEverything() throws {
        let clock = DraftTestClock()
        let vm = ActiveTrainingVM(
            trainingDate: clock.now,
            service: DraftStubTrainingService(),
            feedback: .silent,
            now: { clock.now }
        )

        vm.restore(from: .sample)

        #expect(vm.trainingDate == TrainingDraft.sample.trainingDate)
        #expect(vm.startTime == TrainingDraft.sample.startTime)
        #expect(vm.draftComment == "Тяжёлый день")
        #expect(vm.draftSRPE == 8)
        #expect(vm.mode == .create)
        #expect(vm.usesRestTimer)
        let exercise = try #require(vm.exercises.first)
        #expect(exercise.id == 10)
        #expect(exercise.name == "Жим лёжа")
        #expect(exercise.sets.map(\.weight) == [62.5, 70, 0])
        #expect(exercise.sets.map(\.reps) == [8, 6, 0])
        #expect(exercise.sets.map(\.rest) == [95, 0, 0])
        #expect(exercise.sets.map(\.isCompleted) == [true, true, false])
        // Ни один таймер не бежит: замеренный отдых — остановленный, прерванный — idle.
        #expect(exercise.sets.map(\.restTimerState) == [.stopped(seconds: 95), .idle, .idle])
        #expect(vm.setsCount == 2)
        #expect(vm.totalWeight == 62.5 * 8 + 70 * 6)
    }

    @Test func interruptedRestCanBeMeasuredAgain() throws {
        let clock = DraftTestClock()
        let vm = ActiveTrainingVM(
            trainingDate: clock.now,
            service: DraftStubTrainingService(),
            feedback: .silent,
            now: { clock.now }
        )
        vm.restore(from: .sample)
        let setId = try #require(vm.exercises.first?.sets[1].id)

        vm.startRestTimer(exerciseId: 10, setId: setId)

        #expect(vm.exercises.first?.sets[1].restTimerState == .running(startedAt: clock.now))
    }

    @Test func restoredSessionKeepsSavingDraft() async {
        let storage = SpyDraftStorage()
        let home = TrainingHomeVM(userId: 7, draftStorage: storage, draftDebounce: .milliseconds(10))

        home.restore(from: .sample, service: DraftStubTrainingService())
        home.activeSession?.draftComment = "Дописал"
        await home.activeSession?.pendingDraftWrite?.value

        let saved = await storage.saved.last
        #expect(saved?.comment == "Дописал")
        #expect(saved?.startTime == TrainingDraft.sample.startTime)
        #expect(saved?.trainingDate == TrainingDraft.sample.trainingDate)
        // Пустые вес/повторения в сессии — 0; прерванный отдых так и остаётся незамеренным.
        #expect(saved?.exercises.first?.sets == [
            DraftSet(weight: 62.5, repetitions: 8, rest: 95, isCompleted: true),
            DraftSet(weight: 70, repetitions: 6, rest: nil, isCompleted: true),
            DraftSet(weight: 0, repetitions: 0, rest: nil, isCompleted: false)
        ])
    }

    @Test func homeRestoreOpensSession() {
        let home = TrainingHomeVM(userId: 7, draftStorage: SpyDraftStorage())

        home.restore(from: .sample, service: DraftStubTrainingService())

        #expect(home.screen == .activeSession)
        #expect(home.isSessionPresented)
        #expect(home.activeSession?.exercises.count == 1)
        #expect(home.activeSession?.startTime == TrainingDraft.sample.startTime)
    }

    @Test func homeRestoreDoesNotReplaceLiveSession() {
        let home = TrainingHomeVM(userId: 7, draftStorage: SpyDraftStorage())
        home.startFreeTraining(service: DraftStubTrainingService())
        let live = home.activeSession
        home.isSessionPresented = false

        home.restore(from: .sample, service: DraftStubTrainingService())

        #expect(home.activeSession === live)
        #expect(home.isSessionPresented)
    }
}

// MARK: - Выход из аккаунта

@MainActor
struct DraftSignOutTests {

    @Test func signOutDeletesDraft() async {
        let storage = SpyDraftStorage(stored: .sample)
        let session = AuthSession(
            service: DraftStubAuthService(),
            tokenStorage: DraftEmptyTokenStorage(),
            draftStorage: storage
        )
        await session.restoration?.value

        await session.signOut()

        #expect(await storage.stored == nil)
        #expect(session.state == .unauthenticated)
    }
}

// MARK: - Helpers

@MainActor
private func makeLiveSession(
    storage: SpyDraftStorage,
    service: DraftStubTrainingService = DraftStubTrainingService(),
    clock: DraftTestClock = DraftTestClock(),
    debounce: Duration = .milliseconds(100)
) -> ActiveTrainingVM {
    ActiveTrainingVM(
        trainingDate: clock.now,
        service: service,
        feedback: .silent,
        now: { clock.now },
        draftAutosave: .init(userId: 7, storage: storage, debounce: debounce)
    )
}

private actor SpyDraftStorage: DraftStoring {
    private(set) var stored: TrainingDraft?
    private(set) var saved: [TrainingDraft] = []
    private(set) var deleteCount = 0

    init(stored: TrainingDraft? = nil) {
        self.stored = stored
    }

    func save(_ draft: TrainingDraft) async throws {
        saved.append(draft)
        stored = draft
    }

    func load() async throws -> TrainingDraft? {
        stored
    }

    func delete() async throws {
        deleteCount += 1
        stored = nil
    }
}

private final class DraftTestClock: @unchecked Sendable {
    private(set) var now: Date

    init() {
        now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    func advance(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }
}

private struct DraftStubTrainingService: TrainingService {
    private let result: Result<Training, AppError>

    init(result: Result<Training, AppError> = .failure(.unknown)) {
        self.result = result
    }

    func create(_ input: TrainingInput, date: Date) async throws -> Training {
        try result.get()
    }

    func update(_ training: Training) async throws -> Training {
        try result.get()
    }
}

private struct DraftEmptyTokenStorage: TokenStoring {
    func accessToken() async -> String? { nil }
    func refreshToken() async -> String? { nil }
    func save(_ tokens: AuthTokens) async throws {}
    func login() async -> String? { nil }
    func saveLogin(_ login: String?) async throws {}
    func clear() async throws {}
}

private struct DraftStubAuthService: AuthService {
    func login(credentials: UserCredentialsInput) async throws -> Token { throw AppError.unknown }
    func signUpCredentials(login: String, password: String) async throws -> Token { throw AppError.unknown }
    func refresh(refreshToken: String) async throws -> Token { throw AppError.unknown }
    func loadProfile() async throws -> UserProfile { throw AppError.unknown }
    func createProfile(_ profile: UserProfileInput) async throws -> UserProfile { throw AppError.unknown }
}

private extension TrainingFeedback {
    static var silent: TrainingFeedback {
        TrainingFeedback(setCompleted: {}, saveSucceeded: {}, saveFailed: {})
    }
}

private extension TrainingDraft {
    /// Выполненный подход с замеренным отдыхом, выполненный с прерванным отдыхом и пустой.
    static let sample = TrainingDraft(
        userId: 7,
        trainingDate: Date(timeIntervalSince1970: 1_799_990_000),
        startTime: Date(timeIntervalSince1970: 1_799_996_400),
        exercises: [
            DraftExercise(id: 10, name: "Жим лёжа", sets: [
                DraftSet(weight: 62.5, repetitions: 8, rest: 95, isCompleted: true),
                DraftSet(weight: 70, repetitions: 6, rest: nil, isCompleted: true),
                DraftSet(weight: nil, repetitions: nil, rest: nil, isCompleted: false)
            ])
        ],
        comment: "Тяжёлый день",
        sRPE: 8
    )
}

private extension TrainingTemplate {
    static let draftTemplate = TrainingTemplate(
        id: 3,
        name: "Грудь",
        userId: 7,
        details: [
            TemplateExercise(exerciseId: 10, sets: [
                ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90),
                ExerciseSet(approachNumber: 2, weight: 70, repetitions: 8, rest: 90)
            ])
        ]
    )
}

private extension Exercise {
    static let draftBench = Exercise(
        id: 10, name: "Жим лёжа", createdBy: 1, typeOfExerciseId: 1, muscleGroupInExercise: [], isGlobal: true
    )
}

private extension Training {
    static let draftSaved = Training(
        id: 501,
        userId: 7,
        date: Date(timeIntervalSince1970: 1_800_000_000),
        sRPE: 7,
        time: 1200,
        totalWeight: 600,
        maxWeight: 60,
        totalReps: 10,
        setsCount: 1,
        sessionLoad: 140,
        trainingDetails: [],
        comment: ""
    )
}
