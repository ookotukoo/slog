import Foundation
import Testing
@testable import Slog

// MARK: - TemplatesService (сеть)

// Обработчик URLProtocol глобальный, поэтому тесты сьюта не должны идти параллельно.
@Suite(.serialized)
struct TemplatesServiceCRUDTests {

    @Test func createPostsInputAndDecodesTemplate() async throws {
        let recorder = TemplatesRequestRecorder()
        TemplatesCRUDStubURLProtocol.setHandler { request in
            recorder.record(request)
            return (200, Self.templateJSON(id: 5, name: "Ноги"))
        }

        let saved = try await LiveTemplatesService(client: TemplatesCRUDStubURLProtocol.makeClient()).create(.legs)

        let request = try #require(recorder.requests.first)
        #expect(request.method == "POST")
        #expect(request.path == "/trainingtemplate/add/")
        #expect(try decodedBody(request.body) == TrainingTemplateInput.legs)
        #expect(saved.id == 5)
        #expect(saved.details[0].sets[0] == ExerciseSet(approachNumber: 1, weight: 60.5, repetitions: 10, rest: 90))
    }

    @Test func updatePutsInputWithIdInPath() async throws {
        let recorder = TemplatesRequestRecorder()
        TemplatesCRUDStubURLProtocol.setHandler { request in
            recorder.record(request)
            return (200, Self.templateJSON(id: 7, name: "Ноги"))
        }

        let saved = try await LiveTemplatesService(client: TemplatesCRUDStubURLProtocol.makeClient()).update(id: 7, .legs)

        let request = try #require(recorder.requests.first)
        #expect(request.method == "PUT")
        #expect(request.path == "/trainingtemplate/7/")
        let body = try #require(request.body)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        // `TrainingTemplateInSchema` без id: он только в URL.
        #expect(Set(json.keys) == ["name", "details"])
        #expect(saved.id == 7)
    }

    @Test func deleteSendsDeleteToTemplatePath() async throws {
        let recorder = TemplatesRequestRecorder()
        TemplatesCRUDStubURLProtocol.setHandler { request in
            recorder.record(request)
            return (200, Self.templateJSON(id: 9, name: "Ноги"))
        }

        try await LiveTemplatesService(client: TemplatesCRUDStubURLProtocol.makeClient()).delete(id: 9)

        let request = try #require(recorder.requests.first)
        #expect(request.method == "DELETE")
        #expect(request.path == "/trainingtemplate/9/")
        #expect(request.body == nil)
    }

    @Test func createValidationErrorIsAppError() async {
        TemplatesCRUDStubURLProtocol.setHandler { _ in
            (422, #"{"detail": "Указанного упражнения не существует."}"#)
        }

        await #expect(throws: AppError.validation("Указанного упражнения не существует.")) {
            try await LiveTemplatesService(client: TemplatesCRUDStubURLProtocol.makeClient()).create(.legs)
        }
    }

