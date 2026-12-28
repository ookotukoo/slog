import Foundation
import Testing
@testable import Slog

// MARK: - Локальные расчёты

@MainActor
struct TrainingSessionCalculationTests {

    @Test func emptySessionHasZeroTotals() {
        let (vm, _, _) = makeSession()

        #expect(vm.totalWeight == 0)
        #expect(vm.totalReps == 0)
        #expect(vm.setsCount == 0)
        #expect(vm.maxWeight == 0)
        #expect(!vm.hasCountedSets)
    }

    @Test func addedExerciseStartsWithoutSets() {
        let (vm, _, _) = makeSession()

        vm.addExercise(.bench)

        #expect(vm.exercises.count == 1)
        #expect(vm.exercises[0].sets.isEmpty)
        #expect(vm.setsCount == 0)
    }

    @Test func sameExerciseIsNotAddedTwice() {
        let (vm, _, _) = makeSession()

        vm.addExercise(.bench)
        vm.addExercise(.bench)

        #expect(vm.exercises.count == 1)
    }

    @Test func singleSet() {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        #expect(vm.totalWeight == 600)
        #expect(vm.totalReps == 10)
        #expect(vm.setsCount == 1)
        #expect(vm.maxWeight == 60)
        #expect(vm.exercises[0].sets.first?.id == set)
    }

    @Test func severalExercisesAreSummed() {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        vm.addExercise(.squat)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        vm.addFilledSet(exercise: .bench, weight: 62.5, reps: 8)
        vm.addFilledSet(exercise: .squat, weight: 100, reps: 5)

        #expect(vm.totalWeight == 600 + 500 + 500)
        #expect(vm.totalReps == 23)
        #expect(vm.setsCount == 3)
        #expect(vm.maxWeight == 100)
    }

    /// Правило: подход с reps = 0 не идёт ни в тоннаж, ни в повторения, ни в подходы, ни в max.
    @Test func setWithZeroRepsIsIgnored() {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        vm.addFilledSet(exercise: .bench, weight: 200, reps: 0)

        #expect(vm.totalWeight == 600)
        #expect(vm.totalReps == 10)
        #expect(vm.setsCount == 1)
        #expect(vm.maxWeight == 60)
    }

    @Test func updateAndRemoveRecalculate() throws {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        let first = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        let second = vm.addFilledSet(exercise: .bench, weight: 70, reps: 5)
        #expect(vm.totalWeight == 950)

        vm.updateSet(exerciseId: Exercise.bench.id, setId: first, weight: 80, reps: 6)
        #expect(vm.totalWeight == 480 + 350)
        #expect(vm.maxWeight == 80)
        #expect(vm.totalReps == 11)

        vm.removeSet(exerciseId: Exercise.bench.id, setId: first)
        #expect(vm.totalWeight == 350)
        #expect(vm.setsCount == 1)
        #expect(vm.exercises[0].sets.map(\.id) == [second])

        vm.removeExercise(id: Exercise.bench.id)
        #expect(vm.totalWeight == 0)
        #expect(vm.setsCount == 0)
    }

    @Test func stepSizes() {
        #expect(ActiveTrainingVM.weightStep == 1.0)
        #expect(ActiveTrainingVM.repsStep == 1)
    }

    @Test func weightStepKeepsFraction() throws {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 62.5, reps: 8)

        vm.stepWeight(exerciseId: Exercise.bench.id, setId: set, by: ActiveTrainingVM.weightStep)
        #expect(vm.exercises[0].sets[0].weight == 63.5)
        vm.stepWeight(exerciseId: Exercise.bench.id, setId: set, by: -ActiveTrainingVM.weightStep)
        vm.stepWeight(exerciseId: Exercise.bench.id, setId: set, by: -ActiveTrainingVM.weightStep)
        #expect(vm.exercises[0].sets[0].weight == 61.5)
    }

    @Test func stepperStepsAndClampsAtZero() throws {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        vm.addSet(exerciseId: Exercise.bench.id)
        let set = try #require(vm.exercises[0].sets.first?.id)

        vm.stepWeight(exerciseId: Exercise.bench.id, setId: set, by: ActiveTrainingVM.weightStep)
        vm.stepWeight(exerciseId: Exercise.bench.id, setId: set, by: ActiveTrainingVM.weightStep)
        vm.stepReps(exerciseId: Exercise.bench.id, setId: set, by: ActiveTrainingVM.repsStep)
        #expect(vm.exercises[0].sets[0].weight == 2)
        #expect(vm.exercises[0].sets[0].reps == 1)

        vm.stepWeight(exerciseId: Exercise.bench.id, setId: set, by: -10)
        vm.stepReps(exerciseId: Exercise.bench.id, setId: set, by: -5)
        #expect(vm.exercises[0].sets[0].weight == 0)
        #expect(vm.exercises[0].sets[0].reps == 0)
    }

    @Test func newSetCopiesPreviousValues() {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 62.5, reps: 8)

        vm.addSet(exerciseId: Exercise.bench.id)

        #expect(vm.exercises[0].sets[1].weight == 62.5)
        #expect(vm.exercises[0].sets[1].reps == 8)
        #expect(!vm.exercises[0].sets[1].isCompleted)
    }
}

// MARK: - Парсинг и формат чисел

struct TrainingSessionFormatTests {

    @Test(arguments: [("2,5", 2.5), ("2.5", 2.5), ("0,5", 0.5), ("0.5", 0.5), (" 60 ", 60.0), ("62,25", 62.25)])
    func parsesDecimalWithAnySeparator(text: String, expected: Double) {
        #expect(TrainingSessionFormat.parseWeight(text, locale: Locale(identifier: "ru_RU")) == expected)
        #expect(TrainingSessionFormat.parseWeight(text, locale: Locale(identifier: "en_US")) == expected)
    }

    @Test(arguments: ["", "abc", "-5", "2,5,5"])
    func rejectsInvalidWeight(text: String) {
        #expect(TrainingSessionFormat.parseWeight(text, locale: Locale(identifier: "ru_RU")) == nil)
    }

    @Test func weightIsRoundedToHundredths() {
        #expect(TrainingSessionFormat.parseWeight("2,555", locale: Locale(identifier: "ru_RU")) == 2.56)
        #expect(TrainingSessionFormat.roundedWeight(0.1 + 0.2) == 0.3)
    }

    @Test func weightTextUsesComma() {
        #expect(TrainingSessionFormat.weightText(2.5, locale: Locale(identifier: "ru_RU")) == "2,5")
        #expect(TrainingSessionFormat.weightText(60, locale: Locale(identifier: "ru_RU")) == "60")
    }

    @Test func parsesReps() {
        #expect(TrainingSessionFormat.parseReps("12") == 12)
        #expect(TrainingSessionFormat.parseReps("0") == 0)
        #expect(TrainingSessionFormat.parseReps("") == nil)
        #expect(TrainingSessionFormat.parseReps("1,5") == nil)
        #expect(TrainingSessionFormat.parseReps("-1") == nil)
    }

