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

## 2026-12-08 — Task 6

- Эндпоинты DayDetail:
  - `GET /calendar/{date}/` — тренировки за конкретный день (точнее, чем
    `GET /calendar/?date_from=date_to=`).
  - `DELETE /calendar/{date}/{id}` — удаление, путь **без** завершающего
    `/` (как в контракте).
  - `GET /exercise/all/` — для названий упражнений на экране тренировки.
    Если не ответил — fallback на «Упражнение Nid», экран не падает.
- 404 на `GET /calendar/{date}/` = «тренировок нет», показывается как
  пустой список (не как ошибка). Отдельной ручки «у меня вообще нет
  тренировок» в контракте нет.
- `DayTitleFormatter` — русская локаль, формат «d MMMM y, EEEE»
  (например, «8 декабря 2026, вторник»). Никакого хардкода дней недели.
- В `Training` **нет поля времени начала** — только длительность `time`
  в секундах. На карточке показываем длительность («1 ч»), не время
  старта.
- После удаления тренировки точка в календаре обновляется через
  `CalendarVM.refreshCurrentMonth()` в `.onAppear`/`.task` при возврате
  с DayDetail. Не NotificationCenter, не делегаты — просто тихий refresh
  текущего месяца (без loading-состояния, без мигания).
- `TrainingDetailView`: «Редактировать» — заглушка (настоящее
  редактирование в Task 10), «Удалить» — работает, с `.alert` подтверждением
  и `HapticEngine.warning()`.

## 2026-12-09 — Task 7 (Profile)

- Логин хранится в Keychain под ключом `auth.login`, отдельно от токенов.
  Реализация через расширение протокола `TokenStoring` двумя методами:
  `login() -> String?` и `saveLogin(_ login: String?)` (nil удаляет).
- `clear()` (используется в `signOut` и при провале refresh) удаляет
  и токены, и логин. Логин чистится при любом выходе.
- `signIn` и `signUpCredentials` сохраняют логин в Keychain сразу после
  токенов. Если сохранение логина упало — вход не срывается, пишется
  в лог, до перезапуска логин виден.
- Если пользователь вошёл до Task 7 (логина в Keychain нет) —
  `AuthSession.login` = пустая строка, в шапке логин скрыт. Не угадываем.
- `PUT /user/` — полная замена профиля. Пустая фамилия уходит явным
  `"last_name": null`.
- Вес профиля — `Int` (в контракте целое), поэтому `.numberPad`,
  не `.decimalPad`. Рост — тоже `.numberPad`.
- `AuthSession.replaceCurrentUser(_:)` — новый публичный метод, обновляет
  `currentUser` без повторного GET. Нужен, чтобы шапка в настройках
  обновлялась после сохранения профиля.
- Валидация профиля — переиспользуется `AuthValidator.Profile`
  (правила совпадают с контрактом). Отдельного `ProfileValidator` нет.
- Даты в форме/просмотре профиля — `DateFormatter` с локалью. Тесты
  проверяют компоненты даты (день, месяц в родительном падеже, год),
  а не строку целиком — формат зависит от версии iOS.

## 2026-12-09 — Локаль (фикс Task 7)

- **Корень проблемы:** проект использует `GENERATE_INFOPLIST_FILE = YES`
  без `CFBundleLocalizations`. Xcode неявно ставит
  `CFBundleDevelopmentRegion = en`, и iOS резолвит `Locale.current` =
  английский, даже если телефон на другой локали (приложение «не
  поддерживает» другие языки по манифесту). Схема Xcode и Info.plist
  язык не форсят — проверили командами.
- **Обход до Task Final:** `AppLocale.current = Locale(identifier: "ru_RU")`
  в `Core/Config/AppLocale.swift`. `AppCalendar.current` — та же локаль,
  `firstWeekday` = 2 (понедельник).
- **Затронутые файлы** (все `Locale.current`/`Calendar.current` для UI
  заменены на `AppLocale.current`/`AppCalendar.current`):
  - `Features/Profile/ProfileView.swift`, `ProfileEditView.swift`,
    `ProfileVM.swift`, `ProfileForm.swift` (DatePicker через
    `.environment(\.locale, AppLocale.current)`)
  - `Features/Calendar/DayTitleFormatter.swift`
  - `Features/Calendar/CalendarVM.swift`
  - `Features/Calendar/CalendarView.swift`
  - `Features/Calendar/TrainingFormat.swift`
  - `Features/Calendar/TrainingMetricsView.swift` (NumberFormatter
    → запятая как десятичный разделитель)
  - `Features/Calendar/DayDetailVM.swift` (дефолт параметра init:
    `locale: Locale = AppLocale.current`)
  - `Features/Calendar/DayDetailView.swift` (navigationTitle через
    `.locale(AppLocale.current)`)
  - `Features/Calendar/CalendarDayCell.swift` (accessibility-метка через
    `.locale(AppLocale.current)`)
- **НЕ трогать** `Core/Models/JSONCoding.swift` — там
  `Locale(identifier: "en_US_POSIX")` стоит **правильно**, обязательно
  для стабильного парсинга ISO-8601. Это не влияет на UI-отображение.
- **Сейчас приложение осознанно не реагирует на смену системного языка:**
  UI на русском inline, `AppLocale = ru_RU`. Это консистентно. Настоящая
  мультиязычность — в Task Final:
  1. Миграция inline-строк в `Localizable.xcstrings` (Veai).
  2. `Target → Info → Localizations → + Russian, + English` в Xcode
     (**человек**, не агент — правка pbxproj).
  3. Замена `AppLocale.current` на `Locale.current` (одна строка
     в `AppLocale.swift`).
  4. Плюрализация и тесты на обе локали.
  Сейчас менять `AppLocale.current` на `Locale.current` **нельзя** —
  получим смесь русского UI и системных дат.


## 2026-12-09 — Task 8 (Exercises Catalog)

- PUT /exercise/{id}/ принимает полный Exercise (не ExerciseInput) —
  так в openapi.json. DELETE /exercise/{id}/ отвечает Exercise,
  клиент тело не использует.
- coefficient в MuscleGroupCoefSchema: 0 < k <= 1, поле
  обязательное. Валидация формы — 0 < k <= 1, сообщение «больше 0
  и не больше 1».
- Heatmap (/analytics/musclemap/) использует отдельную схему
  (имя — из openapi.json), coefficient в ней — сумма долей ×
  подходов, без верхней границы. Ограничение <= 1 к ней не
  применяется. Проверено человеком на бэкенде.