    @Test func deleteNotFoundIsAppError() async {
        TemplatesCRUDStubURLProtocol.setHandler { _ in (404, #"{"detail": "Нет шаблона"}"#) }

        await #expect(throws: AppError.self) {
            try await LiveTemplatesService(client: TemplatesCRUDStubURLProtocol.makeClient()).delete(id: 1)
        }
    }

    @Test func requestsMatchContract() {
        #expect(LiveTemplatesService.createRequest(.legs).method == .post)
        #expect(LiveTemplatesService.createRequest(.legs).path == "/trainingtemplate/add/")
        #expect(LiveTemplatesService.updateRequest(id: 3, .legs).method == .put)
        #expect(LiveTemplatesService.updateRequest(id: 3, .legs).path == "/trainingtemplate/3/")
        #expect(LiveTemplatesService.deleteRequest(id: 3).method == .delete)
        #expect(LiveTemplatesService.deleteRequest(id: 3).path == "/trainingtemplate/3/")
    }

    private func decodedBody(_ data: Data?) throws -> TrainingTemplateInput {
        try JSONCoding.makeDecoder().decode(TrainingTemplateInput.self, from: try #require(data))
    }

    private static func templateJSON(id: Int, name: String) -> String {
        #"""
        {"id": \#(id), "name": "\#(name)", "user_id": 1, "details": [
          {"exercise_id": 10, "sets": [{"approach_number": 1, "weight": 60.5, "repetitions": 10, "rest": 90}]}
        ]}
        """#
    }
}

// MARK: - Сериализация

@MainActor
struct TemplateInputSerializationTests {

    @Test func encodesPlannedSetsInSnakeCase() throws {
        let data = try JSONCoding.makeEncoder().encode(TrainingTemplateInput.legs)
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let details = try #require(json["details"] as? [[String: Any]])
        let sets = try #require(details.first?["sets"] as? [[String: Any]])

        #expect(json["name"] as? String == "Ноги")
        #expect(details.first?["exercise_id"] as? Int == 10)
        #expect(sets.count == 2)
        #expect(sets[0]["approach_number"] as? Int == 1)
        #expect(sets[0]["weight"] as? Double == 60.5)
        #expect(sets[0]["repetitions"] as? Int == 10)
        #expect(sets[0]["rest"] as? Int == 90)
        #expect(sets[1]["approach_number"] as? Int == 2)
        #expect(sets.allSatisfy { ($0["rest"] as? Int ?? 0) >= 1 && ($0["repetitions"] as? Int ?? 0) >= 1 })
    }

    @Test func roundTripKeepsValues() throws {
        let data = try JSONCoding.makeEncoder().encode(TrainingTemplateInput.legs)
        let decoded = try JSONCoding.makeDecoder().decode(TrainingTemplateInput.self, from: data)
        #expect(decoded == .legs)
    }

    @Test func formRenumbersSetsFromOneAfterRemoval() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.addExercise(.bench)
        vm.fillSet(0, weight: 60, repetitions: 10, rest: 90)
        vm.addSet(exerciseId: Exercise.bench.id)
        vm.addSet(exerciseId: Exercise.bench.id)
        let middle = vm.exercises[0].sets[1].id
        vm.removeSet(exerciseId: Exercise.bench.id, setId: middle)

        #expect(vm.input?.details[0].sets.map(\.approachNumber) == [1, 2])
    }

    @Test func emptyWeightIsSentAsZeroAndFilledWeightAsIs() throws {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.name = "Ноги"
        vm.addExercise(.bench)
        vm.fillSet(0, weight: nil, repetitions: 5, rest: 90)
        vm.addSet(exerciseId: Exercise.bench.id)
        vm.fillSet(1, weight: 62.5, repetitions: 5, rest: 90)

        let sets = try #require(vm.input).details[0].sets
        #expect(sets == [
            ExerciseSet(approachNumber: 1, weight: 0, repetitions: 5, rest: 90),
            ExerciseSet(approachNumber: 2, weight: 62.5, repetitions: 5, rest: 90)
        ])

        let data = try JSONCoding.makeEncoder().encode(try #require(vm.input))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let encodedSets = try #require((json["details"] as? [[String: Any]])?.first?["sets"] as? [[String: Any]])
        #expect(encodedSets[0]["weight"] as? Double == 0)
        #expect(encodedSets[1]["weight"] as? Double == 62.5)
    }

    @Test func inputIsNilWhileRequiredFieldsAreEmpty() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.name = "Ноги"
        vm.addExercise(.bench)
        vm.fillSet(0, weight: 60, repetitions: 5, rest: nil)

        #expect(vm.input == nil)
    }
}

// MARK: - Числа

struct TemplateNumberFormatTests {

    @Test func parsesWeightWithBothSeparatorsAndRounds() {
        let ru = Locale(identifier: "ru_RU")
        #expect(TemplateNumberFormat.parseWeight("62,5", locale: ru) == 62.5)
        #expect(TemplateNumberFormat.parseWeight("62.5", locale: ru) == 62.5)
        #expect(TemplateNumberFormat.parseWeight("0", locale: ru) == 0)
        #expect(TemplateNumberFormat.parseWeight("62,499", locale: ru) == 62.5)
        #expect(TemplateNumberFormat.parseWeight("-5", locale: ru) == nil)
        #expect(TemplateNumberFormat.parseWeight("", locale: ru) == nil)
        #expect(TemplateNumberFormat.parseWeight("abc", locale: ru) == nil)
    }

    @Test func formatsWeightWithLocaleSeparator() {
        #expect(TemplateNumberFormat.weightText(62.5, locale: Locale(identifier: "ru_RU")) == "62,5")
        #expect(TemplateNumberFormat.weightText(60, locale: Locale(identifier: "ru_RU")) == "60")
    }

    @Test func parsesIntegers() {
        #expect(TemplateNumberFormat.parseInt("12") == 12)
        #expect(TemplateNumberFormat.parseInt("0") == 0)
        #expect(TemplateNumberFormat.parseInt("") == nil)
        #expect(TemplateNumberFormat.parseInt("1,5") == nil)
        #expect(TemplateNumberFormat.parseInt("-1") == nil)
        #expect(TemplateNumberFormat.parseInt("١٢") == nil)
    }

    @Test func pluralizesExercisesCount() {
        #expect(TemplatesFormat.exercisesCount(1) == "1 упражнение")
        #expect(TemplatesFormat.exercisesCount(3) == "3 упражнения")
        #expect(TemplatesFormat.exercisesCount(5) == "5 упражнений")
        #expect(TemplatesFormat.exercisesCount(11) == "11 упражнений")
        #expect(TemplatesFormat.exercisesCount(21) == "21 упражнение")
        #expect(TemplatesFormat.exercisesCount(0) == "0 упражнений")
    }
}

// MARK: - TemplatesVM

@MainActor
struct TemplatesVMTests {

    @Test func loadSortsByNameAndCountsExercises() async {
        let service = StubTemplatesCRUDService(allResults: [.success([.push, .legsTemplate])])
        let vm = TemplatesVM(service: service, warning: {})

        await vm.load()

        #expect(vm.state == .loaded([.init(id: 4, name: "Ноги"), .init(id: 3, name: "Пуш")]))
        #expect(vm.exerciseCount(for: 3) == 2)
        #expect(vm.exerciseCount(for: 4) == 1)
    }

    @Test func emptyListIsEmptyState() async {
        let vm = TemplatesVM(service: StubTemplatesCRUDService(allResults: [.success([])]), warning: {})

        await vm.load()

        #expect(vm.state == .empty)
    }

    @Test func errorThenRetryLoads() async {
        let service = StubTemplatesCRUDService(allResults: [.failure(.network), .success([.push])])
        let vm = TemplatesVM(service: service, warning: {})

        await vm.load()
        #expect(vm.state == .error(.network))

        await vm.load()
        #expect(vm.state == .loaded([.init(id: 3, name: "Пуш")]))
    }

    @Test func refreshFailureKeepsDataAndReportsError() async {
        let service = StubTemplatesCRUDService(allResults: [.success([.push]), .failure(.network)])
        let vm = TemplatesVM(service: service, warning: {})
        await vm.load()

        await vm.refresh()

        #expect(vm.state == .loaded([.init(id: 3, name: "Пуш")]))
        #expect(vm.refreshError == .network)
    }

    @Test func deleteCallsServiceRefreshesAndWarns() async {
        let service = StubTemplatesCRUDService(
            allResults: [.success([.push, .legsTemplate]), .success([.legsTemplate])],
            deleteResults: [.success(())]
        )
        var warnings = 0
        let vm = TemplatesVM(service: service, warning: { warnings += 1 })
        await vm.load()

        let deleted = await vm.delete(template: .init(id: 3, name: "Пуш"))

        #expect(deleted)
        #expect(await service.deletedIDs == [3])
        #expect(await service.allCalls == 2)
        #expect(warnings == 1)
        #expect(vm.state == .loaded([.init(id: 4, name: "Ноги")]))
    }

    @Test func deleteFailureKeepsData() async {
        let service = StubTemplatesCRUDService(
            allResults: [.success([.push, .legsTemplate])],
            deleteResults: [.failure(.server("Ошибка"))]
        )
        var warnings = 0
        let vm = TemplatesVM(service: service, warning: { warnings += 1 })
        await vm.load()

        let deleted = await vm.delete(template: .init(id: 3, name: "Пуш"))

        #expect(!deleted)
        #expect(vm.deleteError == .server("Ошибка"))
        #expect(vm.state == .loaded([.init(id: 4, name: "Ноги"), .init(id: 3, name: "Пуш")]))
        #expect(warnings == 0)
        #expect(await service.allCalls == 1)
    }

    @Test func deletingLastTemplateShowsEmpty() async {
        let service = StubTemplatesCRUDService(
            allResults: [.success([.push]), .success([])],
            deleteResults: [.success(())]
        )
        let vm = TemplatesVM(service: service, warning: {})
        await vm.load()

        await vm.delete(template: .init(id: 3, name: "Пуш"))

        #expect(vm.state == .empty)
    }
}

// MARK: - TemplateEditVM

@MainActor
struct TemplateEditVMTests {

    @Test func addExerciseAddsOneEmptySet() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())

        vm.addExercise(.bench)

        #expect(vm.exercises.count == 1)
        #expect(vm.exercises[0].sets.count == 1)
        let set = vm.exercises[0].sets[0]
        #expect(set.weight == nil)
        #expect(set.repetitions == nil)
        #expect(set.rest == nil)
        #expect(vm.exerciseName(for: Exercise.bench.id) == "Жим лёжа")
    }

    @Test func addingSameExerciseTwiceIsIgnored() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())

        vm.addExercise(.bench)
        vm.addExercise(.bench)

        #expect(vm.exercises.count == 1)
    }

    @Test(arguments: [
        SetValues(weight: 62.5, repetitions: 5, rest: 90),
        SetValues(weight: nil, repetitions: nil, rest: nil),
        SetValues(weight: 62.5, repetitions: nil, rest: 90)
    ])
    func addSetCopiesPreviousSetIncludingEmptyFields(previous: SetValues) {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.addExercise(.bench)
        vm.fillSet(0, weight: previous.weight, repetitions: previous.repetitions, rest: previous.rest)

        vm.addSet(exerciseId: Exercise.bench.id)

        let sets = vm.exercises[0].sets
        #expect(sets.count == 2)
        #expect(SetValues(sets[1]) == previous)
        #expect(sets[1].id != sets[0].id)
    }

    @Test func addSetToExerciseWithoutSetsIsEmpty() async {
        let template = TrainingTemplate(id: 8, name: "Пусто", userId: 1, details: [
            TemplateExercise(exerciseId: Exercise.bench.id, sets: [])
        ])
        let vm = TemplateEditVM.makeEdit(id: 8, service: StubTemplatesCRUDService(allResults: [.success([template])]))
        await vm.load()

        vm.addSet(exerciseId: Exercise.bench.id)

        #expect(SetValues(vm.exercises[0].sets[0]) == SetValues(weight: nil, repetitions: nil, rest: nil))
    }

    @Test func cannotRemoveLastSetOrLastExercise() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.addExercise(.bench)
        let onlySet = vm.exercises[0].sets[0].id

        vm.removeSet(exerciseId: Exercise.bench.id, setId: onlySet)
        vm.removeExercise(id: Exercise.bench.id)

        #expect(vm.exercises.count == 1)
        #expect(vm.exercises[0].sets.count == 1)
        #expect(!vm.canRemoveSet(exerciseId: Exercise.bench.id))
        #expect(!vm.canRemoveExercise)
    }

    @Test func removesSetAndExerciseWhenMoreThanOne() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.addExercise(.bench)
        vm.addExercise(.squat)
        vm.addSet(exerciseId: Exercise.bench.id)
        let second = vm.exercises[0].sets[1].id

        vm.removeSet(exerciseId: Exercise.bench.id, setId: second)
        vm.removeExercise(id: Exercise.squat.id)

        #expect(vm.exercises.map(\.exerciseId) == [Exercise.bench.id])
        #expect(vm.exercises[0].sets.count == 1)
    }

    // MARK: Валидация

    @Test func emptyNameIsInvalid() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.addExercise(.bench)
        vm.fillSet(0, weight: nil, repetitions: 5, rest: 90)
        vm.name = "   "

        #expect(vm.validationIssues == [.emptyName])
        #expect(!vm.canSave)
    }

    @Test func nameLongerThanContractLimitIsInvalid() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.addExercise(.bench)
        vm.fillSet(0, weight: nil, repetitions: 5, rest: 90)
        vm.name = String(repeating: "а", count: 51)
        #expect(vm.validationIssues == [.nameTooLong])

        vm.name = String(repeating: "а", count: 50)
        #expect(vm.isValid)
    }

    @Test func noExercisesIsInvalid() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.name = "Ноги"

        #expect(vm.validationIssues == [.noExercises])
    }

    @Test func exerciseWithoutSetsIsInvalid() async {
        let template = TrainingTemplate(id: 8, name: "Пусто", userId: 1, details: [
            TemplateExercise(exerciseId: Exercise.bench.id, sets: [])
        ])
        let vm = TemplateEditVM.makeEdit(id: 8, service: StubTemplatesCRUDService(allResults: [.success([template])]))
        await vm.load()

        #expect(vm.validationIssues == [.exerciseWithoutSets])
        #expect(!vm.canSave)
    }

    @Test func missingRepetitionsOrRestBlocksSave() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.name = "Ноги"
        vm.addExercise(.bench)

        vm.fillSet(0, weight: 60, repetitions: nil, rest: 90)
        #expect(vm.validationIssues == [.missingRequiredFields])
        #expect(!vm.canSave)

        vm.fillSet(0, weight: 60, repetitions: 5, rest: nil)
        #expect(vm.validationIssues == [.missingRequiredFields])
        #expect(!vm.canSave)

        vm.fillSet(0, weight: 60, repetitions: 5, rest: 90)
        #expect(vm.isValid)
        #expect(vm.canSave)
    }

    @Test func emptyWeightIsValid() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.name = "Подтягивания"
        vm.addExercise(.bench)
        vm.fillSet(0, weight: nil, repetitions: 5, rest: 90)

        #expect(vm.isValid)
        #expect(vm.canSave)
    }

    @Test func clearingRequiredFieldBlocksSaveAgain() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.name = "Ноги"
        vm.addExercise(.bench)
        vm.fillSet(0, weight: 60, repetitions: 5, rest: 90)
        let set = vm.exercises[0].sets[0].id

        vm.updateRepetitions(exerciseId: Exercise.bench.id, setId: set, nil)

        #expect(vm.validationIssues == [.missingRequiredFields])
        #expect(!vm.canSave)
    }

    @Test func zeroRepetitionsOrRestIsInvalidAndOneIsValid() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.name = "Ноги"
        vm.addExercise(.bench)

        vm.fillSet(0, weight: nil, repetitions: 0, rest: 90)
        #expect(vm.validationIssues == [.invalidRepetitions])
        #expect(!vm.canSave)

        vm.fillSet(0, weight: nil, repetitions: 5, rest: 0)
        #expect(vm.validationIssues == [.invalidRest])
        #expect(!vm.canSave)

        vm.fillSet(0, weight: nil, repetitions: 1, rest: 1)
        #expect(vm.isValid)
        #expect(vm.canSave)
    }

    @Test func weightIsRoundedToHundredths() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        vm.addExercise(.bench)
        let set = vm.exercises[0].sets[0].id

        vm.updateWeight(exerciseId: Exercise.bench.id, setId: set, 62.499)

        #expect(vm.exercises[0].sets[0].weight == 62.5)
    }

    // MARK: Сохранение

    @Test func createSavePostsInputAndRefreshesList() async {
        let created = TrainingTemplate(id: 11, name: "Ноги", userId: 1, details: [
            TemplateExercise(exerciseId: Exercise.bench.id, sets: [ExerciseSet(approachNumber: 1, weight: 0, repetitions: 1, rest: 1)])
        ])
        let service = StubTemplatesCRUDService(
            allResults: [.success([]), .success([created])],
            createResults: [.success(created)]
        )
        let list = TemplatesVM(service: service, warning: {})
        await list.load()
        var successes = 0
        let vm = TemplateEditVM(
            mode: .create,
            service: service,
            exercisesService: StubTemplateExercisesService(),
            onChange: { await list.refresh() },
            success: { successes += 1 },
            warning: {}
        )
        vm.name = "  Ноги "
        vm.addExercise(.bench)
        vm.fillSet(0, weight: nil, repetitions: 1, rest: 1)

        await vm.save()

        #expect(await service.created == [TrainingTemplateInput(name: "Ноги", details: created.details)])
        #expect(await service.updated.isEmpty)
        #expect(successes == 1)
        #expect(vm.isFinished)
        #expect(list.state == .loaded([.init(id: 11, name: "Ноги")]))
    }

    @Test func editLoadsFromAllAndSavePutsById() async {
        let updated = TrainingTemplate(id: 3, name: "Пуш 2", userId: 1, details: TrainingTemplate.push.details)
        let service = StubTemplatesCRUDService(
            allResults: [.success([.legsTemplate, .push])],
            updateResults: [.success(updated)]
        )
        var refreshed = 0
        let vm = TemplateEditVM.makeEdit(id: 3, service: service, onChange: { refreshed += 1 })

        await vm.load()
        #expect(vm.name == "Пуш")
        #expect(vm.exercises.map(\.exerciseId) == [Exercise.bench.id, Exercise.squat.id])
        // Подходы с сервера приходят не по порядку — в форме они отсортированы.
        #expect(vm.exercises[0].sets.map(\.weight) == [60, 70])
        #expect(!vm.hasChanges)

        vm.name = "Пуш 2"
        await vm.save()

        let calls = await service.updated
        #expect(calls.count == 1)
        #expect(calls.first?.id == 3)
        #expect(calls.first?.input.name == "Пуш 2")
        #expect(await service.created.isEmpty)
        #expect(refreshed == 1)
        #expect(vm.isFinished)
    }

    @Test func editMissingTemplateIsEmpty() async {
        let vm = TemplateEditVM.makeEdit(id: 99, service: StubTemplatesCRUDService(allResults: [.success([.push])]))

        await vm.load()

        #expect(vm.state == .empty)
        #expect(!vm.canSave)
    }

    @Test func editLoadErrorThenRetry() async {
        let vm = TemplateEditVM.makeEdit(
            id: 3,
            service: StubTemplatesCRUDService(allResults: [.failure(.network), .success([.push])])
        )

        await vm.load()
        #expect(vm.state == .error(.network))

        await vm.load()
        #expect(vm.name == "Пуш")
    }

    @Test func saveFailureKeepsFormAndReportsError() async {
        let service = StubTemplatesCRUDService(createResults: [.failure(.validation("Указанного упражнения не существует."))])
        var successes = 0
        var refreshed = 0
        let vm = TemplateEditVM(
            mode: .create,
            service: service,
            exercisesService: StubTemplateExercisesService(),
            onChange: { refreshed += 1 },
            success: { successes += 1 },
            warning: {}
        )
        vm.name = "Ноги"
        vm.addExercise(.bench)
        vm.fillSet(0, weight: 60, repetitions: 5, rest: 90)
        let before = vm.input

        await vm.save()

        #expect(vm.saveError == .validation("Указанного упражнения не существует."))
        #expect(vm.input == before)
        #expect(!vm.isFinished)
        #expect(!vm.isSaving)
        #expect(successes == 0)
        #expect(refreshed == 0)
    }

    @Test func invalidFormDoesNotHitNetwork() async {
        let service = StubTemplatesCRUDService()
        let vm = TemplateEditVM.makeCreate(service: service)
        vm.addExercise(.bench)

        await vm.save()

        #expect(await service.created.isEmpty)
        #expect(!vm.isFinished)
    }

    // MARK: Изменения и выход

    @Test func hasChangesComparesByValue() async {
        let vm = TemplateEditVM.makeEdit(id: 3, service: StubTemplatesCRUDService(allResults: [.success([.push])]))
        await vm.load()
        let set = vm.exercises[0].sets[0].id

        vm.updateWeight(exerciseId: Exercise.bench.id, setId: set, 65)
        #expect(vm.hasChanges)

        vm.updateWeight(exerciseId: Exercise.bench.id, setId: set, 60)
        #expect(!vm.hasChanges)

        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, nil)
        #expect(vm.hasChanges)

        vm.updateRest(exerciseId: Exercise.bench.id, setId: set, 90)
        #expect(!vm.hasChanges)

        vm.name = "Пуш "
        #expect(!vm.hasChanges)

        vm.addSet(exerciseId: Exercise.bench.id)
        #expect(vm.hasChanges)
    }

    @Test func backWithoutChangesExitsImmediately() async {
        let vm = TemplateEditVM.makeEdit(id: 3, service: StubTemplatesCRUDService(allResults: [.success([.push])]))
        await vm.load()

        vm.requestExit()

        #expect(vm.isFinished)
        #expect(!vm.isDiscardAlertPresented)
    }

    @Test func backWithChangesAsksThenDiscardResetsAndExits() async {
        let vm = TemplateEditVM.makeEdit(id: 3, service: StubTemplatesCRUDService(allResults: [.success([.push])]))
        await vm.load()
        vm.name = "Другое"

        vm.requestExit()
        #expect(vm.isDiscardAlertPresented)
        #expect(!vm.isFinished)

        vm.discardChanges()
        #expect(vm.name == "Пуш")
        #expect(!vm.hasChanges)
        #expect(vm.isFinished)
    }

    @Test func createFormWithInputAsksBeforeExit() {
        let vm = TemplateEditVM.makeCreate(service: StubTemplatesCRUDService())
        #expect(!vm.hasChanges)

        vm.addExercise(.bench)
        vm.requestExit()

        #expect(vm.isDiscardAlertPresented)
    }

    // MARK: Удаление

    @Test func deleteInEditModeWarnsRefreshesAndExits() async {
        let service = StubTemplatesCRUDService(
            allResults: [.success([.push]), .success([.push]), .success([])],
            deleteResults: [.success(())]
        )
        let list = TemplatesVM(service: service, warning: {})
        await list.load()
        var warnings = 0
        let vm = TemplateEditVM(
            mode: .edit(templateId: 3),
            service: service,
            exercisesService: StubTemplateExercisesService(),
            onChange: { await list.refresh() },
            success: {},
            warning: { warnings += 1 }
        )
        await vm.load()

        vm.requestDelete()
        #expect(vm.isDeleteAlertPresented)
        await vm.delete()

        #expect(await service.deletedIDs == [3])
        #expect(warnings == 1)
        #expect(vm.isFinished)
        #expect(list.state == .empty)
    }

    @Test func deleteFailureStaysOnScreen() async {
        let service = StubTemplatesCRUDService(allResults: [.success([.push])], deleteResults: [.failure(.network)])
        var warnings = 0
        let vm = TemplateEditVM(
            mode: .edit(templateId: 3),
            service: service,
            exercisesService: StubTemplateExercisesService(),
            success: {},
            warning: { warnings += 1 }
        )
        await vm.load()

        await vm.delete()

        #expect(vm.deleteError == .network)
        #expect(!vm.isFinished)
        #expect(warnings == 0)
        #expect(vm.name == "Пуш")
    }

    @Test func deleteIsUnavailableInCreateMode() async {
        let service = StubTemplatesCRUDService(deleteResults: [.success(())])
        let vm = TemplateEditVM.makeCreate(service: service)

        vm.requestDelete()
        await vm.delete()

        #expect(!vm.isDeleteAlertPresented)
        #expect(await service.deletedIDs.isEmpty)
    }
}

// MARK: - Фикстуры

struct SetValues: Equatable, Sendable, CustomTestStringConvertible {
    let weight: Double?
    let repetitions: Int?
    let rest: Int?

    init(weight: Double?, repetitions: Int?, rest: Int?) {
        self.weight = weight
        self.repetitions = repetitions
        self.rest = rest
    }

    init(_ set: TemplateSetDraft) {
        self.init(weight: set.weight, repetitions: set.repetitions, rest: set.rest)
    }

    var testDescription: String {
        "(\(weight.map { "\($0)" } ?? "nil"), \(repetitions.map { "\($0)" } ?? "nil"), \(rest.map { "\($0)" } ?? "nil"))"
    }
}

private extension TemplateEditVM {
    /// Заполняет подход первого упражнения так, как это делают поля формы; `nil` — поле пустое.
    func fillSet(_ index: Int, weight: Double?, repetitions: Int?, rest: Int?) {
        let exerciseId = exercises[0].exerciseId
        let setId = exercises[0].sets[index].id
        updateWeight(exerciseId: exerciseId, setId: setId, weight)
        updateRepetitions(exerciseId: exerciseId, setId: setId, repetitions)
        updateRest(exerciseId: exerciseId, setId: setId, rest)
    }

    static func makeCreate(service: StubTemplatesCRUDService) -> TemplateEditVM {
        TemplateEditVM(
            mode: .create,
            service: service,
            exercisesService: StubTemplateExercisesService(),
            success: {},
            warning: {}
        )
    }

    static func makeEdit(
        id: Int,
        service: StubTemplatesCRUDService,
        onChange: @escaping @MainActor () async -> Void = {}
    ) -> TemplateEditVM {
        TemplateEditVM(
            mode: .edit(templateId: id),
            service: service,
            exercisesService: StubTemplateExercisesService(),
            onChange: onChange,
            success: {},
            warning: {}
        )
    }
}

private extension TrainingTemplateInput {
    static let legs = TrainingTemplateInput(name: "Ноги", details: [
        TemplateExercise(exerciseId: 10, sets: [
            ExerciseSet(approachNumber: 1, weight: 60.5, repetitions: 10, rest: 90),
            ExerciseSet(approachNumber: 2, weight: 70, repetitions: 8, rest: 120)
        ])
    ])
}

private extension TrainingTemplate {
    static let push = TrainingTemplate(id: 3, name: "Пуш", userId: 1, details: [
        TemplateExercise(exerciseId: Exercise.bench.id, sets: [
            ExerciseSet(approachNumber: 2, weight: 70, repetitions: 8, rest: 120),
            ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90)
        ]),
        TemplateExercise(exerciseId: Exercise.squat.id, sets: [
            ExerciseSet(approachNumber: 1, weight: 100, repetitions: 5, rest: 180)
        ])
    ])

    static let legsTemplate = TrainingTemplate(id: 4, name: "Ноги", userId: 1, details: [
        TemplateExercise(exerciseId: Exercise.squat.id, sets: [
            ExerciseSet(approachNumber: 1, weight: 100, repetitions: 5, rest: 180)
        ])
    ])
}

private extension Exercise {
    static let bench = Exercise(
        id: 10, name: "Жим лёжа", createdBy: 1, typeOfExerciseId: 1, muscleGroupInExercise: [], isGlobal: true
    )
    static let squat = Exercise(
        id: 20, name: "Присед", createdBy: 1, typeOfExerciseId: 1, muscleGroupInExercise: [], isGlobal: true
    )
}

// MARK: - Заглушки

private actor StubTemplatesCRUDService: TemplatesService {
    struct Update: Equatable {
        let id: Int
        let input: TrainingTemplateInput
    }

    private var allResults: [Result<[TrainingTemplate], AppError>]
    private var createResults: [Result<TrainingTemplate, AppError>]
    private var updateResults: [Result<TrainingTemplate, AppError>]
    private var deleteResults: [Result<Void, AppError>]
    private(set) var allCalls = 0
    private(set) var created: [TrainingTemplateInput] = []
    private(set) var updated: [Update] = []
    private(set) var deletedIDs: [Int] = []

    init(
        allResults: [Result<[TrainingTemplate], AppError>] = [],
        createResults: [Result<TrainingTemplate, AppError>] = [],
        updateResults: [Result<TrainingTemplate, AppError>] = [],
        deleteResults: [Result<Void, AppError>] = []
    ) {
        self.allResults = allResults
        self.createResults = createResults
        self.updateResults = updateResults
        self.deleteResults = deleteResults
    }

    func list() async throws -> [TrainingTemplateSummary] {
        try await all().map { TrainingTemplateSummary(id: $0.id, name: $0.name) }
    }

    func all() async throws -> [TrainingTemplate] {
        allCalls += 1
        guard !allResults.isEmpty else { throw AppError.unknown }
        return try allResults.removeFirst().get()
    }

    func create(_ input: TrainingTemplateInput) async throws -> TrainingTemplate {
        created.append(input)
        guard !createResults.isEmpty else { throw AppError.unknown }
        return try createResults.removeFirst().get()
    }

    func update(id: Int, _ input: TrainingTemplateInput) async throws -> TrainingTemplate {
        updated.append(Update(id: id, input: input))
        guard !updateResults.isEmpty else { throw AppError.unknown }
        return try updateResults.removeFirst().get()
    }

    func delete(id: Int) async throws {
        guard !deleteResults.isEmpty else { throw AppError.unknown }
        try deleteResults.removeFirst().get()
        deletedIDs.append(id)
    }
}

// MARK: - TemplateExercisePickerVM: фильтр по группам мышц и поиск

@MainActor
struct TemplateExercisePickerFilterTests {
    private func loadedVM(
        catalog: (any ExerciseCatalogService)? = StubTemplateCatalogService()
    ) async -> TemplateExercisePickerVM {
        let vm = TemplateExercisePickerVM(
            service: StubTemplateExercisesService(exercises: [.pickerBench, .pickerSquat, .pickerDips]),
            catalogService: catalog,
            locale: Locale(identifier: "ru_RU")
        )
        await vm.load()
        return vm
    }

    @Test func groupsComeFromCatalogSorted() async {
        let vm = await loadedVM()
        #expect(vm.muscleGroups.map(\.name) == ["Грудь", "Ноги", "Спина", "Трицепс"])
        #expect(vm.filterGroups == vm.muscleGroups)
    }

    @Test func selectGroupFiltersAndResetRestoresAll() async {
        let vm = await loadedVM()

        vm.selectedMuscleGroupId = 4
        #expect(vm.filteredExercises.map(\.id) == [10, 30])

        vm.selectedMuscleGroupId = nil
        #expect(vm.filteredExercises.map(\.id) == [10, 30, 20])
    }

    @Test func searchAndFilterCombine() async {
        let vm = await loadedVM()
        vm.selectedMuscleGroupId = 4
        vm.searchText = "ОТЖИМ"
        #expect(vm.filteredExercises.map(\.id) == [30])

        // Группа из справочника без упражнений — «ничего не найдено», а не empty state.
        vm.selectedMuscleGroupId = 3
        vm.searchText = ""
        #expect(vm.isNothingFound)
        #expect(vm.state != .empty)
    }

    @Test func resetFiltersClearsSearchAndGroup() async {
        let vm = await loadedVM()
        vm.selectedMuscleGroupId = 2
        vm.searchText = "жим"
        #expect(vm.isNothingFound)

        vm.resetFilters()

        #expect(vm.searchText.isEmpty)
        #expect(vm.selectedMuscleGroupId == nil)
        #expect(vm.filteredExercises.count == 3)
    }

    @Test func catalogFailureBuildsGroupsFromExercises() async {
        let vm = await loadedVM(catalog: StubTemplateCatalogService(failure: .network))
        #expect(vm.state == .loaded([.pickerBench, .pickerDips, .pickerSquat]))
        #expect(vm.filterGroups.map(\.name) == ["Грудь", "Ноги", "Трицепс"])
    }

    @Test func missingCatalogBuildsGroupsFromExercises() async {
        let vm = await loadedVM(catalog: nil)
        #expect(vm.filterGroups.map(\.name) == ["Грудь", "Ноги", "Трицепс"])
    }
}

private struct StubTemplateCatalogService: ExerciseCatalogService {
    var failure: AppError?

    func exerciseTypes() async throws -> [ExerciseType] { [] }

    func muscleGroups() async throws -> [MuscleGroup] {
        if let failure { throw failure }
        return [
            MuscleGroup(id: 4, name: "Трицепс"), MuscleGroup(id: 3, name: "Спина"),
            MuscleGroup(id: 1, name: "Грудь"), MuscleGroup(id: 2, name: "Ноги")
        ]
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

private struct StubTemplateExercisesService: ExercisesService {
    var exercises: [Exercise] = [.bench, .squat]

    func list() async throws -> [Exercise] { exercises }
    func create(_ input: ExerciseInput) async throws -> Exercise { throw AppError.unknown }
    func update(_ exercise: Exercise) async throws -> Exercise { throw AppError.unknown }
    func delete(id: Int) async throws { throw AppError.unknown }
}

private final class TemplatesRequestRecorder: @unchecked Sendable {
    struct Recorded {
        let method: String?
        let path: String?
        let body: Data?
    }

    private let lock = NSLock()
    private var storage: [Recorded] = []

    var requests: [Recorded] { lock.withLock { storage } }

    func record(_ request: URLRequest) {
        let recorded = Recorded(
            method: request.httpMethod,
            // `URL.path` отрезает завершающий `/`, а именно его и нужно проверить (иначе FastAPI ответит 307).
            path: request.url?.path(percentEncoded: false),
            body: TemplatesCRUDStubURLProtocol.body(of: request)
        )
        lock.withLock { storage.append(recorded) }
    }
}

/// Сетевая заглушка: проверяем live-сервис целиком — путь, метод, тело, декодинг, маппинг ошибок.
private final class TemplatesCRUDStubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, String)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: Handler?

    static func setHandler(_ newHandler: @escaping Handler) {
        lock.withLock { handler = newHandler }
    }

    static func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [TemplatesCRUDStubURLProtocol.self]
        return APIClient(
            config: AppConfig(baseURL: URL(string: "http://test.local:8000")!),
            session: URLSession(configuration: configuration),
            tokenStorage: TemplatesCRUDTokenStorage()
        )
    }

    /// URLSession передаёт тело в URLProtocol как поток, а не как `httpBody`.
    static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            guard read > 0 else { break }
            data.append(buffer, count: read)
        }
        return data.isEmpty ? nil : data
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

private struct TemplatesCRUDTokenStorage: TokenStoring {
    func accessToken() async -> String? { "access" }
    func refreshToken() async -> String? { nil }
    func save(_ tokens: AuthTokens) async throws {}
    func login() async -> String? { nil }
    func saveLogin(_ login: String?) async throws {}
    func clear() async throws {}
}