    @Test func clockFormat() {
        #expect(TrainingSessionFormat.clock(seconds: 0) == "00:00")
        #expect(TrainingSessionFormat.clock(seconds: 83) == "01:23")
        #expect(TrainingSessionFormat.clock(seconds: 3723) == "1:02:03")
    }

    @Test func durationPartsRoundTrip() {
        let parts = DurationParts(totalSeconds: 3723)
        #expect(parts == DurationParts(hours: 1, minutes: 2, seconds: 3))
        #expect(parts.totalSeconds == 3723)
        #expect(DurationParts(totalSeconds: 100_000).totalSeconds == 23 * 3600 + 59 * 60 + 59)
    }
}

// MARK: - Таймер отдыха

@MainActor
struct RestTimerTests {

    @Test func checkmarkStartsTimerAndCompletesSet() {
        let (vm, clock, feedback) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)

        #expect(vm.exercises[0].sets[0].isCompleted)
        #expect(vm.exercises[0].sets[0].restTimerState == .running(startedAt: clock.now))
        #expect(feedback.setCompleted == 1)
    }

    @Test func checkmarkIgnoredForZeroReps() {
        let (vm, _, feedback) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 0)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)

        #expect(!vm.exercises[0].sets[0].isCompleted)
        #expect(vm.exercises[0].sets[0].restTimerState == .idle)
        #expect(feedback.setCompleted == 0)
    }

    @Test func tapOnRunningTimerStopsAndFixesRest() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)
        clock.advance(90.4)
        vm.stopRestTimer(exerciseId: Exercise.bench.id, setId: set)

        #expect(vm.exercises[0].sets[0].rest == 90)
        #expect(vm.exercises[0].sets[0].restTimerState == .stopped(seconds: 90))
    }

    @Test func restShorterThanSecondBecomesOne() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)
        clock.advance(0.2)
        vm.stopRestTimer(exerciseId: Exercise.bench.id, setId: set)

        #expect(vm.exercises[0].sets[0].rest == 1)
    }

    @Test(arguments: [(0.0, 1), (0.4, 1), (0.5, 1), (1.4, 1), (1.5, 2), (89.5, 90)])
    func restRounding(elapsed: Double, expected: Int) {
        #expect(ActiveTrainingVM.restSeconds(elapsed: elapsed) == expected)
    }

    @Test func eachSetHasOwnRest() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        let first = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        let second = vm.addFilledSet(exercise: .bench, weight: 60, reps: 8)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: first)
        clock.advance(60)
        vm.stopRestTimer(exerciseId: Exercise.bench.id, setId: first)
        clock.advance(30)
        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: second)
        clock.advance(120)
        vm.stopRestTimer(exerciseId: Exercise.bench.id, setId: second)

        #expect(vm.exercises[0].sets.map(\.rest) == [60, 120])
    }

    @Test func finishStopsRunningTimer() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)
        clock.advance(45)
        vm.prepareForFinish()

        #expect(vm.exercises[0].sets[0].rest == 45)
        #expect(vm.exercises[0].sets[0].restTimerState == .stopped(seconds: 45))
    }
}

// MARK: - Правка остановленного отдыха

@MainActor
struct StoppedRestEditingTests {

    private func stoppedSession(seconds: TimeInterval = 90) -> (ActiveTrainingVM, UUID) {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)
        clock.advance(seconds)
        vm.stopRestTimer(exerciseId: Exercise.bench.id, setId: set)
        return (vm, set)
    }

    @Test func controlGoesFromStartToRunningToField() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        #expect(vm.restControl(for: vm.exercises[0].sets[0]) == .start)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)
        #expect(vm.restControl(for: vm.exercises[0].sets[0]) == .running)

        clock.advance(30)
        vm.stopRestTimer(exerciseId: Exercise.bench.id, setId: set)
        #expect(vm.restControl(for: vm.exercises[0].sets[0]) == .field)
    }

    @Test func startIsNotAvailableAfterStopAndEdit() {
        let (vm, set) = stoppedSession()

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)
        #expect(vm.restControl(for: vm.exercises[0].sets[0]) == .field)

        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, seconds: 45)
        #expect(vm.restControl(for: vm.exercises[0].sets[0]) == .field)
    }

    @Test func doneUpdatesRestAndRequestBody() {
        let (vm, set) = stoppedSession()
        var input = RestInput(totalSeconds: vm.exercises[0].sets[0].rest)
        #expect(input == RestInput(minutes: 1, seconds: 30))

        input.minutes = 2
        input.seconds = 5
        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, seconds: input.totalSeconds)

        #expect(vm.exercises[0].sets[0].rest == 125)
        #expect(vm.exercises[0].sets[0].restTimerState == .stopped(seconds: 125))
        #expect(vm.makeInput(sRPE: 7, comment: nil, time: 600).trainingDetails[0].sets[0].rest == 125)
    }

    @Test func cancelKeepsRest() {
        let (vm, _) = stoppedSession()
        // «Отмена» выбрасывает черновик ввода: до «Готово» подход не меняется.
        var input = RestInput(totalSeconds: vm.exercises[0].sets[0].rest)
        input.minutes = 10

        #expect(input.totalSeconds == 630)
        #expect(vm.exercises[0].sets[0].rest == 90)
        #expect(vm.exercises[0].sets[0].restTimerState == .stopped(seconds: 90))
    }

    @Test(arguments: [(0, 1, true), (59, 59, true), (1, 0, true), (0, 0, false), (60, 0, false), (0, 60, false), (-1, 30, false)])
    func inputValidation(minutes: Int, seconds: Int, isValid: Bool) {
        #expect(RestInput(minutes: minutes, seconds: seconds).isValid == isValid)
    }

    @Test func zeroIsRejectedAndRunningTimerIsNotEditable() {
        let (vm, set) = stoppedSession()
        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, seconds: 0)
        #expect(vm.exercises[0].sets[0].rest == 90)

        let second = vm.addFilledSet(exercise: .bench, weight: 60, reps: 8)
        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: second)
        vm.updateRest(exerciseId: Exercise.bench.id, setId: second, seconds: 40)
        #expect(vm.exercises[0].sets[1].rest == 0)
        #expect(vm.restControl(for: vm.exercises[0].sets[1]) == .running)
    }

    @Test func pastDateAlwaysShowsField() {
        let vm = makePastSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        #expect(vm.restControl(for: vm.exercises[0].sets[0]) == .field)
    }
}

// MARK: - time

@MainActor
struct TrainingTimeTests {

    @Test func todayHasStartTimeOtherDayDoesNot() {
        let clock = TestClock()
        let today = ActiveTrainingVM(trainingDate: clock.now, service: StubTrainingService(), now: { clock.now })
        let past = ActiveTrainingVM(
            trainingDate: clock.now.addingTimeInterval(-3 * 86_400),
            service: StubTrainingService(),
            now: { clock.now }
        )

        #expect(today.startTime == clock.now)
        #expect(past.startTime == nil)
        #expect(past.showsDurationPicker)
        #expect(!past.showsShortTrainingWarning)
    }