- Поиск и фильтр по muscle_group — локальные, без debounce.
  Сортировка по name в русской локали.
- Справочники ExerciseType/MuscleGroup — ExerciseCatalogService
  в Features/Exercises/. При их падении список работает, чипы
  строятся из групп самих упражнений.
- Global-упражнения (is_global) — только просмотр. Попытка
  изменения возвращает русскую ошибку без сетевого запроса.
- Техдолг (не в Task 8):
  * AppError.forbidden для 403 (правка Core/Networking) — до
    Task 11, там появятся чужие шаблоны/тренировки.
  * InlineFieldError — вынести в Core/UI при появлении второго
    потребителя (вероятно Task 9).
  * UI-тесты всё ещё в схеме — Task Final.

## 2026-12-09 — Mini-Task 8.1 (Move exercises services)

- Появился слой Core/Services/. ExercisesService и
  ExerciseCatalogService перенесены из Features/Exercises/
  (мини-задача 8.1). Причина: в Task 9 у них появляется второй
  потребитель — ExercisePickerView в Features/TrainingSession/.
  Сигнатуры сервисов не менялись, поведение прежнее.
- sRPE и комментарий существующей тренировки — редактирование
  в TrainingDetailView в рамках Task 10 (не отдельной
  мини-задачей). При создании — в шите сохранения (Task 9).


## 2026-12-10 — Task 9 (свободная тренировка)

- Эндпоинт: POST /calendar/{date}/, дата в URL (YYYY-MM-DD через
  JSONCoding.string(from:format:.day), как в DayDetailService).
  Тело — TrainingInput без date. Ответ — TrainingWithProgress,
  наружу отдаётся training, progress в Task 9 не показывается.
- Расчётные поля локально: только подходы с reps > 0 идут в
  total_weight, total_reps, sets_count, max_weight. Подход с
  reps = 0 не отправляется (бэкенд не принимает repetitions=0),
  упражнение без таких подходов в training_details не уходит.
  Номера подходов пересчитываются с 1.
- rest: таймер отдыха — галочка → бегущий count-up → тап по
  таймеру → стоп, rest = Int секунд (минимум 1, округление
  0.5 → 1). Подход без запуска таймера → rest = 1.
- time: три случая — >= 10 мин из таймера (max(60, actual)),
  < 10 мин без правки пикера (max(60, actual)), < 10 мин с
  правкой (ЧЧ*3600+ММ*60+СС, валидация >= 60). Пикер ЧЧ:ММ:СС
  (wheel), часы 0–23, минуты/секунды 0–59.
- sRPE: обязателен, wheel 1–10, без предвыбора («—»). Без
  выбора «Сохранить» disabled. comment опционален.
- AppConfig: // MARK: - Тренировки, shortTrainingThresholdMinutes
  = 10, minimumTrainingSeconds = 60.
- Сессия живёт в TrainingHomeVM (на уровне таба), переживает
  переключение табов. Новое упражнение — пустой массив подходов.
- TrainingHomeView — три состояния: start / activeSession /
  saved(Training). activeSession скрывает «Начните тренировку»
  и оставляет одну кнопку «Открыть текущую тренировку».
  saved — карточка «Тренировка сохранена» + две кнопки.
  Карточка сбрасывается при уходе с таба «Тренировка» через
  MainTabView.onChange(of: selection) → TrainingHomeVM.trainingTabDidResign()
  (статическая слабая ссылка на текущую VM, becomeCurrent в
  onAppear). Push в ActiveTrainingView карточку не сбрасывает.
- Удаление: в ActiveTrainingView корзина в навбаре (вместо «+»),
  .alert «Удалить тренировку?» / «Данные будут потеряны»,
  HapticEngine.warning(), очистка сессии, возврат в состояние А.
  Корзина на TrainingHomeView отсутствует.
- Свайпы: кастомный свайп от левого края убран. Кнопка
  «Свернуть» в навбаре. Системный back-свайп на
  ActiveTrainingView не работает (кнопка «Назад» скрыта).
  Свайп на подходах — нативный onDelete в List, оставлен.
  Корзина в карточке упражнения — оставлена.
- NumericStepperField: шаг веса 1.0 (было 2.5), шаг повторений
  1. Обнуление: при фокусе на 0 — поле пустое; при фокусе на
  != 0 — не стирается; пусто при потере фокуса → 0. Без флагов,
  только по значению. Логика вынесена в NumericFieldEditing
  (unit-тестируемо).
- Таймер отдыха: пульсация opacity 1.0 ↔ 0.6, 1.5 с,
  .easeInOut, .repeatForever(autoreverses: true), акцентный
  цвет, не красный, не мигание.
- Клавиатура: панель «Завершить» в safeAreaInset(.bottom),
  скрывается, пока focus != nil (focusedField). «Готово»
  возвращает панель. Альтернатива (кнопка всегда видна +
  ScrollViewReader) — отложена.
- Алерт удаления упражнения: заголовок «Удалить упражнение?»,
  название в message, кнопки «Отмена» / «Удалить» (короткие).
  Алерта удаления подхода нет — системный onDelete без
  подтверждения.
- Техдолг (не в Task 9):
  * parseWeight и MuscleGroupChipsView дублируются в
    TrainingSession и Exercises — вынести в Core/ при третьем
    потребителе или в Task Final.
  * Один активный таймер отдыха (сейчас можно запустить
    несколько параллельно) — рассмотреть после Task 10.
  * AppError.forbidden для 403 — до Task 11.


## 2026-12-11 — Task 10 (шаблоны и редактирование)

- Эндпоинты:
  * POST /calendar/{date}/ — создание (как в Task 9).
  * PUT /calendar/{date}/{id} — обновление, путь без слэша
    в конце. Тело — полная Training (id, user_id, date,
    session_load из исходной; остальное из формы).
    Сигнатура сервиса update(_ training: Training), не
    update(id:date:input:), потому что id и date уже в теле.
  * GET /trainingtemplate/all/ — all(), используется
    пикером шаблонов.
  * GET /user/trainingtemplates/ — list(), оставлен для
    Task 11 (UI в Task 10 не вызывает).
  * get(id:) для шаблона НЕ добавляли — ручки нет, детали
    только из all(). Пикер грузит всё одним запросом.
  * Отдельной ручки «тренировка из шаблона» нет — сессия
    собирается локально из template.details, сохраняется
    обычным create().
