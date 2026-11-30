import Foundation
import Testing
@testable import Slog

struct ModelsTests {

    // MARK: - Helpers

    /// decode → encode через общие кодеры и сравнение с ожидаемым JSON как с деревом объектов
    /// (порядок ключей и форматирование не важны).
    @discardableResult
    private func roundTrip<T: Codable & Equatable>(
        _ type: T.Type,
        _ json: String,
        expected expectedJSON: String? = nil
    ) throws -> T {
        let model = try JSONCoding.makeDecoder().decode(T.self, from: Data(json.utf8))
        let encoded = try JSONCoding.makeEncoder().encode(model)
        let actual = try JSONSerialization.jsonObject(with: encoded, options: .fragmentsAllowed) as AnyObject
        let expected = try JSONSerialization.jsonObject(
            with: Data((expectedJSON ?? json).utf8),
            options: .fragmentsAllowed
        ) as AnyObject
        #expect(actual.isEqual(expected), "encoded: \(String(decoding: encoded, as: UTF8.self))")
        // Повторный decode закодированного должен дать ту же модель.
        #expect(try JSONCoding.makeDecoder().decode(T.self, from: encoded) == model)
        return model
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day).date!
    }

    private static let setsJSON = """
    [
      {"approach_number": 1, "weight": 60, "repetitions": 10, "rest": 90},
      {"approach_number": 2, "weight": 62.5, "repetitions": 8, "rest": 120}
    ]
    """

    private static let trainingJSON = """
    {
      "id": 41, "user_id": 7, "date": "2025-01-31", "sRPE": 7, "time": 3600,
      "total_weight": 1100, "max_weight": 62.5, "total_reps": 18, "sets_count": 2,
      "session_load": 420,
      "training_details": [
        {"exercise_id": 12, "sets": \(setsJSON),
         "total_weight_exercise": 1100, "max_weight_exercise": 62.5,
         "total_reps_exercise": 18, "sets_count_exercise": 2}
      ],
      "comment": "Лёгкий день"
    }
    """

    // MARK: - Auth

    @Test func token() throws {
        let token = try roundTrip(Token.self, """
        {"access_token": "access.jwt", "refresh_token": "refresh.jwt", "token_type": "bearer"}
        """)
        #expect(token == Token(accessToken: "access.jwt", refreshToken: "refresh.jwt", tokenType: "bearer"))
    }

    @Test func refreshTokenInput() throws {
        let input = try roundTrip(RefreshTokenInput.self, #"{"refresh_token": "refresh.jwt"}"#)
        #expect(input.refreshToken == "refresh.jwt")
    }

    @Test func userCredentialsInput() throws {
        let input = try roundTrip(UserCredentialsInput.self, #"{"login": "user@example.com", "password": "secret"}"#)
        #expect(input == UserCredentialsInput(login: "user@example.com", password: "secret"))
    }

    @Test func userCredentials() throws {
        // DateFormatter хранит только миллисекунды — микросекунды сервера при encode обнуляются.
        let credentials = try roundTrip(
            UserCredentials.self,
            #"{"login": "user@example.com", "created_at": "2025-01-31T12:34:56.123456"}"#,
            expected: #"{"login": "user@example.com", "created_at": "2025-01-31T12:34:56.123000"}"#
        )
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: credentials.createdAt
        )
        #expect(components == DateComponents(year: 2025, month: 1, day: 31, hour: 12, minute: 34, second: 56))
    }

    @Test func dateFallsBackToISO8601WithoutFractionalSeconds() throws {
        let withZone = try JSONCoding.makeDecoder().decode(UserCredentials.self, from: Data("""
        {"login": "a@b.c", "created_at": "2025-01-31T12:34:56Z"}
        """.utf8))
        #expect(withZone.createdAt == Date(timeIntervalSince1970: 1_738_326_896))

        let withFraction = try JSONCoding.makeDecoder().decode(UserCredentials.self, from: Data("""
        {"login": "a@b.c", "created_at": "2025-01-31T12:34:56.500Z"}
        """.utf8))
        #expect(withFraction.createdAt == Date(timeIntervalSince1970: 1_738_326_896.5))
    }

    @Test func invalidDateFailsDecoding() {
        #expect(throws: DecodingError.self) {
            try JSONCoding.makeDecoder().decode(UserCredentials.self, from: Data("""
            {"login": "a@b.c", "created_at": "31.01.2025"}
            """.utf8))
        }
    }

    // MARK: - Profile

    @Test func userProfileInput() throws {
        let input = try roundTrip(UserProfileInput.self, """
        {"name": "Алексей", "last_name": null, "weight": 82, "height": 180,
         "age": "1995-04-12", "gender": "M"}
        """)
        #expect(input == UserProfileInput(
            name: "Алексей", lastName: nil, weight: 82, height: 180, birthDate: day(1995, 4, 12), gender: .male
        ))
    }

    @Test func userProfile() throws {
        let profile = try roundTrip(UserProfile.self, """
        {"id": 7, "name": "Мария", "last_name": "Иванова", "weight": 60, "height": 168,
         "age": "1998-11-03", "gender": "F"}
        """)
        #expect(profile == UserProfile(
            id: 7, name: "Мария", lastName: "Иванова", weight: 60, height: 168,
            birthDate: day(1998, 11, 3), gender: .female
        ))
    }

    @Test func userProfileWithoutLastNameKeyEncodesNull() throws {
        try roundTrip(
            UserProfile.self,
            #"{"id": 7, "name": "Мария", "weight": 60, "height": 168, "age": "1998-11-03", "gender": "F"}"#,
            expected: """
            {"id": 7, "name": "Мария", "last_name": null, "weight": 60, "height": 168,
             "age": "1998-11-03", "gender": "F"}
            """
        )
    }

    @Test func genderUnknownFallback() throws {
        let profile = try roundTrip(UserProfile.self, """
        {"id": 7, "name": "Алекс", "last_name": null, "weight": 70, "height": 175,
         "age": "2000-01-01", "gender": "X"}
        """)
        #expect(profile.gender == .unknown("X"))

        let input = try roundTrip(UserProfileInput.self, """
        {"name": "Алекс", "last_name": null, "weight": 70, "height": 175,
         "age": "2000-01-01", "gender": "other"}
        """)
        #expect(input.gender == .unknown("other"))
        #expect(Gender(rawValue: "M") == .male)
        #expect(Gender.unknown("X").rawValue == "X")
    }

    // MARK: - Catalog

    @Test func exerciseTypeInput() throws {
        let input = try roundTrip(ExerciseTypeInput.self, #"{"name": "Базовое"}"#)
        #expect(input.name == "Базовое")
    }

    @Test func exerciseType() throws {
        let type = try roundTrip(ExerciseType.self, #"{"id": 2, "name": "Изолирующее"}"#)
        #expect(type == ExerciseType(id: 2, name: "Изолирующее"))
    }

    @Test func muscleGroupInput() throws {
        let input = try roundTrip(MuscleGroupInput.self, #"{"name": "Грудь"}"#)
        #expect(input.name == "Грудь")
    }

    @Test func muscleGroup() throws {
        let group = try roundTrip(MuscleGroup.self, #"{"id": 1, "name": "Грудь"}"#)
        #expect(group == MuscleGroup(id: 1, name: "Грудь"))
    }

    @Test func muscleGroupCoefficientHeatmap() throws {
        let heatmap = try roundTrip([MuscleGroupCoefficient].self, """
        [{"id": 1, "name": "Грудь", "coefficient": 12.5},
         {"id": 5, "name": "Трицепс", "coefficient": 3}]
        """)
        #expect(heatmap == [
            MuscleGroupCoefficient(id: 1, name: "Грудь", coefficient: 12.5),
            MuscleGroupCoefficient(id: 5, name: "Трицепс", coefficient: 3)
        ])
    }

    // MARK: - Exercises

    @Test func exerciseInput() throws {
        let input = try roundTrip(ExerciseInput.self, """
        {"name": "Жим лёжа", "type_of_exercise_id": 1,
         "muscle_group_in_exercise": [
           {"id": 1, "name": "Грудь", "coefficient": 1.0},
           {"id": 5, "name": "Трицепс", "coefficient": 0.5}
         ]}
        """)
        #expect(input.typeOfExerciseId == 1)
        #expect(input.muscleGroupInExercise.map(\.coefficient) == [1.0, 0.5])
    }

    @Test func exercise() throws {
        let exercise = try roundTrip(Exercise.self, """
        {"id": 12, "name": "Жим лёжа", "created_by": 7, "type_of_exercise_id": 1,
         "muscle_group_in_exercise": [
           {"id": 1, "name": "Грудь", "coefficient": 1.0},
           {"id": 5, "name": "Трицепс", "coefficient": 0.5}
         ],
         "is_global": true}
        """)
        #expect(exercise == Exercise(
            id: 12, name: "Жим лёжа", createdBy: 7, typeOfExerciseId: 1,
            muscleGroupInExercise: [
                MuscleGroupCoefficient(id: 1, name: "Грудь", coefficient: 1.0),
                MuscleGroupCoefficient(id: 5, name: "Трицепс", coefficient: 0.5)
            ],
            isGlobal: true
        ))
    }

    // MARK: - Sets & Templates

    @Test func exerciseSet() throws {
        let sets = try roundTrip([ExerciseSet].self, Self.setsJSON)
        #expect(sets == [
            ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90),
            ExerciseSet(approachNumber: 2, weight: 62.5, repetitions: 8, rest: 120)
        ])
    }

    @Test(arguments: [
        ("60", 60.0, "60"),
        ("60.0", 60.0, "60"),
        ("2.5", 2.5, "2.5"),
        ("0", 0.0, "0"),
        ("81.25", 81.25, "81.25"),
        ("102.75", 102.75, "102.75")
    ])
    func exerciseSetWeightNumbers(raw: String, value: Double, encoded: String) throws {
        let json = #"{"approach_number": 1, "weight": \#(raw), "repetitions": 5, "rest": 60}"#
        let set = try JSONCoding.makeDecoder().decode(ExerciseSet.self, from: Data(json.utf8))
        #expect(set.weight == value)
        let output = String(decoding: try JSONCoding.makeEncoder().encode(set), as: UTF8.self)
        #expect(output.contains(#""weight":\#(encoded),"#) || output.contains(#""weight":\#(encoded)}"#))
    }

    @Test func templateExercise() throws {
        let exercise = try roundTrip(TemplateExercise.self, #"{"exercise_id": 12, "sets": \#(Self.setsJSON)}"#)
        #expect(exercise.exerciseId == 12)
        #expect(exercise.sets.count == 2)
    }

    @Test func trainingTemplateInput() throws {
        let input = try roundTrip(TrainingTemplateInput.self, """
        {"name": "Грудь + трицепс", "details": [{"exercise_id": 12, "sets": \(Self.setsJSON)}]}
        """)
        #expect(input.details.first?.sets.last?.weight == 62.5)
    }

    @Test func trainingTemplate() throws {
        let template = try roundTrip(TrainingTemplate.self, """
        {"id": 3, "name": "Грудь + трицепс", "user_id": 7,
         "details": [
           {"exercise_id": 12, "sets": \(Self.setsJSON)},
           {"exercise_id": 15, "sets": [{"approach_number": 1, "weight": 0, "repetitions": 15, "rest": 60}]}
         ]}
        """)
        #expect(template.userId == 7)
        #expect(template.details.map(\.exerciseId) == [12, 15])
        #expect(template.details[1].sets[0].weight == 0)
    }

    @Test func trainingTemplateSummary() throws {
        let list = try roundTrip([TrainingTemplateSummary].self, #"[{"id": 3, "name": "Грудь + трицепс"}]"#)
        #expect(list == [TrainingTemplateSummary(id: 3, name: "Грудь + трицепс")])
    }

    // MARK: - Calendar

    @Test func trainingExerciseFromResponse() throws {
        let exercise = try roundTrip(TrainingExercise.self, """
        {"exercise_id": 12, "sets": \(Self.setsJSON),
         "total_weight_exercise": 1100, "max_weight_exercise": 62.5,
         "total_reps_exercise": 18, "sets_count_exercise": 2}
        """)
        #expect(exercise.totalWeightExercise == 1100)
        #expect(exercise.maxWeightExercise == 62.5)
        #expect(exercise.totalRepsExercise == 18)
        #expect(exercise.setsCountExercise == 2)
    }

    @Test func trainingExerciseRequestOmitsCalculatedFields() throws {
        let exercise = try roundTrip(TrainingExercise.self, #"{"exercise_id": 12, "sets": \#(Self.setsJSON)}"#)
        #expect(exercise.totalWeightExercise == nil)
        #expect(exercise.setsCountExercise == nil)
    }

    @Test func trainingInput() throws {
        let input = try roundTrip(TrainingInput.self, """
        {"sRPE": 7, "time": 3600,
         "training_details": [{"exercise_id": 12, "sets": \(Self.setsJSON)}],
         "comment": ""}
        """)
        #expect(input.sRPE == 7)
        #expect(input.time == 3600)
        #expect(input.totalWeight == nil)
    }

    @Test func trainingInputWithLocalCalculatedFields() throws {
        let input = TrainingInput(
            sRPE: 8, time: 2700, totalWeight: 1100, maxWeight: 62.5, totalReps: 18, setsCount: 2,
            trainingDetails: [TrainingExercise(exerciseId: 12, sets: [
                ExerciseSet(approachNumber: 1, weight: 60, repetitions: 10, rest: 90)
            ])],
            comment: "Тяжело"
        )
        let encoded = try JSONCoding.makeEncoder().encode(input)
        let object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        // Бэкенд ждёт ключ `sRPE` как есть, а не `s_r_p_e`.
        #expect(object["sRPE"] as? Int == 8)
        #expect(object["total_weight"] as? Double == 1100)
        #expect(object["max_weight"] as? Double == 62.5)
        #expect(object["sets_count"] as? Int == 2)
        #expect(try JSONCoding.makeDecoder().decode(TrainingInput.self, from: encoded) == input)
    }

    @Test func training() throws {
        let training = try roundTrip(Training.self, Self.trainingJSON)
        #expect(training.date == day(2025, 1, 31))
        #expect(training.sRPE == 7)
        #expect(training.sessionLoad == 420)
        #expect(training.totalWeight == 1100)
        #expect(training.maxWeight == 62.5)
        #expect(training.trainingDetails.first?.totalRepsExercise == 18)
        #expect(training.comment == "Лёгкий день")
    }

    @Test func trainingWithProgress() throws {
        let body = Self.trainingJSON.trimmingCharacters(in: .whitespacesAndNewlines).dropLast()
        let json = body + """
        , "progress": [
            {"id": 90, "date": "2025-01-31", "user_id": 7, "exercise_id": 12, "e1rm_daily": 2.08}
          ]
        }
        """
        let result = try roundTrip(TrainingWithProgress.self, String(json))
        #expect(result.id == 41)
        #expect(result.training == (try JSONCoding.makeDecoder().decode(Training.self, from: Data(Self.trainingJSON.utf8))))
        #expect(result.progress == [
            E1RMRecord(id: 90, date: day(2025, 1, 31), userId: 7, exerciseId: 12, e1rmDaily: 2.08)
        ])
    }

    @Test func trainingWithEmptyProgress() throws {
        let body = Self.trainingJSON.trimmingCharacters(in: .whitespacesAndNewlines).dropLast()
        let result = try roundTrip(TrainingWithProgress.self, String(body + #", "progress": []}"#))
        #expect(result.progress.isEmpty)
    }

    // MARK: - Analytics

    @Test func e1rmHistory() throws {
        let history = try roundTrip([E1RMRecord].self, """
        [{"id": 88, "date": "2025-01-24", "user_id": 7, "exercise_id": 12, "e1rm_daily": 80},
         {"id": 90, "date": "2025-01-31", "user_id": 7, "exercise_id": 12, "e1rm_daily": 82.08}]
        """)
        #expect(history.map(\.e1rmDaily) == [80, 82.08])
        #expect(history.map(\.date) == [day(2025, 1, 24), day(2025, 1, 31)])
    }
}