    @Test func longTrainingSendsElapsedSeconds() async throws {
        let (vm, clock, spy) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(25 * 60 + 7.6)
        vm.prepareForFinish()
        #expect(!vm.showsDurationPicker)

        await vm.save(sRPE: 7, comment: nil)

        let sent = try #require(await spy.service.sent.first)
        #expect(sent.input.time == 25 * 60 + 7)
    }

    @Test func shortTrainingWithoutEditingSendsAtLeastMinimum() async throws {
        let (vm, clock, spy) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(40)
        vm.prepareForFinish()
        #expect(vm.showsDurationPicker)
        #expect(vm.showsShortTrainingWarning)
        #expect(vm.durationParts == DurationParts(hours: 0, minutes: 0, seconds: 40))

        await vm.save(sRPE: 5, comment: nil)

        let sent = try #require(await spy.service.sent.first)
        #expect(sent.input.time == AppConfig.minimumTrainingSeconds)
    }

    @Test func shortTrainingKeepsActualWhenAboveMinimum() async throws {
        let (vm, clock, spy) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(5 * 60)
        vm.prepareForFinish()

        await vm.save(sRPE: 5, comment: nil)

        #expect(await spy.service.sent.first?.input.time == 300)
    }

    @Test func editedPickerValueIsSent() async throws {
        let (vm, clock, spy) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(120)
        vm.prepareForFinish()

        vm.setDuration(DurationParts(hours: 1, minutes: 5, seconds: 30))
        await vm.save(sRPE: 8, comment: nil)

        #expect(await spy.service.sent.first?.input.time == 3600 + 5 * 60 + 30)
    }

    @Test func saveDisabledWhenPickerBelowMinimum() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(120)
        vm.prepareForFinish()
        vm.draftSRPE = 6
        #expect(vm.canSave)

        vm.setDuration(DurationParts(hours: 0, minutes: 0, seconds: 59))
        #expect(!vm.isDurationValid)
        #expect(!vm.canSave)

        vm.setDuration(DurationParts(hours: 0, minutes: 1, seconds: 0))
        #expect(vm.canSave)
    }

    @Test func saveDisabledUntilSRPESelected() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(15 * 60)
        vm.prepareForFinish()

        #expect(vm.draftSRPE == nil)
        #expect(!vm.canSave)

        vm.draftSRPE = 1
        #expect(vm.canSave)
    }

    @Test func saveDisabledWithoutCountedSets() {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 0)
        clock.advance(15 * 60)
        vm.draftSRPE = 5

        #expect(!vm.hasCountedSets)
        #expect(!vm.canSave)
    }
}

// MARK: - Сериализация TrainingInput

@MainActor
struct TrainingInputSerializationTests {

    @Test func bodyHasComputedFieldsAndNoDate() throws {
        let (vm, clock, _) = makeSession()
        vm.addExercise(.bench)
        vm.addExercise(.squat)
        let set = vm.addFilledSet(exercise: .bench, weight: 62.5, reps: 8)
        vm.addFilledSet(exercise: .bench, weight: 70, reps: 0)
        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)
        clock.advance(90)
        vm.stopRestTimer(exerciseId: Exercise.bench.id, setId: set)

        let input = vm.makeInput(sRPE: 7, comment: "  Хорошо  ", time: 1800)
        let data = try JSONCoding.makeEncoder().encode(input)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(json["date"] == nil)
        #expect(json["sRPE"] as? Int == 7)
        #expect(json["time"] as? Int == 1800)
        #expect(json["total_weight"] as? Double == 500)
        #expect(json["max_weight"] as? Double == 62.5)
        #expect(json["total_reps"] as? Int == 8)
        #expect(json["sets_count"] as? Int == 1)
        #expect(json["comment"] as? String == "Хорошо")

        // Упражнение без засчитанных подходов и подход с reps = 0 не отправляются.
        let details = try #require(json["training_details"] as? [[String: Any]])
        #expect(details.count == 1)
        #expect(details[0]["exercise_id"] as? Int == Exercise.bench.id)
        let sets = try #require(details[0]["sets"] as? [[String: Any]])
        #expect(sets.count == 1)
        #expect(sets[0]["approach_number"] as? Int == 1)
        #expect(sets[0]["weight"] as? Double == 62.5)
        #expect(sets[0]["repetitions"] as? Int == 8)
        #expect(sets[0]["rest"] as? Int == 90)
    }

    @Test func setWithoutStoppedTimerSendsMinimalRest() throws {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        let input = vm.makeInput(sRPE: 5, comment: nil, time: 600)

        #expect(input.trainingDetails[0].sets[0].rest == 1)
        #expect(input.comment == "")
    }

    @Test func createRequestPutsDateInPath() throws {
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 9
        let date = try #require(AppCalendar.current.date(from: components))
        let input = TrainingInput(sRPE: 5, time: 600, trainingDetails: [], comment: "")

        let request = LiveTrainingService.createRequest(input, date: date)

        #expect(request.method == .post)
        #expect(request.path == "/calendar/2026-12-09/")
    }
}

// MARK: - save()

@MainActor
struct TrainingSaveTests {

    @Test func successStoresServerTrainingAndPlaysSuccess() async throws {
        let (vm, clock, spy) = makeSession(results: [.success(.serverResponse)])
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(20 * 60)

        await vm.save(sRPE: 7, comment: "ok")

        // Значения — из ответа сервера, даже если локально получилось иначе.
        #expect(vm.state == .loaded(.serverResponse))
        #expect(vm.savedTraining?.totalWeight == Training.serverResponse.totalWeight)
        #expect(spy.succeeded == 1)
        #expect(spy.failed == 0)
        let sent = try #require(await spy.service.sent.first)
        #expect(sent.date == clock.start)
        #expect(sent.input.sRPE == 7)
    }

    @Test func failureKeepsSessionAndPlaysError() async {
        let (vm, clock, feedback) = makeSession(results: [.failure(.server("У Вас недостаточно прав"))])
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(20 * 60)
        vm.draftSRPE = 7
        vm.draftComment = "Комментарий"
        let before = vm.exercises

        await vm.saveDraft()

        #expect(vm.state == .error(.server("У Вас недостаточно прав")))
        #expect(vm.exercises == before)
        #expect(vm.draftSRPE == 7)
        #expect(vm.draftComment == "Комментарий")
        #expect(feedback.failed == 1)
        #expect(feedback.succeeded == 0)

        vm.saveError = nil
        #expect(vm.state == .idle)
        #expect(vm.exercises == before)
    }

    @Test func retryAfterFailureSucceeds() async {
        let (vm, clock, spy) = makeSession(results: [.failure(.network), .success(.serverResponse)])
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        clock.advance(20 * 60)

        await vm.save(sRPE: 7, comment: nil)
        await vm.save(sRPE: 7, comment: nil)

        #expect(vm.state == .loaded(.serverResponse))
        #expect(await spy.service.sent.count == 2)
    }
}

// MARK: - TrainingHomeVM

@MainActor
struct TrainingHomeVMTests {