- TemplatesService — сразу в Core/Services/, потому что
  в Task 11 будет второй потребитель (управление
  шаблонами).
- Создание из шаблона:
  * В строке пикера только название, без счётчика
    упражнений (сочли излишним).
  * Каждый подход шаблона → отдельный SessionSet с weight
    и repetitions из шаблона. approach_number
    пересчитывается с 1.
  * rest из шаблона НЕ берётся — замеряется таймером
    (сегодня) или вводится полем MM:SS (прошлая дата).
  * Подходы не отмечены, таймер idle.
  * Упражнение без подходов в шаблоне → пустой массив
    подходов.
- Режим редактирования (ActiveTrainingVM):
  * enum Mode { create, edit(trainingId) }, init(editing:)
    загружает упражнения, подходы (вес, reps, rest),
    sRPE, comment, time.
  * rest: таймер только если startTime != nil (сегодня);
    иначе поле MM:SS (0–59/0–59, минимум 1 сек). Новый
    подход копирует rest предыдущего, первый — 1.
  * time: пикер ЧЧ:ММ:СС предзаполнен из training.
  * «Сохранить» disabled если time < 60, sRPE не выбран,
    есть подход с rest < 1, нет ни одного подхода.
  * «Есть изменения» — сравнение по значению всего, что
    уходит на сервер (вес, reps, rest, time, sRPE,
    comment, состав упражнений/подходов).
- TrainingDetailView:
  * Логика в новом Calendar/TrainingDetailVM.swift
    (@Observable @MainActor). DayDetailVM не менялся —
    хватило delete() и refresh().
  * Просмотр: «Редактировать» в правом верхнем углу
    навбара, внизу кнопок нет. sRPE и comment видны,
    если есть.
  * Редактирование: «Назад» (левый верхний) — без
    изменений сразу в просмотр; с изменениями —
    .alert «Отменить изменения?» с «Продолжить
    редактирование» (.cancel, нативная) и «Выйти без
    сохранения» (.destructive). Второй — сброс формы,
    возврат в просмотр, экран не закрывается.
  * «Сохранить» (галочка, правый верхний) → PUT →
    просмотр с данными из ответа сервера,
    HapticEngine.success, тихий refresh дня.
  * «Удалить тренировку» (внизу, красная, только в
    edit) → алерт → DELETE → HapticEngine.warning →
    возврат в DayDetail, refresh.
- DayDetailView: «+» в навбаре во всех состояниях
  кроме loading; «Создать тренировку» в empty state
  работает. Оба открывают TrainingCreateFlow.
- CalendarView: «+» в навбаре (была заглушка «В
  разработке») подключён к тому же TrainingCreateFlow.
  После сохранения — тихий refresh месяца.
- Выбор «Свободная / Из шаблона» — системный .alert
  с тремя кнопками («Свободная тренировка», «Из
  шаблона», «Отмена» .cancel). Кастомный overlay
  (ZStack, затемнение, карточка) удалён как
  ненативный.
- Таймер при создании на сегодня — единое правило для
  всех точек входа (таб, DayDetail, Calendar,
  шаблон): isDateInToday(trainingDate) → startTime =
  Date(). Параметр measuresTime из Task 10 удалён.
  Решение «из DayDetail без таймера» ОТМЕНЕНО.
- Техдолг (не в Task 10):
  * parseWeight / MuscleGroupChipsView → Core/ при
    третьем потребителе.
  * Один активный таймер отдыха — после Task 11.
  * AppError.forbidden — до Task 11 (чужие шаблоны).
  * UI-тесты в схеме — Task Final.


## 2026-12-11 — Мини-задача 11.1 (WeightFormat)

- Новый слой Core/Formatting/. WeightFormat.swift:
  * parseWeight — запятая и точка, nil для пустой
    строки, букв, нескольких разделителей,
    отрицательных; округление до сотых;
  * formatWeight — до сотых, разделитель из
    AppLocale.current, без лишних нулей;
  * roundToHundredths;
  * parseDecimal — добавлен, потому что коэффициент
    (CoefficientFormat) не округляется до сотых и
    может быть отрицательным (отрицательные отсекает
    валидация формы, не парсер). parseWeight построен
    поверх parseDecimal.
- Три копии заменены на вызов WeightFormat, но файлы
  оставлены тонкими обёртками (не удалены), чтобы не
  трогать места вызова в View/VM/Draft:
  * CoefficientFormat (Exercises) → parseDecimal,
    formatWeight;
  * TrainingSessionFormat (TrainingSession) → weight
    методы через WeightFormat, остальные (parseReps,
    clock, weight «.. кг») без изменений;
  * TemplateNumberFormat (Templates) → weight методы
    через WeightFormat, parseInt остался.
- Обёртки можно убрать позже, когда понадобится
  трогать места вызова (не срочно).
- Тесты: SlogTests/WeightFormatTests.swift. Существующие
  тесты в ExercisesTests, TrainingSessionTests,
  TemplatesTests зелёные (поведение не менялось).


## 2026-12-12 — Мини-задача 12.0 (MuscleGroupChipsView в Core/UI)

- MuscleGroupChipsView перенесён через git mv из
  Features/Exercises/ в Core/UI/ (не копия, API не
  менялся). ExercisesView не менялся — модуль один.
- В Features/TrainingSession/ExercisePickerView.swift
  удалена приватная копия PickerMuscleGroupChips
  (построчно совпадала с публичной), используется
  MuscleGroupChipsView(groups:selectedId:) из Core/UI/.
- В TemplateExercisePickerView добавлен фильтр по
  группам мышц (чипы под поиском, selectedMuscleGroupId,
  resetFilters, «Ничего не найдено» → «Сбросить фильтр»).
  Логика продублирована из ExercisePickerVM (без
  импорта из TrainingSession — несколько строк).
- TemplateExercisePickerVM: новый опциональный параметр
  catalogService: (any ExerciseCatalogService)? в init.
  View создаёт LiveExerciseCatalogService из
  @Environment(\.apiClient). Опциональный, потому что
  цепочку TemplatesView → TemplateEditView по условиям
  задачи не трогали. Если nil или справочник упал —
  чипы строятся из групп самих упражнений; если групп
  нет — чипы скрываются.
- Тесты: ExercisePickerFilterTests (3) в
  TrainingSessionTests, TemplateExercisePickerFilterTests
  (6) в TemplatesTests. MuscleGroupChipsTests не
  создавали (чистый View, API не менялся — только
  сборка).
