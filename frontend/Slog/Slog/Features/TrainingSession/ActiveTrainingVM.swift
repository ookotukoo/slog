import Foundation
import Observation

@Observable
@MainActor
final class ActiveTrainingVM {
    static let weightStep = 1.0
    static let repsStep = 1

    let trainingDate: Date
    /// `nil` — тренировка за прошлую дату (Task 10): длительность вводится только пикером.
    let startTime: Date?

    private(set) var exercises: [SessionExercise] = []
    /// Состояние сохранения; в `.loaded` — тренировка из ответа сервера.
    private(set) var state: ViewState<Training> = .idle

    // MARK: Шит сохранения

    /// `nil` — не выбран; без него бэкенд отвечает 500, поэтому «Сохранить» заблокирована.
    var draftSRPE: Int?
    var draftComment = ""
    private(set) var durationParts = DurationParts(totalSeconds: 0)
    private(set) var isDurationEdited = false
    /// Фактическая длительность на момент «Завершить»; решает, показывать ли пикер.
    private(set) var actualTimeAtFinish: Int?

    @ObservationIgnored private let service: any TrainingService
    @ObservationIgnored private let feedback: TrainingFeedback
    @ObservationIgnored private let now: () -> Date

    init(
        trainingDate: Date,
        service: any TrainingService,
        feedback: TrainingFeedback = .live,
        now: @escaping () -> Date = Date.init
    ) {
        self.trainingDate = trainingDate
        self.service = service
        self.feedback = feedback
        self.now = now
        let current = now()
        self.startTime = AppCalendar.current.isDate(trainingDate, inSameDayAs: current) ? current : nil
    }

    // MARK: - Локальный расчёт (§5.6)

    // Подход с reps = 0 не считается нигде: бэкенд не принимает repetitions = 0.
    private var countedSets: [SessionSet] { exercises.flatMap(\.countedSets) }

    var totalWeight: Double {
        TrainingSessionFormat.roundedWeight(countedSets.reduce(0) { $0 + $1.weight * Double($1.reps) })
    }

    var totalReps: Int { countedSets.reduce(0) { $0 + $1.reps } }

    var setsCount: Int { countedSets.count }

    var maxWeight: Double { countedSets.map(\.weight).max() ?? 0 }

    var hasCountedSets: Bool { setsCount > 0 }

    var hasSession: Bool { !exercises.isEmpty }

    var isSaving: Bool {
        if case .loading = state { return true }
        return false
    }

    var savedTraining: Training? {
        if case .loaded(let training) = state { return training }
        return nil
    }

    /// Для `.errorAlert`: закрытие алерта сбрасывает ошибку, данные сессии остаются.
    var saveError: AppError? {
        get {
            if case .error(let error) = state { return error }
            return nil
        }
        set {
            if newValue == nil, case .error = state { state = .idle }
        }
    }

    func elapsedSeconds(at date: Date) -> Int? {
        startTime.map { max(0, Int(date.timeIntervalSince($0))) }
    }

    func restElapsedSeconds(_ set: SessionSet, at date: Date) -> Int {
        switch set.restTimerState {
        case .idle: return 0
        case .running(let startedAt): return max(0, Int(date.timeIntervalSince(startedAt)))
        case .stopped(let seconds): return seconds
        }
    }

    // MARK: - Упражнения и подходы

    /// Подходов нет: пользователь сам жмёт «+ подход». Повторное добавление того же упражнения игнорируется.
    func addExercise(_ exercise: Exercise) {
        guard !exercises.contains(where: { $0.id == exercise.id }) else { return }
        exercises.append(SessionExercise(id: exercise.id, name: exercise.name, sets: []))
    }

    func containsExercise(id: Int) -> Bool {
        exercises.contains { $0.id == id }
    }

    func removeExercise(id: Int) {
        exercises.removeAll { $0.id == id }
    }

    /// Новый подход повторяет вес и повторения предыдущего — обычно их не меняют, это экономит тапы.
    func addSet(exerciseId: Int) {
        guard let index = exerciseIndex(exerciseId) else { return }
        let previous = exercises[index].sets.last
        exercises[index].sets.append(SessionSet(weight: previous?.weight ?? 0, reps: previous?.reps ?? 0))
    }

    func updateSet(exerciseId: Int, setId: UUID, weight: Double? = nil, reps: Int? = nil) {
        guard let (exerciseIndex, setIndex) = indices(exerciseId, setId) else { return }
        if let weight {
            exercises[exerciseIndex].sets[setIndex].weight = TrainingSessionFormat.roundedWeight(max(0, weight))
        }
        if let reps {
            exercises[exerciseIndex].sets[setIndex].reps = max(0, reps)
        }
    }

    func stepWeight(exerciseId: Int, setId: UUID, by delta: Double) {
        guard let set = set(exerciseId, setId) else { return }
        updateSet(exerciseId: exerciseId, setId: setId, weight: set.weight + delta)
    }

    func stepReps(exerciseId: Int, setId: UUID, by delta: Int) {
        guard let set = set(exerciseId, setId) else { return }
        updateSet(exerciseId: exerciseId, setId: setId, reps: set.reps + delta)
    }

    func removeSet(exerciseId: Int, setId: UUID) {
        guard let (exerciseIndex, setIndex) = indices(exerciseId, setId) else { return }
        exercises[exerciseIndex].sets.remove(at: setIndex)
    }

    // MARK: - Таймер отдыха