    @Test func sessionSurvivesCollapseAndIsNotRecreated() {
        let home = TrainingHomeVM()

        home.startFreeTraining(service: StubTrainingService())
        let session = home.activeSession
        session?.addExercise(.bench)
        home.isSessionPresented = false

        home.startFreeTraining(service: StubTrainingService())
        #expect(home.activeSession === session)
        #expect(home.activeSession?.exercises.count == 1)
        #expect(home.isSessionPresented)
    }

    @Test func finishClearsSession() {
        let home = TrainingHomeVM()
        home.startFreeTraining(service: StubTrainingService())

        home.finishSession(saved: .serverResponse)

        #expect(home.activeSession == nil)
        #expect(!home.isSessionPresented)
        #expect(home.lastSavedTraining == .serverResponse)
    }

    @Test func discardClearsSessionAndReturnsToStart() {
        let home = TrainingHomeVM()
        home.startFreeTraining(service: StubTrainingService())
        home.activeSession?.addExercise(.bench)
        #expect(home.screen == .activeSession)

        home.discardSession()

        #expect(home.activeSession == nil)
        #expect(!home.isSessionPresented)
        #expect(home.screen == .start)

        // Новая сессия после удаления — чистая.
        home.startFreeTraining(service: StubTrainingService())
        #expect(home.activeSession?.exercises.isEmpty == true)
    }

    @Test func screenStates() {
        let home = TrainingHomeVM()
        #expect(home.screen == .start)

        home.startFreeTraining(service: StubTrainingService())
        #expect(home.screen == .activeSession)

        home.finishSession(saved: .serverResponse)
        #expect(home.screen == .saved(.serverResponse))
    }

    @Test func newSessionHidesSavedCardButKeepsIt() {
        let home = TrainingHomeVM()
        home.startFreeTraining(service: StubTrainingService())
        home.finishSession(saved: .serverResponse)

        home.startFreeTraining(service: StubTrainingService())
        #expect(home.screen == .activeSession)
        #expect(home.lastSavedTraining == .serverResponse)

        // Вернулись из пустой сессии без ухода с таба — карточка снова видна.
        home.discardSession()
        #expect(home.screen == .saved(.serverResponse))
    }

    @Test func leavingTrainingTabResetsSavedCard() {
        let home = TrainingHomeVM()
        home.becomeCurrent()
        home.startFreeTraining(service: StubTrainingService())
        home.finishSession(saved: .serverResponse)

        TrainingHomeVM.trainingTabDidResign()

        #expect(home.lastSavedTraining == nil)
        #expect(home.screen == .start)
    }

    @Test func leavingTrainingTabKeepsActiveSession() {
        let home = TrainingHomeVM()
        home.becomeCurrent()
        home.startFreeTraining(service: StubTrainingService())
        home.activeSession?.addExercise(.bench)

        TrainingHomeVM.trainingTabDidResign()

        #expect(home.screen == .activeSession)
        #expect(home.activeSession?.exercises.count == 1)
    }
}

// MARK: - Обнуление числового поля

struct NumericFieldEditingTests {

    @Test func focusOnZeroClearsText() {
        #expect(NumericFieldEditing.text(onFocus: 0.0, currentText: "0") == "")
        #expect(NumericFieldEditing.text(onFocus: 0, currentText: "0") == "")
    }

    @Test func focusOnNonZeroKeepsText() {
        #expect(NumericFieldEditing.text(onFocus: 5, currentText: "5") == "5")
        #expect(NumericFieldEditing.text(onFocus: 2.5, currentText: "2,5") == "2,5")
    }

    @Test func blurWithEmptyTextGivesZero() {
        let parse = { TrainingSessionFormat.parseWeight($0, locale: Locale(identifier: "ru_RU")) }
        #expect(NumericFieldEditing.value(onBlur: "", current: 0.0, parse: parse) == 0)
        #expect(NumericFieldEditing.value(onBlur: "  ", current: 60.0, parse: parse) == 0)
        #expect(NumericFieldEditing.value(onBlur: "", current: 8, parse: TrainingSessionFormat.parseReps) == 0)
    }

    @Test func blurKeepsTypedOrCurrentValue() {
        let parse = { TrainingSessionFormat.parseWeight($0, locale: Locale(identifier: "ru_RU")) }
        #expect(NumericFieldEditing.value(onBlur: "2,5", current: 0.0, parse: parse) == 2.5)
        #expect(NumericFieldEditing.value(onBlur: "abc", current: 60.0, parse: parse) == 60)
    }
}

// MARK: - Task 10: шаблоны

@Suite(.serialized)
struct TemplatesServiceTests {