- Пункт техдолга «MuscleGroupChipsView → Core/»
  ЗАКРЫТ.
- Остаётся техдолг: унификация самих пикеров
  (ExercisePickerView в TrainingSession,
  TemplateExercisePickerView в Templates, будущий в
  Analytics) → Core/UI/ — задача 12.1 ПОСЛЕ Task 12,
  если понадобится.

## 2026-12-12 — Мини-задача 12.1 (общий ExercisePicker)

- Общий пикер упражнений — Core/UI/ExercisePicker/
  (ExercisePickerView.swift, ExercisePickerVM.swift,
  перенесены через git mv из TrainingSession).
- API: ExercisePickerView(title: String,
  excludedExerciseIds: Set<Int>, onSelect: (Exercise) -> Void).
  excludedExerciseIds БЕЗ дефолта — обязательный. Упражнения
  из Set остаются в списке, но с галочкой и неактивны.
  Пикер закрывается сам после onSelect.
- Сервисы (LiveExercisesService, LiveExerciseCatalogService)
  создаются внутри пикера через @Environment(\.apiClient).
  Снаружи не передаются. Fallback при падении справочника
  групп — чипы из групп самих упражнений (как в 12.0).
- Тип упражнения в пикере НЕ показываем, справочник типов
  (/typeofexercise/all/) не грузим — UI не менялся
  относительно старых пикеров.
- Удалено: Features/Templates/TemplateExercisePickerView.swift,
  TemplateExercisePickerVM.swift (вместе с catalogService,
  который приходил снаружи). Features/TrainingSession/
  ExercisePickerView.swift, ExercisePickerVM.swift —
  перенесены в Core/UI/.
- Вызовы обновлены:
  * ActiveTrainingView: excludedExerciseIds — упражнения
    текущей тренировки. Убран @Environment(\.apiClient)
    (стал не нужен).
  * TemplateEditView: excludedExerciseIds — упражнения
    шаблона. Из TemplateEditContentView убран неиспользуемый
    exercisesService; в TemplateEditView он по-прежнему
    нужен TemplateEditVM.
  * Features/Calendar/TrainingDetailView.swift —
    минимальная правка (только вызов пикера +
    удаление @Environment(\.apiClient) в TrainingEditForm,
    который стал не нужен и давал бы warning). Остальное
    в Calendar не менялось.
- Дубликаты: уже добавленные упражнения неактивны в
  пикере, addExercise в обоих VM дополнительно отбрасывает
  дубликаты.
- Тесты: ExercisePickerTests (11), SessionExercisePickerTests
  (2, заменили ExercisePickerFilterTests), 
  TemplateExercisePickerTests (3, заменили
  TemplateExercisePickerFilterTests).
- Пункт техдолга «унификация пикеров» ЗАКРЫТ. Analytics
  (Task 12) будет использовать общий ExercisePickerView
  с excludedExerciseIds: [].

## 2026-12-13 — Task 12 (Analytics)

- Эндпоинты: GET /analytics/e1rm/?exercise_id=&date_from=&date_to=
  → [E1RMSchema]; GET /analytics/session_load/?date_from=&date_to=
  → [CalendarSessionLoad] (одна запись на день, сумма AU,
  ASC, границы включительно). Клиент не агрегирует, не
  сортирует, не заполняет пропуски нулями.
- Период — 28 дней (AppConfig.analyticsPeriodDays), сегодня-28
  .. сегодня, границы включаются.
- TrendAnalyzer: МНК-регрессия по каждому ряду независимо,
  slope, intercept, R², нормализация slope/mean*7*100.
  Отступление: при SS_tot = 0 (все y одинаковые) R² = 1
  (формула не определена; nil скрывал бы ровное плато в
  insufficientData). Подтверждено.
- PlateauDetector: insufficientData (< 4 точек e1RM, R² < 0.2,
  нет наклона), progress (e1RM > +0.5%/нед), regress
  (< -0.5%/нед), plateau (e1RM в ±0.5, session_load > +1%/нед),
  stagnation (иначе). Пороги — AppConfig.
- Баннер: системный .alert с одной «ОК», показывается при
  loaded, статус != insufficientData, !bannerAcknowledged.
  Сброс при смене упражнения, не при pull-to-refresh.
- График: Swift Charts, две линии (e1RM синяя сплошная,
  session_load оранжевая пунктирная). Две шкалы Y через
  нормировку в 0…1 (Swift Charts не умеет вторую ось):
  относительная амплитуда линий не сравнима, только тренд.
  Подписи осей пересчитаны обратно (кг / AU).
- Шрифт графика ограничен .xxLarge (иначе подписи осей
  налезают); текст под графиком — до .accessibility3.
  Подтверждено.
- selectExercise(id:name:) — name опциональный, показывается
  над графиком.
- Новые файлы в Features/Analytics/: AnalyticsData,
  AnalyticsPoint, AnalyticsFormat, DualAxisScale,
  SessionLoadRecord. Все в фиче, не в Core/.


## 2026-12-14 — Task 13 (Heatmap)

- Эндпоинт: GET /analytics/musclemap/ БЕЗ параметров.
  Период задаёт сервер: сегодня-7 .. сегодня включительно.
  В контракте названо «последние 8 дней» (обе границы
  включительно), в UI — «за последние 7 дней». Расхождение
  зафиксировано, проверить на бэкенде (если нужно 7 дней —
  date_from = сегодня-6).
- Схема ответа: MuscleGroupCoefSchemaForMuscleMap
  (id, name, coefficient), coefficient > 0, без верхней
  границы. Отдельная от MuscleGroupCoefSchema (вход
  упражнения, 0 < k <= 1). В модели MuscleGroupLoad имена
  полей из контракта (id, coefficient), не muscleGroupId/load.
- Бэкенд возвращает ТОЛЬКО группы с ненулевой нагрузкой.
  Группы с нулём не показываем (их нет в ответе). Пустой
  ответ [] → empty state «Нет данных за последние 7 дней».
- Сортировка: контракт порядок не гарантирует, клиент
  сортирует по coefficient убыванию, при равенстве — по name.
- Пороги цветов — AppConfig // MARK: - Heatmap: 5, 10, 20.
  [0,5) серый, [5,10) синий, [10,20) зелёный, [20,∞) красный.
  Нижняя граница включается, верхняя нет.