    /// Тап по галочке: подход зафиксирован, сразу пошёл отдых.
    func startRestTimer(exerciseId: Int, setId: UUID) {
        guard let (exerciseIndex, setIndex) = indices(exerciseId, setId) else { return }
        let set = exercises[exerciseIndex].sets[setIndex]
        guard !set.isCompleted, set.isCounted else { return }
        exercises[exerciseIndex].sets[setIndex].isCompleted = true
        exercises[exerciseIndex].sets[setIndex].restTimerState = .running(startedAt: now())
        feedback.setCompleted()
    }

    /// Тап по бегущему таймеру: значение становится `rest` этого подхода.
    func stopRestTimer(exerciseId: Int, setId: UUID) {
        guard let (exerciseIndex, setIndex) = indices(exerciseId, setId),
              case .running(let startedAt) = exercises[exerciseIndex].sets[setIndex].restTimerState else { return }
        let seconds = Self.restSeconds(elapsed: now().timeIntervalSince(startedAt))
        exercises[exerciseIndex].sets[setIndex].rest = seconds
        exercises[exerciseIndex].sets[setIndex].restTimerState = .stopped(seconds: seconds)
    }

    /// Округление к ближайшему (0,5 → 1), но не меньше 1: `rest = 0` бэкенд не принимает.
    nonisolated static func restSeconds(elapsed: TimeInterval) -> Int {
        max(1, Int(max(0, elapsed).rounded()))
    }

    // MARK: - Завершение

    /// «Завершить»: останавливает бегущие таймеры и фиксирует фактическую длительность для шита.
    func prepareForFinish() {
        stopRunningTimers()
        actualTimeAtFinish = elapsedSeconds(at: now())
        if !showsDurationPicker {
            isDurationEdited = false
        }
        if !isDurationEdited {
            durationParts = DurationParts(totalSeconds: actualTimeAtFinish ?? 0)
        }
    }

    var showsDurationPicker: Bool {
        guard startTime != nil else { return true }
        guard let actual = actualTimeAtFinish else { return false }
        return actual < AppConfig.shortTrainingThresholdMinutes * 60
    }

    var showsShortTrainingWarning: Bool { startTime != nil && showsDurationPicker }

    func setDuration(_ parts: DurationParts) {
        durationParts = parts
        isDurationEdited = true
    }

    /// Секунды, которые уйдут в `time`; `nil` — длительность неизвестна.
    func resolvedTime(at date: Date) -> Int? {
        guard let startTime, !isDurationEdited else { return durationParts.totalSeconds }
        return max(AppConfig.minimumTrainingSeconds, Int(date.timeIntervalSince(startTime)))
    }

    var isDurationValid: Bool {
        (resolvedTime(at: now()) ?? 0) >= AppConfig.minimumTrainingSeconds
    }

    var canSave: Bool {
        draftSRPE != nil && isDurationValid && hasCountedSets && !isSaving
    }

    func saveDraft() async {
        guard let draftSRPE else { return }
        await save(sRPE: draftSRPE, comment: draftComment)
    }

    func save(sRPE: Int, comment: String?) async {
        guard !isSaving else { return }
        stopRunningTimers()
        guard let time = resolvedTime(at: now()), time >= AppConfig.minimumTrainingSeconds else {
            state = .error(.validation("Длительность тренировки — не меньше минуты"))
            feedback.saveFailed()
            return
        }
        let input = makeInput(sRPE: sRPE, comment: comment, time: time)
        state = .loading
        do {
            let training = try await service.create(input, date: trainingDate)
            state = .loaded(training)
            feedback.saveSucceeded()
        } catch {
            state = .error(error as? AppError ?? .unknown)
            feedback.saveFailed()
        }
    }

    func makeInput(sRPE: Int, comment: String?, time: Int) -> TrainingInput {
        let details = exercises.compactMap { exercise -> TrainingExercise? in
            let sets = exercise.countedSets.enumerated().map { offset, set in
                // Подход без остановленного таймера: длительность отдыха неизвестна, а 0 бэкенд не примет.
                ExerciseSet(approachNumber: offset + 1, weight: set.weight, repetitions: set.reps, rest: max(1, set.rest))
            }
            return sets.isEmpty ? nil : TrainingExercise(exerciseId: exercise.id, sets: sets)
        }
        return TrainingInput(
            sRPE: sRPE,
            time: time,
            totalWeight: totalWeight,
            maxWeight: maxWeight,
            totalReps: totalReps,
            setsCount: setsCount,
            trainingDetails: details,
            comment: comment?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        )
    }

    // MARK: - Private

    private func stopRunningTimers() {
        for exercise in exercises {
            for set in exercise.sets where isRunning(set) {
                stopRestTimer(exerciseId: exercise.id, setId: set.id)
            }
        }
    }

    private func isRunning(_ set: SessionSet) -> Bool {
        if case .running = set.restTimerState { return true }
        return false
    }

    private func exerciseIndex(_ id: Int) -> Int? {
        exercises.firstIndex { $0.id == id }
    }

    private func indices(_ exerciseId: Int, _ setId: UUID) -> (Int, Int)? {
        guard let exerciseIndex = exerciseIndex(exerciseId),
              let setIndex = exercises[exerciseIndex].sets.firstIndex(where: { $0.id == setId }) else { return nil }
        return (exerciseIndex, setIndex)
    }

    private func set(_ exerciseId: Int, _ setId: UUID) -> SessionSet? {
        indices(exerciseId, setId).map { exercises[$0.0].sets[$0.1] }
    }
}
