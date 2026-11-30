# Decisions Log

Журнал решений, принятых вне кода. Читать в начале каждой сессии.
Формат: дата, задача, решение.

## 2026-11-30 — Task 1

- `IPHONEOS_DEPLOYMENT_TARGET` установлен в **17.0** во всех таргетах
  (было 26.1 по умолчанию Xcode 26).
- `SWIFT_DEFAULT_ACTOR_ISOLATION` изменён на **nonisolated** во всех таргетах
  (было MainActor). Причина: Codable-модели будут декодироваться с фонового
  потока в `APIClient`. Если увидишь redundant `nonisolated` на типах —
  можно снять, но не обязательно.
- Расчётные поля (`total_weight`, `session_load`, и т.д.) — фронт считает
  локально для UX, отправляет в теле (бэк пересчитывает), после ответа
  показывает серверные значения.
- `sRPE` — вводит пользователь, отправляется как есть.
- Все сетевые типы (`APIClient`, `AuthRefresher`, `KeychainStore`,
  `TokenStorage`) — `actor` или явный `nonisolated`.
- `Core/Networking/HTTPTransport.swift` — отдельный слой поверх URLSession
  для тестирования через `URLProtocol`. Не объединять обратно в `APIClient`.

## 2026-11-30 — Task 2 (закрытие)

- `CalendarInSchema` и `CalendarOutSchema` различаются: Out = In + `id`,
  `user_id`, `date`, `session_load`. Поэтому две модели:
  `TrainingInput` (отправка) и `Training` (полный ответ).
- Поле `date` в `CalendarInSchema` **отсутствует** — оно передаётся в URL
  `POST /calendar/{date}/`. В `TrainingInput` поля `date` нет, это правильно.
- Расчётные поля в `TrainingInput` — опциональные (`Double?`, `Int?`).
  Если nil — не отправляются. В `Training` — обязательные (сервер всегда
  возвращает).
- `RefreshEndpoint.Response` и `RefreshEndpoint.Body` удалены.
  Везде используется `Token` и `RefreshTokenInput` соответственно.
- UI-тест-таргет `SlogUITests` не используем, в схеме `Slog` не участвует.
- Маппинг Swift-моделей к Pydantic-схемам (для будущих сессий, чтобы
  агент не искал `CalendarInSchema` в Swift-коде):
  
  | Swift | Backend |
  |---|---|
  | `Token` | `Token` |
  | `RefreshTokenInput` | `RefreshTokenInSchema` |
  | `UserCredentialsInput` | `UserCredentialsInSchema` |
  | `UserCredentials` | `UserCredentialsOutSchema` |
  | `UserProfileInput` | `UsersInSchema` |
  | `UserProfile` | `UsersSchema` |
  | `ExerciseType` / `ExerciseTypeInput` | `TypeOfExercises*` |
  | `MuscleGroup` / `MuscleGroupInput` | `MuscleGroup*` |
  | `MuscleGroupCoefficient` | `MuscleGroupCoefSchema` |
  | `Exercise` / `ExerciseInput` | `Exercises*` |
  | `ExerciseSet` | `ExerciseDetails` |
  | `TemplateExercise` | `ExerciseTemplateSchema` |
  | `TrainingTemplate` / `TrainingTemplateInput` | `TrainingTemplate*` |
  | `TrainingTemplateSummary` | `TrainingTemplateAllNameSchema` |
  | `TrainingExercise` | `ExerciseTemplateSchemaForCalendar` |
  | `Training` / `TrainingInput` | `CalendarOutSchema` / `CalendarInSchema` |
  | `TrainingWithProgress` | `CalendarOutWithProgressSchema` |
  | `E1RMRecord` | `E1RMSchema` |

- `UserProfile.age` в Swift называется `birthDate` (в JSON ключ остаётся `age`).
  Это дата рождения, не число.
- `last_name` при encode всегда отправляется явно (как `null`, если пусто) —
  `PUT /user/` полностью заменяет профиль.
- Микросекунды в `created_at` теряются при re-encode (Date хранит только
  миллисекунды). Не критично — клиент `created_at` только читает.