- Сетка: LazyVGrid adaptive min 110 pt. SE — 2 колонки,
  13 Pro / Pro Max — 3. При крупном шрифте колонок меньше,
  длинные названия переносятся.
- Цвета в тёмной теме: фон карточки системный, поверх —
  полупрозрачная заливка цветом уровня (0.35 dark, 0.22
  light) + рамка того же цвета. Текст системный основной.
  Уровень подписан словом («Лёгкая», «Высокая»...), чтобы
  смысл не держался только на цвете.
- Тесты: 23 (границы цветов, парсинг фикстуры с ненулевыми
  группами, запрос без параметров, [] → empty, 403 →
  .server, load/retry, сортировка, тихий refresh).


## 2026-12-14 — Task 14 (Traffic Light)

- Эндпоинт: GET /analytics/acwr/ (п. 26), без параметров,
  ответ — голое JSON-число (ACWR, ratio, Double). Готового
  уровня бэкенд не отдаёт, уровень вычисляется на клиенте
  по числу. Сам ACWR локально НЕ считается.
- «Нет данных» — не ошибка, а empty state. Так обрабатываются
  404 («не было тренировок за месяц»), null и 0. Ноль —
  отсутствие данных, а не уровень «недостаточно нагрузки».
- 403 → .server(message), 500 → .server, неверный формат
  → .decoding.
- Пороги ACWR — стандартные (Gabbett, 2016), заданы в
  AppConfig // MARK: - TrafficLight:
  * < 0.8 — недостаточно нагрузки (синий)
  * 0.8 ..< 1.3 — оптимально (зелёный)
  * 1.3 ..< 1.5 — осторожно (жёлтый)
  * >= 1.5 — высокий риск (красный)
  Нижняя граница зоны включается, верхняя нет.
  < 0.8 — отдельный уровень (рекомендация «добавляйте
  объём»), а не «осторожно».
- TrafficLightVM один на экран и баннер, лежит в
  Features/TrafficLight/. Уровень, число ACWR и условие
  показа баннера — только в нём.
- Баннер: обёртка TrafficLightBannerHost создаёт VM из
  @Environment(\.apiClient). ActiveTrainingVM про светофор
  не знает. В ActiveTrainingView изменено только место
  построения списка: баннер отдельной секцией перед первым
  упражнением (или над пустым состоянием).
- Баннер показывается ТОЛЬКО для новой тренировки на
  сегодня (идёт таймер). Для прошлой даты и при
  редактировании запрос не отправляется. Скрыт при
  загрузке, ошибке, noData. Тап → полный экран.
  Редактирование тренировки идёт через TrainingDetailView
  (Task 10), а не ActiveTrainingView, поэтому там баннер
  и так не появляется — проверку режима всё равно оставили.
- Экран: крупная карточка (иконка, число ACWR, уровень
  словом), фон — полупрозрачный цвет уровня поверх
  системного (как HeatmapCard), текст читаем в тёмной теме.
  Три блока: «Почему такой уровень», «Рекомендация»,
  «Что такое ACWR». 4 состояния + pull-to-refresh.
- Минимум тренировок для расчёта в контракте не указан.
  В пустом состоянии: «Для расчёта нужны тренировки за
  последние 4 недели. Сегодняшняя тренировка учитывается
  со следующего дня».
- Тесты: 35 (границы уровней, разбор числа, null/0/404
  как noData, путь и ошибки, load/retry/refresh, условие
  показа баннера).
- Отложенные правки по Task 14 — пользователь опишет
  отдельно, попадают в Task Final.

## 2026-12-16 — Task 15 (Draft Protection)

- DraftStorage — actor в Core/Storage/DraftStorage.swift, файл
  Documents/draft_training.json (один файл, userId внутри, имя
  без userId). Атомарная запись, file protection
  completeFileProtectionUntilFirstUserAuthentication. Битый
  JSON / неизвестная version → nil + лог, не краш. Протокол
  DraftStoring для тестов, общий DraftStorage.shared.
- Кодирование черновика — отдельный JSONEncoder (не
  JSONCoding), даты как secondsSince1970 (JSONCoding пишет
  YYYY-MM-DD и теряет время старта). JSONCoding.swift не тронут.
- TrainingDraft v1: userId, trainingDate, startTime,
  exercises: [DraftExercise(id, name, sets)], comment, sRPE?.
  DraftSet: weight?, repetitions?, rest?, isCompleted.
  Незамеренный отдых (таймер бежит/не запускался) → rest = nil.
- isRestorable: от startTime, < 24 часов. Ровно 24 ч — нет.
  startTime в будущем — нет.
- Debounce 500 мс: didSet на exercises, draftSRPE,
  draftComment; отмена/пересоздание Task; UI не ждёт; новая
  запись дожидается предыдущей. Черновик только при
  mode == create && startTime != nil && userId != nil.
- draftAutosave (userId) передаётся через TrainingCreateFlow
  для ВСЕХ точек входа: таб «Тренировка», DayDetail, Calendar,
  из шаблона. Ошибка первого захода («сессию негде хранить»)
  исправлена: TrainingCreateFlow.choose/pickTemplate получили
  draftAutosave, TrainingCreateChoiceSheet читает userId из
  EnvironmentValues.draftOwnerId (MainTabView кладёт
  session.currentUser?.id). Features/Calendar/ не тронут —
  общий .trainingCreateChoice читает environment сам.
- Удаление черновика: после успешного save(), корзина
  (discardSession), «Отмена» на экране тренировки из
  календаря (TrainingCreateFlow.discard()), signOut(). После
  удаления запись блокируется — отложенный debounce не вернёт
  черновик. deleteDraft() сверяет startTime своей сессии,
  чтобы «Отмена»/корзина одной сессии не стёрли черновик
  другой.
- Один файл на все сессии: при двух тренировках на сегодня
  одновременно на диске остаётся черновик той, которую правили
  последней. Сценарий редкий, отдельные файлы на сессию не
  заводили — осознанное ограничение.
- restTimerState не сохраняется: замеренный отдых → stopped
  (rest), прерванный → idle. startRestTimer проверяет
  restTimerState == .idle (прерванный отдых можно замерить
  заново).
- Alert — вариант А: на корне MainTabView (authenticated-
  ветка), .task один раз за вход → takeRestorableDraft(userId:).
  «Продолжить» → @State draftToRestore + таб «Тренировка»,
  TrainingHomeView получает @Binding restoreRequest, vm.restore,
  onChange(initial: true). «Удалить черновик» → delete() +
  HapticEngine.warning(). Чужой/устаревший черновик молча
  удаляется. SlogApp.swift не тронут.
