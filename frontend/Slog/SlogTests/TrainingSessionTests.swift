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

// MARK: - Helpers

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

    init(results: [Result<Training, AppError>] = []) {
        self.results = results
    }

    func create(_ input: TrainingInput, date: Date) async throws -> Training {
        sent.append(Call(input: input, date: date))
        guard !results.isEmpty else { throw AppError.unknown }
        return try results.removeFirst().get()
    }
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
