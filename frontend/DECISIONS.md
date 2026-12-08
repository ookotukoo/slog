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

## 2026-11-30 — Task 3

- `SlogApp.swift` перенесён в `App/` (точка входа). В `AGENTS.md` §2
  карта репозитория исправлена — `SlogApp.swift` внутри `App/`, а не в корне
  исходников.
- Все `xcodebuild`-команды запускать из `frontend/Slog/` (там лежит
  `Slog.xcodeproj`). Из корня проекта `Slog/` или выше — не работает.
- `logout()` на клиенте = очистка Keychain. Отдельной ручки `/logout/`
  в контракте нет.
- Регистрация — двухшаговый онбординг (`RegisterFlow`): учётка → профиль.
  Признак незаконченной регистрации — `AuthSession.needsProfileSetup`,
  выводится из `GET /user/` → 404. Нигде не сохраняется (пересчитывается
  при каждом запуске).
- `signUpCredentials` = POST /signup/user_credentials/ + POST /signin/
  (ручка создания учётки токен не возвращает).
- `needsProfileSetup = true` при 404 — токены НЕ удаляются.
- Подтверждение пароля в контракте отсутствует — это чисто клиентская
  проверка от опечатки.
- UI-тест-таргет `SlogUITests` — не запускать в схеме Slog
  (Edit Scheme → Test → снять галочку). При `xcodebuild test` они не
  должны выполняться.

## 2026-12-08 — Task 4

- Раскладка табов (5): Календарь (главный), Тренировка, Шаблоны,
  Аналитика, Настройки. У каждого свой NavigationStack.
- Profile — не отдельный таб, а блок в SettingsView. Редактирование
  профиля из этого блока — Task 7 (переставлено).
- Упражнения — доступны из навбара «Шаблонов» (иконка `dumbbell`).
- Внутри «Аналитики» — три подэкрана: «Графики прогресса»,
  «Нагрузка по мышцам» (Heatmap), «Светофор нагрузки».
- Тема — только системные цвета. Dark mode — приоритет проверки.
- `AuthSession` пока не хранит логин. Добавим в Task 7 (Profile):
  `AuthSession.login` + Keychain (рядом с токенами).
- **Пересмотрен порядок задач** (было 5–13, стало 5–15):
  5 — Calendar, 6 — Day Detail, 7 — Profile, 8 — Exercises,
  9 — Training (свободная), 10 — Training (по шаблону),
  11 — Templates, 12 — Analytics, 13 — Heatmap, 14 — Traffic Light,
  15 — Draft. Причина: главный экран должен ожить первым.

## 2026-12-08 — Task 5

- APIClient инжектится через `@Environment(\.apiClient)`. Environment
  создаётся в `SlogApp` (`.authenticated`-ветка) из `session.apiClient`.
  Все фичи читают client из environment, никогда не создают свой.
- Один APIClient на всё приложение = один AuthRefresher = корректный
  signOut при провале refresh.
- `AuthSession.apiClient` — `APIClient?` (опциональный). В продакшене
  всегда заполнен, в тестах может быть nil.
- Календарь: `GET /calendar/?date_from=YYYY-MM-DD&date_to=YYYY-MM-DD`,
  границы включительные, запрос за 42 дня (видимая сетка + края).
  Кэш загруженных месяцев в VM. Pull-to-refresh всегда идёт в сеть.
- `MonthGrid` живёт в `Features/Calendar/`, не в `Core/UI/` — пока
  не используется другими фичами.
- Ручная проверка Task 5: точки на датах с тренировками видны,
  переключение месяцев работает, тёмная тема корректна.