- Восстановление черновика из Calendar/DayDetail — тот же путь:
  alert → «Продолжить» → таб «Тренировка» →
  TrainingHomeVM.restore(from:). Обратно в DayDetail сессия не
  возвращается (приемлемо).
- Привязка к пользователю: чужой userId при старте удаляется;
  signOut() удаляет черновик; провал refresh — черновик не
  удаляется (при следующем входе проверка userId отсечёт
  чужой). AuthSession init получил draftStorage с дефолтом.
- Тесты: DraftStorageTests (38), включая DraftCreateFlowTests
  (создание из flow сохраняет черновик; прошлая дата — нет;
  «Отмена» удаляет свой черновик, не трогает чужой).

## 2026-12-09 — Разное

- В `backend/main.py` — косметические правки (не логика), закоммичены.
  **Не откатывать.**
- UI-тест-таргет `SlogUITests` — галочка в схеме **не снята** (Xcode не
  сохранил изменение). `xcodebuild test` тратит ~90 секунд вместо ~15.
  Не блокер, чинить в Task Final или забить.
- `Project_tree_front.txt` удалён из репозитория (был временный).

## 2026-12-28 — Final-1 (правки и баги)

- Редактирование упражнений приведено к паттерну TrainingDetailView:
  слева стрелка (отмена), справа галочка (сохранить), внизу красная
  «Удалить». При отмене с изменениями — алерт. Коэффициенты
  сравниваются как числа («1» == «1,0»). Global — только просмотр.
  Новый ExerciseDetailVM.swift.
- Баннер Traffic Light: причина съезжания — пустая тренировка
  строилась через VStack, а с упражнениями через List. Теперь всегда
  List. Форма — RoundedRectangle(cornerRadius: 16), бордер через
  strokeBorder (рисуется внутрь, не обрезается), баннер стоит
  заголовком секции. Скроллится вместе с упражнениями.
- Таймер отдыха: повторное нажатие на остановленный таймер открывает
  поле MM:SS (как для прошлой даты) с предзаполнением, «Готово»/
  «Отмена», валидация 0–59/0–59, минимум 1 сек. Кнопка плей после
  первого запуска не возвращается. Остановленное значение —
  акцентного цвета (видно, что нажимается). Новый RestInput.swift.
- Поиск в «Упражнениях»: `.searchable` уже был в коде, но при переходе
  из «Шаблонов» iOS прятала поле до потягивания. Теперь видно всегда.
  Комбинируется с фильтром по группам.
- Алерт «Продолжить тренировку?»: третья кнопка — iOS-автотретья
  (destructive есть, .cancel-роли нет). Дали .cancel-роль кнопке
  «Продолжить», её действие не менялось. «Удалить черновик» и раньше
  удаляла файл; cancel только закрывал. Состав кнопок: 2.
- Сборка и тесты: exit 0, 593 теста, новых warnings нет.
- UI-тесты в схеме оставлены осознанно (решение 2026-12-27).
- Новые файлы в Features/ подхватываются автоматически
  (синхронизированные группы Xcode), pbxproj не менялся.

## 2026-12-28 — Final-2 (полировка UI + InlineFieldError)

- InlineFieldError вынесен в Core/UI/InlineFieldError.swift (красный
  текст Theme.Palette.destructive + иконка, caption). Заменён в
  Exercises/CreateExerciseView (была приватная копия), TrainingSession
  (SaveTrainingSheet, RestField, TrainingDraftSections),
  Calendar/TrainingDetailView (2 места), Profile/ProfileEditView
  (был Auth/InlineErrorText; сам файл остался — его использует Auth).
  В Templates инлайн-ошибок под полем нет (красная рамка + серый
  футер, решение Task 11) — не трогали. Закрыт техдолг
  «InlineFieldError → Core/UI».
- Визуально у инлайн-ошибок появилась иконка — единый вид.
- Dark mode: шеврон в TemplatesView .tertiary → Theme.Palette.secondary.
- Dynamic Type: minimumScaleFactor в CalendarDayCell (число дня),
  RestField и SetRowView (подпись «Отдых» в колонке 72pt);
  @ScaledMetric для ширины поля коэффициента в CreateExerciseView
  (высота — минимальная, не фиксированная). Высоты колёс-пикеров
  (216/180/150) оставлены — системные.
- 4 состояния: CalendarView кнопка «Создать тренировку» в empty
  теперь открывает тот же сценарий создания, что «+» в навбаре
  (была disabled). TemplatePickerView — неактивная кнопка «Создать
  шаблон» и комментарий «Task 11» удалены.
- Haptics: HapticEngine.warning() на «Выйти без сохранения» в
  TrainingDetailView, ExerciseDetailView, TemplateEditView.
- Skeleton: LoadingView → SkeletonListView в DayDetailView,
  ExercisesView, TemplatesView, TemplatePickerView. Профиль, форма
  шаблона, графики — ProgressView (не списки).
- Theme: spacing 2 → Theme.Spacing.xxs (ActiveTrainingView,
  SessionExerciseSections, SetRowView, RestField,
  TrainingDetailView); padding(.top, 8) → Theme.Spacing.xs. 0 и 5
  оставлены осознанно (внутренний отступ TextEditor, подгонка).
- TODO / try! / fatalError в исходниках нет.
- Accessibility label на иконках-кнопках — уже были везде.
- Тесты: SlogTests 588 + UI-тесты в схеме (осознанно, решение
  2026-12-27), полный прогон TEST SUCCEEDED, новых warnings нет
  (кроме прежнего системного appintentsmetadataprocessor).
- AboutView (Settings) — заглушка «Раздел в разработке» оставлена
  осознанно, Post-MVP (продуктовое решение, не полировка).
- Новые файлы (InlineFieldError.swift) подхвачены синхронизированными
  группами Xcode, pbxproj не менялся.

## 2026-12-28 — Final-3 (миграция строк)

- 409 ключей в Localizable.xcstrings (ru по умолчанию + en).
  Формат: feature.screen.element, латиница, нижний регистр.
  Мигрировано 57 Swift-файлов (6 Core/UI + 51 Features).