    @Test func listDecodesSummaries() async throws {
        TemplatesStubURLProtocol.setHandler { request in
            #expect(request.url?.path(percentEncoded: false) == "/user/trainingtemplates/")
            #expect(request.httpMethod == "GET")
            return (200, #"[{"id": 1, "name": "Ноги"}, {"id": 2, "name": "Спина"}]"#)
        }

        let list = try await LiveTemplatesService(client: TemplatesStubURLProtocol.makeClient()).list()

        #expect(list == [TrainingTemplateSummary(id: 1, name: "Ноги"), TrainingTemplateSummary(id: 2, name: "Спина")])
    }

    @Test func listNotFoundIsEmpty() async throws {
        TemplatesStubURLProtocol.setHandler { _ in (404, #"{"detail": "Нет шаблонов"}"#) }

        let list = try await LiveTemplatesService(client: TemplatesStubURLProtocol.makeClient()).list()

        #expect(list.isEmpty)
    }

    @Test func listServerErrorIsAppError() async {
        TemplatesStubURLProtocol.setHandler { _ in (500, "Internal Server Error") }

        await #expect(throws: AppError.self) {
            try await LiveTemplatesService(client: TemplatesStubURLProtocol.makeClient()).list()
        }
    }

    @Test func allDecodesDetails() async throws {
        TemplatesStubURLProtocol.setHandler { request in
            #expect(request.url?.path(percentEncoded: false) == "/trainingtemplate/all/")
            return (200, #"""
            [{"id": 3, "name": "Жим", "user_id": 7, "details": [
              {"exercise_id": 10, "sets": [{"approach_number": 1, "weight": 60, "repetitions": 10, "rest": 90}]}
            ]}]
            """#)
        }

        let templates = try await LiveTemplatesService(client: TemplatesStubURLProtocol.makeClient()).all()

        #expect(templates.count == 1)
        #expect(templates[0].details[0].sets[0] == ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90))
    }

    @Test func requestsMatchContract() {
        #expect(LiveTemplatesService.listRequest.method == .get)
        #expect(LiveTemplatesService.listRequest.path == "/user/trainingtemplates/")
        #expect(LiveTemplatesService.allRequest.method == .get)
        #expect(LiveTemplatesService.allRequest.path == "/trainingtemplate/all/")
    }
}

@MainActor
struct TemplatePickerVMTests {

    @Test func emptyList() async {
        let vm = TemplatePickerVM(service: StubTemplatesService(.success([])), exercisesService: StubExercisesService(exercises: []))

        await vm.load()

        #expect(vm.state == .empty)
    }

    @Test func errorState() async {
        let vm = TemplatePickerVM(service: StubTemplatesService(.failure(.network)), exercisesService: StubExercisesService(exercises: []))

        await vm.load()

        #expect(vm.state == .error(.network))
    }

    @Test func loadedSortedByNameWithExerciseNames() async {
        let second = TrainingTemplate(id: 9, name: "абв", userId: 7, details: [])
        let vm = TemplatePickerVM(
            service: StubTemplatesService(.success([.push, second])),
            exercisesService: StubExercisesService(exercises: [.bench])
        )

        await vm.load()

        #expect(vm.state == .loaded([second, .push]))
        #expect(vm.exerciseName(for: Exercise.bench.id) == "Жим лёжа")
        #expect(vm.exerciseName(for: 99) == String(localized: "training.exercise.default_name", defaultValue: "\(99)"))
    }

    @Test func pickingTemplateStartsCreateSessionWithTemplateExercises() throws {
        let clock = TestClock()
        let home = TrainingHomeVM(now: { clock.now })
        home.showTemplatePicker()
        #expect(home.isTemplatePickerPresented)

        home.startTemplateTraining(.push, exerciseName: { $0 == Exercise.bench.id ? "Жим лёжа" : "Присед" }, service: StubTrainingService())
        #expect(!home.isTemplatePickerPresented)
        #expect(!home.isSessionPresented)
        home.templatePickerDidDismiss()

        #expect(home.isSessionPresented)
        let session = try #require(home.activeSession)
        #expect(session.mode == .create)
        #expect(session.title == "Жим")
        #expect(session.usesRestTimer)
        #expect(session.exercises.map(\.id) == [Exercise.bench.id, Exercise.squat.id])
        #expect(session.exercises.map(\.name) == ["Жим лёжа", "Присед"])
    }

    @Test func dismissingPickerWithoutChoiceDoesNotOpenSession() {
        let home = TrainingHomeVM()
        home.showTemplatePicker()
        home.isTemplatePickerPresented = false

        home.templatePickerDidDismiss()

        #expect(home.activeSession == nil)
        #expect(!home.isSessionPresented)
    }
}

@MainActor
struct TemplateSessionTests {

    /// Все подходы шаблона по порядку approach_number; отдых шаблона не берётся; не отмечены.
    @Test func templateSetsArePrefilledWithoutRest() {
        let clock = TestClock()
        let vm = ActiveTrainingVM(trainingDate: clock.now, template: .push, service: StubTrainingService(), now: { clock.now })

        let bench = vm.exercises[0].sets
        #expect(bench.map(\.weight) == [60, 70])
        #expect(bench.map(\.reps) == [10, 8])
        #expect(bench.allSatisfy { $0.rest == 0 && $0.restTimerState == .idle && !$0.isCompleted })
        #expect(vm.exercises[1].sets.isEmpty)
        #expect(vm.totalWeight == 1160)
    }

    @Test func templateSaveSendsPostWithRenumberedSets() async throws {
        let clock = TestClock()
        let service = StubTrainingService(results: [.success(.serverResponse)])
        let vm = ActiveTrainingVM(trainingDate: clock.now, template: .push, service: service, now: { clock.now })
        clock.advance(30 * 60)

        await vm.save(sRPE: 8, comment: nil)

        #expect(vm.state == .loaded(.serverResponse))
        #expect(await service.updated.isEmpty)
        let sent = try #require(await service.sent.first)
        #expect(sent.date == clock.start)
        #expect(sent.input.time == 30 * 60)
        #expect(sent.input.trainingDetails.count == 1)
        #expect(sent.input.trainingDetails[0].sets == [
            ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 1),
            ExerciseSet(approachNumber: 2, weight: 70, repetitions: 8, rest: 1)
        ])
    }

    @Test func pastDateTemplateStartsRestAtOneSecond() {
        let clock = TestClock()
        let vm = ActiveTrainingVM(
            trainingDate: clock.now.addingTimeInterval(-3 * 86_400), template: .push,
            service: StubTrainingService(), now: { clock.now }
        )

        #expect(!vm.usesRestTimer)
        #expect(vm.exercises[0].sets.map(\.rest) == [1, 1])
    }
}

// MARK: - Task 10: отдых без таймера

@MainActor
struct ManualRestTests {

    @Test func todayUsesTimerAndIgnoresManualRest() throws {
        let (vm, _, _) = makeSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, seconds: 90)

        #expect(vm.usesRestTimer)
        #expect(vm.exercises[0].sets[0].rest == 0)
        #expect(!vm.hasInvalidRest)
    }

    @Test func pastDateCopiesRestOfPreviousSet() {
        let vm = makePastSession()
        vm.addExercise(.bench)
        let first = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        #expect(vm.exercises[0].sets[0].rest == 1)

        vm.updateRest(exerciseId: Exercise.bench.id, setId: first, seconds: 125)
        vm.addSet(exerciseId: Exercise.bench.id)

        #expect(!vm.usesRestTimer)
        #expect(vm.exercises[0].sets.map(\.rest) == [125, 125])
    }

    @Test func pastDateCheckmarkDoesNotStartTimer() {
        let vm = makePastSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        vm.startRestTimer(exerciseId: Exercise.bench.id, setId: set)

        #expect(vm.exercises[0].sets[0].restTimerState == .idle)
    }

    @Test func zeroRestBlocksSaveAndIsNotReplaced() async {
        let service = StubTrainingService(results: [.success(.serverResponse)])
        let vm = makePastSession(service: service)
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        vm.setDuration(DurationParts(hours: 1, minutes: 0, seconds: 0))
        vm.draftSRPE = 7
        #expect(vm.canSave)

        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, seconds: 0)

        #expect(vm.hasInvalidRest)
        #expect(!vm.canSave)
        #expect(vm.makeInput(sRPE: 7, comment: nil, time: 600).trainingDetails[0].sets[0].rest == 0)
        await vm.saveDraft()
        #expect(await service.sent.isEmpty)
    }

    @Test func restIsClampedToWheelRange() {
        let vm = makePastSession()
        vm.addExercise(.bench)
        let set = vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)

        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, seconds: 10_000)

        #expect(vm.exercises[0].sets[0].rest == 59 * 60 + 59)
    }

    @Test func pastDateSessionHasNoTimers() {
        let vm = makePastSession()

        #expect(vm.startTime == nil)
        #expect(!vm.usesRestTimer)
        #expect(vm.showsDurationPicker)
        #expect(vm.title == String(localized: "training.active.title_new"))
    }

    @Test func pastDateSaveUsesPickerTimeAndDateFromInit() async throws {
        let service = StubTrainingService(results: [.success(.serverResponse)])
        let vm = makePastSession(service: service)
        vm.addExercise(.bench)
        vm.addFilledSet(exercise: .bench, weight: 60, reps: 10)
        vm.prepareForFinish()
        vm.setDuration(DurationParts(hours: 0, minutes: 45, seconds: 30))

        await vm.save(sRPE: 6, comment: "")

        let sent = try #require(await service.sent.first)
        #expect(sent.date == vm.trainingDate)
        #expect(sent.input.time == 45 * 60 + 30)
        #expect(sent.input.trainingDetails[0].sets[0].rest == 1)
    }
}

// MARK: - Task 10: создание с выбором «Свободная / Из шаблона»

@MainActor
struct TrainingCreateFlowTests {

    /// Одно правило для всех точек входа: сегодня — таймеры идут, прошлая дата — нет.
    @Test func todayStartsTimersFromEveryEntryPoint() throws {
        let clock = TestClock()

        // Таб «Тренировка».
        let home = TrainingHomeVM(now: { clock.now })
        home.startFreeTraining(service: StubTrainingService())
        #expect(home.activeSession?.startTime == clock.now)

        // DayDetail сегодняшнего дня (дата — начало дня) и «+» календаря (текущий момент).
        for date in [AppCalendar.current.startOfDay(for: clock.now), clock.now] {
            let flow = makeFlow(clock)
            flow.begin(date: date)
            flow.chooseFree()
            let session = try #require(flow.session)
            #expect(session.startTime == clock.now)
            #expect(session.usesRestTimer)
            #expect(session.title == String(localized: "training.active.title_free"))
        }

        // Из шаблона на сегодня.
        let flow = makeFlow(clock)
        flow.begin(date: AppCalendar.current.startOfDay(for: clock.now))
        flow.chooseTemplate()
        flow.pickTemplate(.push, exerciseName: { _ in "" }, service: StubTrainingService())
        flow.templatePickerDidDismiss()
        #expect(flow.session?.startTime == clock.now)
    }

    @Test func pastDateHasNoStartTime() throws {
        let clock = TestClock()
        let flow = makeFlow(clock)
        let past = clock.now.addingTimeInterval(-86_400)

        flow.begin(date: past)
        flow.chooseFree()

        let session = try #require(flow.session)
        #expect(session.trainingDate == past)
        #expect(session.startTime == nil)
        #expect(!session.usesRestTimer)
    }

    @Test func beginShowsChoiceAndFreeOpensCreateSession() throws {
        let clock = TestClock()
        let flow = makeFlow(clock)

        flow.begin(date: clock.now)
        #expect(flow.isChoicePresented)
        #expect(flow.trainingDate == clock.now)
        #expect(!flow.isSessionPresented)

        flow.choose(.free, service: StubTrainingService())

        #expect(!flow.isChoicePresented)
        #expect(flow.isSessionPresented)
        #expect(!flow.isTemplatePickerPresented)
        let session = try #require(flow.session)
        #expect(session.mode == .create)
        #expect(session.exercises.isEmpty)
    }

    @Test func templateOpensPickerThenSessionAfterDismiss() throws {
        let clock = TestClock()
        let flow = makeFlow(clock)
        let past = clock.now.addingTimeInterval(-2 * 86_400)
        flow.begin(date: past)

        flow.choose(.template, service: StubTrainingService())
        #expect(!flow.isChoicePresented)
        #expect(flow.isTemplatePickerPresented)
        #expect(!flow.isSessionPresented)

        flow.pickTemplate(.push, exerciseName: { _ in "Жим лёжа" }, service: StubTrainingService())
        #expect(!flow.isTemplatePickerPresented)
        #expect(!flow.isSessionPresented)
        flow.templatePickerDidDismiss()

        let session = try #require(flow.session)
        #expect(session.mode == .create)
        #expect(session.trainingDate == past)
        #expect(session.title == "Жим")
        #expect(session.exercises.map(\.id) == [Exercise.bench.id, Exercise.squat.id])
        #expect(session.exercises[0].sets.map(\.rest) == [1, 1])
    }

    @Test func dismissingPickerWithoutChoiceOpensNothing() {
        let clock = TestClock()
        let flow = makeFlow(clock)
        flow.begin(date: clock.now)
        flow.chooseTemplate()

        flow.isTemplatePickerPresented = false
        flow.templatePickerDidDismiss()

        #expect(flow.session == nil)
    }

    /// «Отмена»: алерт закрывается, ничего не открывается, алерт можно показать снова.
    @Test func cancelOpensNothing() {
        let clock = TestClock()
        let flow = makeFlow(clock)
        flow.begin(date: clock.now)

        flow.cancelChoice()

        #expect(!flow.isChoicePresented)
        #expect(!flow.isTemplatePickerPresented)
        #expect(flow.session == nil)
        flow.begin(date: clock.now)
        #expect(flow.isChoicePresented)
    }

    @Test func beginIsIgnoredWhileSessionIsOpen() {
        let clock = TestClock()
        let flow = makeFlow(clock)
        flow.begin(date: clock.now)
        flow.chooseFree()

        flow.begin(date: clock.now)

        #expect(!flow.isChoicePresented)
    }

    @Test func finishClosesSession() {
        let clock = TestClock()
        let flow = makeFlow(clock)
        flow.begin(date: clock.now)
        flow.chooseFree()

        flow.finish()

        #expect(!flow.isSessionPresented)
        #expect(flow.session == nil)
    }

    private func makeFlow(_ clock: TestClock) -> TrainingCreateFlow {
        TrainingCreateFlow(
            feedback: TrainingFeedback(setCompleted: {}, saveSucceeded: {}, saveFailed: {}),
            now: { clock.now }
        )
    }
}

@MainActor
private extension TrainingCreateFlow {
    func chooseFree() {
        choose(.free, service: StubTrainingService())
    }

    func chooseTemplate() {
        choose(.template, service: StubTrainingService())
    }
}

// MARK: - Task 10: редактирование

@MainActor
struct EditTrainingTests {

    @Test func editingLoadsEverythingFromTraining() {
        let vm = makeEditor()

        #expect(vm.mode == .edit(trainingId: 42))
        #expect(vm.trainingDate == Training.stored.date)
        #expect(vm.startTime == nil)
        #expect(!vm.usesRestTimer)
        #expect(vm.showsDurationPicker)
        #expect(vm.exercises.map(\.id) == [Exercise.squat.id])
        #expect(vm.exercises[0].name == "Присед")
        let sets = vm.exercises[0].sets
        #expect(sets.map(\.weight) == [60, 100])
        #expect(sets.map(\.reps) == [10, 5])
        #expect(sets.map(\.rest) == [90, 150])
        #expect(vm.draftSRPE == 6)
        #expect(vm.draftComment == "Тяжело")
        #expect(vm.durationParts == DurationParts(hours: 1, minutes: 2, seconds: 5))
        #expect(vm.resolvedTime(at: .now) == 3725)
        #expect(!vm.hasChanges)
        #expect(vm.canSave)
    }

    @Test func finishKeepsPrefilledDuration() {
        let vm = makeEditor()

        vm.prepareForFinish()

        #expect(vm.durationParts.totalSeconds == 3725)
    }

    @Test func saveSendsPutWithIdDateAndEditedFields() async throws {
        let service = StubTrainingService(results: [.success(.serverResponse)])
        let vm = makeEditor(service: service)
        let set = vm.exercises[0].sets[0].id
        vm.updateSet(exerciseId: Exercise.squat.id, setId: set, weight: 62.5, reps: 12)
        vm.updateRest(exerciseId: Exercise.squat.id, setId: set, seconds: 75)
        vm.setDuration(DurationParts(hours: 0, minutes: 50, seconds: 0))
        vm.draftSRPE = 9
        vm.draftComment = "  Легче  "

        await vm.saveDraft()

        #expect(await service.sent.isEmpty)
        let body = try #require(await service.updated.first)
        #expect(body.id == 42)
        #expect(body.userId == 7)
        #expect(body.date == Training.stored.date)
        #expect(body.sessionLoad == Training.stored.sessionLoad)
        #expect(body.sRPE == 9)
        #expect(body.time == 3000)
        #expect(body.comment == "Легче")
        #expect(body.trainingDetails[0].sets == [
            ExerciseSet(approachNumber: 1, weight: 62.5, repetitions: 12, rest: 75),
            ExerciseSet(approachNumber: 2, weight: 100, repetitions: 5, rest: 150)
        ])
        #expect(body.totalWeight == 750 + 500)
        // После ответа — значения сервера.
        #expect(vm.savedTraining == .serverResponse)
    }

    @Test func putBodySerializesAsCalendarOutSchema() throws {
        let vm = makeEditor()
        let input = vm.makeInput(sRPE: 6, comment: "Тяжело", time: 3725)
        let body = ActiveTrainingVM.updateBody(.stored, with: input)

        let request = LiveTrainingService.updateRequest(body)
        let data = try JSONCoding.makeEncoder().encode(body)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(request.method == .put)
        #expect(request.path == "/calendar/\(JSONCoding.string(from: Training.stored.date, format: .day))/42")
        for key in ["id", "user_id", "date", "session_load", "time", "training_details", "comment", "sRPE"] {
            #expect(json[key] != nil, "нет ключа \(key)")
        }
        let sets = try #require((json["training_details"] as? [[String: Any]])?.first?["sets"] as? [[String: Any]])
        #expect(sets.map { $0["rest"] as? Int } == [90, 150])
    }

    @Test func changesAreDetectedByValue() throws {
        let vm = makeEditor()
        let set = vm.exercises[0].sets[0].id

        vm.updateRest(exerciseId: Exercise.squat.id, setId: set, seconds: 91)
        #expect(vm.hasChanges)
        vm.updateRest(exerciseId: Exercise.squat.id, setId: set, seconds: 90)
        #expect(!vm.hasChanges)

        vm.draftComment = "другой"
        #expect(vm.hasChanges)
        vm.draftComment = "Тяжело"

        vm.setDuration(DurationParts(totalSeconds: 3726))
        #expect(vm.hasChanges)
        vm.setDuration(DurationParts(totalSeconds: 3725))

        vm.draftSRPE = 7
        #expect(vm.hasChanges)
        vm.draftSRPE = 6

        vm.addSet(exerciseId: Exercise.squat.id)
        #expect(vm.hasChanges)
    }

    @Test func durationBelowMinimumBlocksSave() {
        let vm = makeEditor()

        vm.setDuration(DurationParts(hours: 0, minutes: 0, seconds: 59))

        #expect(!vm.canSave)
    }

    @Test func failedPutKeepsForm() async {
        let service = StubTrainingService(results: [.failure(.server(""))])
        let vm = makeEditor(service: service)
        vm.draftComment = "новый"

        await vm.saveDraft()

        #expect(vm.saveError == .server(""))
        #expect(vm.draftComment == "новый")
        #expect(vm.hasChanges)
    }
}

// MARK: - Helpers

@MainActor
// Дефолтные аргументы вычисляются вне MainActor, поэтому заглушку создаём внутри.
private func makePastSession(service: StubTrainingService? = nil) -> ActiveTrainingVM {
    let clock = TestClock()
    return ActiveTrainingVM(
        trainingDate: clock.now.addingTimeInterval(-2 * 86_400),
        service: service ?? StubTrainingService(),
        feedback: TrainingFeedback(setCompleted: {}, saveSucceeded: {}, saveFailed: {}),
        now: { clock.now }
    )
}

@MainActor
private func makeEditor(service: StubTrainingService? = nil) -> ActiveTrainingVM {
    ActiveTrainingVM(
        editing: .stored,
        exerciseName: { $0 == Exercise.squat.id ? "Присед" : "?" },
        service: service ?? StubTrainingService(),
        feedback: TrainingFeedback(setCompleted: {}, saveSucceeded: {}, saveFailed: {})
    )
}

@MainActor
private func makeSession(
    results: [Result<Training, AppError>] = []
) -> (ActiveTrainingVM, TestClock, SessionSpy) {
    let clock = TestClock()
    let spy = SessionSpy(service: StubTrainingService(results: results))
    let vm = ActiveTrainingVM(
        trainingDate: clock.now,
        service: spy.service,
        feedback: spy.feedback,
        now: { clock.now }
    )
    return (vm, clock, spy)
}

@MainActor
private extension ActiveTrainingVM {
    @discardableResult
    func addFilledSet(exercise: Exercise, weight: Double, reps: Int) -> UUID {
        addSet(exerciseId: exercise.id)
        let id = exercises.first { $0.id == exercise.id }!.sets.last!.id
        updateSet(exerciseId: exercise.id, setId: id, weight: weight, reps: reps)
        return id
    }
}

private final class TestClock: @unchecked Sendable {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    private(set) var now: Date

    init() {
        now = start
    }

    func advance(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }
}

/// Сервис-заглушка и счётчики haptics одной сессии.
@MainActor
private final class SessionSpy {
    let service: StubTrainingService
    private(set) var setCompleted = 0
    private(set) var succeeded = 0
    private(set) var failed = 0

    init(service: StubTrainingService) {
        self.service = service
    }

    var feedback: TrainingFeedback {
        TrainingFeedback(
            setCompleted: { self.setCompleted += 1 },
            saveSucceeded: { self.succeeded += 1 },
            saveFailed: { self.failed += 1 }
        )
    }
}

private actor StubTrainingService: TrainingService {
    struct Call {
        let input: TrainingInput
        let date: Date
    }

    private var results: [Result<Training, AppError>]
    private(set) var sent: [Call] = []
    private(set) var updated: [Training] = []

    init(results: [Result<Training, AppError>] = []) {
        self.results = results
    }

    func create(_ input: TrainingInput, date: Date) async throws -> Training {
        sent.append(Call(input: input, date: date))
        guard !results.isEmpty else { throw AppError.unknown }
        return try results.removeFirst().get()
    }

    func update(_ training: Training) async throws -> Training {
        updated.append(training)
        guard !results.isEmpty else { throw AppError.unknown }
        return try results.removeFirst().get()
    }
}

private actor StubTemplatesService: TemplatesService {
    private let result: Result<[TrainingTemplate], AppError>

    init(_ result: Result<[TrainingTemplate], AppError>) {
        self.result = result
    }

    func list() async throws -> [TrainingTemplateSummary] {
        try result.get().map { TrainingTemplateSummary(id: $0.id, name: $0.name) }
    }

    func all() async throws -> [TrainingTemplate] {
        try result.get()
    }

    func create(_ input: TrainingTemplateInput) async throws -> TrainingTemplate {
        throw AppError.server("not implemented in stub")
    }

    func update(id: Int, _ input: TrainingTemplateInput) async throws -> TrainingTemplate {
        throw AppError.server("not implemented in stub")
    }

    func delete(id: Int) async throws {
        throw AppError.server("not implemented in stub")
    }
}

// MARK: - Общий ExercisePicker из сессии (регрессия после выноса в Core/UI)

@MainActor
struct SessionExercisePickerTests {
    /// Та же связка, что в ActiveTrainingView: исключены упражнения сессии, выбор добавляет в сессию.
    private func picker(for session: ActiveTrainingVM) async -> ExercisePickerVM {
        let vm = ExercisePickerVM(
            service: StubExercisesService(exercises: [.pickerBench, .pickerSquat, .pickerDips]),
            catalogService: PickerStubCatalogService(),
            excludedExerciseIds: Set(session.exercises.map(\.id)),
            onSelect: { session.addExercise($0) },
            locale: Locale(identifier: "ru_RU")
        )
        await vm.load()
        return vm
    }

    @Test func addedExercisesAreExcludedAndCannotBeAddedTwice() async {
        let (session, _, _) = makeSession()
        session.addExercise(.pickerBench)
        let vm = await picker(for: session)

        #expect(vm.isExcluded(.pickerBench))
        #expect(!vm.select(.pickerBench))
        #expect(session.exercises.map(\.id) == [Exercise.pickerBench.id])
    }

    @Test func tapAddsExerciseToSession() async {
        let (session, _, _) = makeSession()
        session.addExercise(.pickerBench)
        let vm = await picker(for: session)

        #expect(!vm.isExcluded(.pickerSquat))
        #expect(vm.select(.pickerSquat))
        #expect(session.exercises.map(\.id) == [Exercise.pickerBench.id, Exercise.pickerSquat.id])
    }
}

private struct PickerStubCatalogService: ExerciseCatalogService {
    var failure: AppError?

    func exerciseTypes() async throws -> [ExerciseType] { [] }

    func muscleGroups() async throws -> [MuscleGroup] {
        if let failure { throw failure }
        return [MuscleGroup(id: 4, name: "Трицепс"), MuscleGroup(id: 1, name: "Грудь"), MuscleGroup(id: 2, name: "Ноги")]
    }
}

private extension Exercise {
    static let pickerBench = Exercise(
        id: 10, name: "Жим лёжа", createdBy: 1, typeOfExerciseId: 1,
        muscleGroupInExercise: [
            MuscleGroupCoefficient(id: 1, name: "Грудь", coefficient: 1),
            MuscleGroupCoefficient(id: 4, name: "Трицепс", coefficient: 0.5)
        ],
        isGlobal: true
    )
    static let pickerSquat = Exercise(
        id: 20, name: "Присед", createdBy: 1, typeOfExerciseId: 1,
        muscleGroupInExercise: [MuscleGroupCoefficient(id: 2, name: "Ноги", coefficient: 1)],
        isGlobal: true
    )
    static let pickerDips = Exercise(
        id: 30, name: "Отжимания на брусьях", createdBy: 1, typeOfExerciseId: 1,
        muscleGroupInExercise: [MuscleGroupCoefficient(id: 4, name: "Трицепс", coefficient: 1)],
        isGlobal: true
    )
}

private struct StubExercisesService: ExercisesService {
    let exercises: [Exercise]

    func list() async throws -> [Exercise] { exercises }
    func create(_ input: ExerciseInput) async throws -> Exercise { throw AppError.unknown }
    func update(_ exercise: Exercise) async throws -> Exercise { throw AppError.unknown }
    func delete(id: Int) async throws { throw AppError.unknown }
}

/// Сетевая заглушка для проверки live-сервисов целиком: путь, декодинг, маппинг ошибок.
private final class TemplatesStubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, String)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?

    static func setHandler(_ newHandler: @escaping Handler) {
        lock.withLock { handler = newHandler }
    }

    static func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TemplatesStubURLProtocol.self]
        return APIClient(
            config: AppConfig(baseURL: URL(string: "http://test.local:8000")!),
            session: URLSession(configuration: configuration),
            tokenStorage: TemplatesTestTokenStorage()
        )
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.lock.withLock({ Self.handler }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        let (status, body) = handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private struct TemplatesTestTokenStorage: TokenStoring {
    func accessToken() async -> String? { "access" }
    func refreshToken() async -> String? { nil }
    func save(_ tokens: AuthTokens) async throws {}
    func login() async -> String? { nil }
    func saveLogin(_ login: String?) async throws {}
    func clear() async throws {}
}

private extension TrainingTemplate {
    static let push = TrainingTemplate(
        id: 3,
        name: "Жим",
        userId: 7,
        details: [
            TemplateExercise(exerciseId: Exercise.bench.id, sets: [
                ExerciseSet(approachNumber: 2, weight: 70, repetitions: 8, rest: 120),
                ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90)
            ]),
            TemplateExercise(exerciseId: Exercise.squat.id, sets: [])
        ]
    )
}

private extension Exercise {
    static let bench = Exercise(
        id: 10, name: "Жим лёжа", createdBy: 1, typeOfExerciseId: 1, muscleGroupInExercise: [], isGlobal: true
    )
    static let squat = Exercise(
        id: 20, name: "Присед", createdBy: 1, typeOfExerciseId: 1, muscleGroupInExercise: [], isGlobal: true
    )
}

private extension Training {
    /// Сохранённая тренировка для редактирования: подходы приходят не по порядку.
    static let stored = Training(
        id: 42,
        userId: 7,
        date: Date(timeIntervalSince1970: 1_799_000_000),
        sRPE: 6,
        time: 3725,
        totalWeight: 1100,
        maxWeight: 100,
        totalReps: 15,
        setsCount: 2,
        sessionLoad: 372,
        trainingDetails: [
            TrainingExercise(exerciseId: Exercise.squat.id, sets: [
                ExerciseSet(approachNumber: 2, weight: 100, repetitions: 5, rest: 150),
                ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90)
            ], totalWeightExercise: 1100, maxWeightExercise: 100, totalRepsExercise: 15, setsCountExercise: 2)
        ],
        comment: "Тяжело"
    )

    static let serverResponse = Training(
        id: 501,
        userId: 7,
        date: Date(timeIntervalSince1970: 1_800_000_000),
        sRPE: 7,
        time: 1200,
        totalWeight: 612.5,
        maxWeight: 60,
        totalReps: 10,
        setsCount: 1,
        sessionLoad: 140,
        trainingDetails: [],
        comment: "ok"
    )
}