- Литералы в Text/Button/Label/navigationTitle/alert/TextField/
  accessibilityLabel заменены на ключи; строки-String (заголовки
  empty state, валидация, вычисляемые) — на String(localized:);
  с подстановками — String(localized:defaultValue:) с позиционными
  плейсхолдерами. Плюралы (templates.exercises_count,
  analytics.charts.empty.subtitle, exercises.form.error.name_too_long)
  теперь из каталога; ручное склонение в TemplatesFormat убрано.
- Text(verbatim:) и String(format:) с русским текстом не осталось
  (кроме %02d для времени — только цифры).
- Осталось на русском осознанно: комментарии, Logger, AboutView
  (заглушка Post-MVP), #Preview.
- Спорные переводы: «Тоннаж» → «Volume» только в en (в ru остался
  «Тоннаж»), «Пол» в ru остался «Пол» (Sex — только en),
  training.duration.short_warning не склоняет «минут» (порог 10).
- AppLocale.current = ru_RU не менялся; pbxproj, JSONCoding.swift,
  Core/Networking, Core/Storage, App/SlogApp.swift не тронуты.
- Тесты: 597 (было 588 в Final-2, +9), все зелёные. Тесты не менялись —
  русские ожидания совпали, потому что ru-значения в каталоге взяты
  из прежнего кода символ в символ.
- Localizable.xcstrings подхватился через синхронизированные группы
  Xcode (ru.lproj/en.lproj в бандле). Человек добавил Russian и English
  в Project → Info → Localizations (developmentRegion был en).
- Б.5 («Тренд слабый, нужно больше данных» на всех упражнениях) —
  глюк бэкенда, не баг миграции; после перезапуска бэкенда всё
  корректно. Не чинили.
- Следующая: Final-3.1 — переключение AppLocale.current на Locale.current.

## 2026-12-28 — Final-3.1 (AppLocale → Locale.current)

- AppLocale.current = Locale.current. Комментарий обновлён:
  мультиязычность работает через Localizable.xcstrings (ru, en).
  AppCalendar берёт локаль из AppLocale.current, firstWeekday —
  из локали (ru: 2/понедельник, en: 1/воскресенье).
- Продакшен-код больше не менялся.
- Тесты: 609 passed / 0 failed в обоих прогонах — ru-симулятор
  и -testLanguage en -testRegion en_US. Было 597, +12 (включая
  новый LocalizationCatalogTests.swift, +21 тест; часть старых
  строковых тестов переведена на String(localized:bundle:locale:)).
- Правки только в SlogTests/ (без инъекций в VM — параметры
  locale:/calendar: там уже были):
  * явная локаль ru_RU: CalendarTests, DayDetailTests, ProfileTests,
    TrafficLightTests, AnalyticsTests;
  * сравнение с AppLocale.current: WeightFormatTests, ExercisesTests,
    DayDetailTests, CalendarTests (identifier == "ru_RU" заменено);
  * сравнение со String(localized:) / String(localized:bundle:locale:):
    AuthTests, ProfileTests, ExercisesTests, TrainingSessionTests,
    AnalyticsTests, TrafficLightTests, TemplatesTests, DayDetailTests.
- Отступление от плана: String(localized:locale:) не выбирает язык
  строки (локаль влияет только на плюралы). ru/en значения в
  LocalizationCatalogTests берутся из бандлов ru.lproj / en.lproj
  через String(localized:bundle:locale:).
- Не тронуто: Localizable.xcstrings, pbxproj, JSONCoding.swift,
  App/SlogApp.swift, Core/Networking, Core/Storage, Core/Models.
- Slog.xcscheme и AppConfig.swift (IP .104) изменены до задачи,
  агентом не трогались. Схему проверить перед коммитом.
- Техдолг (Post-MVP): глобальные упражнения (is_global) и группы
  мышц приходят с бэкенда на русском (name) — в en-версии остаются
  русскими. Решение: бэкенд отдаёт en-версию или клиент маппит
  известные глобальные. Сортировка/фильтр по группам мышц — та же
  причина. После интерактивной карты тела.

## 2026-12-28 — Final-4 (карта тела)

- Раздел «Аналитика» → «Нагрузка по мышцам» (HeatmapView): сверху
  схема тела (front слева, back справа), под ней — прежняя сетка
  карточек, всегда развёрнута, без кнопки «Свернуть/развернуть».
  Сортировка по coefficient убыванию (как была).
- Силуэт: стилизованный (голова-овал, шея, торс, плечи, руки чуть
  отведены, бёдра, голени, стопы), базовый цвет systemGray5. Поверх —
  18 регионов-многоугольников (18 групп мышц из БД, id жёстко зашиты
  в маппинг [Int: BodyRegionId]).
- Заливка региона — цвет уровня с прозрачностью как в HeatmapCard
  (0.35 dark / 0.22 light), обводка — тот же цвет уровня без
  прозрачности, 1.25 pt. Зазор между соседними регионами — фон
  силуэта (~2 pt). Регионы не перекрываются, внутри силуэта.
- Расположение: front — грудь, передняя/средняя дельта, бицепс,
  предплечье, пресс (3 «кубика»), косые, квадрицепсы, приводящие;
  back — трапеции, ромбовидные, широчайшие, поясница, средняя/задняя
  дельта, трицепс, ягодицы, бицепс бедра, икры. Средняя дельта —
  на обеих фигурах.
- Источник данных — GET /analytics/musclemap/ (7 дней), модель
  MuscleGroupLoad не менялась. Пороги цвета — AppConfig // MARK:
  Heatmap (5/10/20), не менялись.
- Неизвестный id (нет в маппинге) — в таблице внизу показывается,
  на схеме не заливается. Группа есть на схеме, нет в ответе —
  серая (уровень 0). Риск: при добавлении мышц в БД силуэт придётся
  перерисовывать (осознанно).
- Empty state: серая схема + прежние тексты, сетки нет,
  pull-to-refresh работает.
- VoiceOver: вся схема — один элемент («Схема нагрузки по мышцам
  за 7 дней», «Затронуто групп: N из 18»), таблица внизу
  озвучивается как обычно. Две строки VoiceOver остались в коде
  на русском — Localizable.xcstrings не входил в разрешённые файлы;
  добавить в Final-4.1.
- Масштабируемость: холст 100×210 единиц, левая половина задана
  вручную, правая — зеркало. Две фигуры рядом на всех размерах
  (включая SE 3 — мельче, без переключения на вертикальную
  компоновку). Высота схемы ≤ 380 pt.
- Новые файлы: Features/Heatmap/BodyRegionId.swift,
  BodyMapSummary.swift, BodyMapGeometry.swift, BodyMapView.swift;
  SlogTests/BodyMapTests.swift. Изменён HeatmapView.swift.
- Тесты: BodyMapTests (все 18 id → регион; неизвестный id не ломает;
  empty → серые; уровень по coefficient; VoiceOver; геометрия —
  регионы внутри силуэта, зазор ≥ 0.9 единицы холста). HeatmapTests
  не менялись.
- Не тронуты: Core/Models, HeatmapService, AppConfig, pbxproj,
  Core/Networking, Core/Storage, App/SlogApp.swift, другие Features.
- Первый проход: силуэт и регионы — прямые линии, углы «топорные».
  Решение: закоммитить базу, затем Final-4.1 — сглаживание
  (rounded polygon для регионов, кривые для силуэта) + VoiceOver-
  строки в каталог. Если сглаживание не понравится — revert Final-4.1.

## 2026-12-28 — Final-4.1 (сглаживание силуэта и регионов + en-переводы VoiceOver)

- Регионы: скругление углов через rounded polygon (отступ по двум
  рёбрам на радиус 5 единиц холста, addQuadCurve через вершину).
  На коротких рёбрах отступ ограничен половиной ребра — узкие
  регионы (передняя дельта, приводящие) стали капсулами и не
  исчезают. На SE 3 и iPhone 13 Pro радиус ≈ 8–9 pt.
- Силуэт: торс, плечи, руки, предплечья, бёдра, голени, стопы,
  шея — замкнутые гладкие кривые (сплайн Катмулла-Рома через прежние
  опорные точки). Голова и кисти — овалы. Талия плавная.
- Пути регионов и силуэта строятся в одном месте —
  BodyMapGeometry.path(for:), используют и экран (BodyMapView), и
  тесты. Приватная сборка путей в BodyMapView убрана.
- Расположение регионов, цвета, пороги, сортировка таблицы не
  менялись.
- Инварианты геометрии: регионы внутри силуэта, зазор ≥ 0.9 единицы
  холста (тест зелёный — скругление только уменьшает регионы).
- Localizable.xcstrings: у ключей heatmap.body_map.a11y.label и
  heatmap.body_map.a11y.value добавлены en-значения:
  «Muscle load map for the last 7 days» и «Groups engaged: %1$lld
  of %2$lld». state new → translated для ru и en. extractionState:
  extracted_with_value оставлен. Дубликатов нет.
- BodyMapSummary.swift не менялся — VoiceOver-строки там уже были
  через String(localized: "heatmap.body_map.a11y.*", defaultValue:)
  с двумя аргументами; плейсхолдеры %1$lld / %2$lld совпадают с
  каталогом.
- Тесты: BodyMapTests — скругление не сдвигает регион и не сужает
  больше чем на 30%; roundedPolygon срезает угол на заданный радиус;
  на коротких рёбрах отступ ограничен половиной ребра; в контуре
  силуэта нет прямых участков; ru/en-значения VoiceOver-ключей
  берутся из каталога. HeatmapTests не менялись.
- Не тронуты: pbxproj, Core/Models, HeatmapService, AppConfig,
  Core/Networking, Core/Storage, App/SlogApp.swift, другие Features.
- Оценка: силуэт и регионы выглядят существенно лучше, но front/back
  различаются только по форме мышц. Решение: Final-4.2 — добавить
  глаза (реалистичная форма, не две точки) на front и стопы
  (front — с зоной пальцев, back — пятка).

## 2026-12-28 — Final-4.2 (глаза на front, разные стопы front/back)

- Front/back на карте тела различались только формой мышц. Добавлены
  визуальные маркеры: глаза на front, форма стоп разная.
- Глаза (только front): миндалевидный контур из двух квадратичных
  кривых (верхнее веко выпуклее), радужка — круг, обрезанный по
  контуру век. Пропорция: глаз 1/5 ширины головы (3,8 из 19 ед.),
  расположены на середине высоты головы, разнесены на ширину глаза,
  правый — зеркало левого. Веко — systemGray3 (обводка 0,75 pt),
  радужка — systemGray. На back деталей нет. Бровь/нос/рот/ресницы
  не добавлялись (на этом масштабе выглядели лишними).
- Стопы: front — шире (≈15 ед.), расширяется книзу, передний край
  скруглён, одна насечка большого пальца (systemGray3); back — узкая
  пятка (≈9 ед.), скруглена полукругом, без пальцев. Обе — часть
  силуэта (systemGray5). Голень больше не содержит общую стопу:
  silhouette(for:) добавляет стопы своей стороны.
- Глаза и насечки — в markLines(for:) / markFills(for:), рисуются
  системными цветами, не цветами уровня.
- Две итерации: первая (веко systemGray2 1 pt, две насечки на стопе)
  в тёмной теме давала «светящееся» пятно и стопу-«лапу»; вторая
  (финальная) — тоньше/темнее веко, радужка различима, одна насечка.
- Тесты BodyMapTests: глаза только на front и внутри головы
  (ширина 15–30% головы), маркеры внутри силуэта и не заходят на
  регионы, front-стопа минимум на 4 ед. шире back-пятки. Существующие
  тесты переведены на silhouette(for:). Полный прогон: 661 passed,
  0 failed (с параметризованными и UI-тестами в схеме).
- Не тронуты: Localizable.xcstrings, pbxproj, Core/Models,
  HeatmapService, AppConfig, Core/Networking, Core/Storage,
  App/SlogApp.swift, другие Features. Регионы, цвета уровней,
  пороги, сортировка, VoiceOver не менялись.
- Оценка: не идеал, но front/back различаются с первого взгляда.
  Оставляем как есть. Решение: подписи «Спереди»/«Сзади» не
  добавлялись (глаза + стопы достаточно).

## Текущая точка (обновлять после каждой задачи)

- **Выполнено и запушено:** Task 0–15, 11.1, 12.0, 12.1, Final-1, Final-2, Final-3, Final-3.1, Final-4, Final-4.1, Final-4.2.
- **Следующая задача:** техдолг Post-MVP (локализация глобальных упражнений/групп мышц с бэкенда
- Затем — техдолг Post-MVP (локализация глобальных упражнений/групп мышц с бэкенда).
- **Известный техдолг:**
  - UI-тесты в схеме (90 сек на test) — Task Final.