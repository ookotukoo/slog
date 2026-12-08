# TASKS.md — план работ по Slog iOS

Правила:
- **Одна задача = один сеанс агента.**
- Задача не считается выполненной, пока `xcodebuild build` не вернёт exit 0.
- Задачи выполняются строго по порядку. Не переходить к следующей, пока предыдущая зелёная.
- Человек коммитит результат после каждой задачи.

---

## Task 0 — Извлечение API-контракта

**Цель:** `frontend/API_CONTRACT.md` — единственный источник правды по API.

**Вход:** `Slog/openapi.json`.

**Разрешено читать:** только `Slog/openapi.json`. Бэкенд не читать.

**Промпт:**

> Прочитай `AGENTS.md`. Открой `Slog/openapi.json`. Сгенерируй
> `frontend/API_CONTRACT.md` на русском языке по структуре:
> 1. База URL и как конфигурируется (host, port).
> 2. Авторизация: все эндпоинты логина/регистрации/refresh/logout, форматы
>    запроса/ответа, время жизни токенов, формат заголовка, что делать при
>    истечении access.
> 3. Полный список эндпоинтов: метод, путь, path/query-параметры с типами,
>    тело запроса, схема ответа, коды статусов, требования к авторизации.
> 4. Полный список DTO: все поля, типы, обязательность, значения enum'ов.
>    Особое внимание — структура JSONB-полей `training_details`,
>    `muscle_group_in_exercise`, `TrainingTemplate.details` (они описаны
>    в Pydantic-схемах и должны быть видны в OpenAPI).
> 5. Конвенции пагинации/фильтрации/сортировки.
> 6. Формат ошибок (envelope, коды).
> 7. Загрузка файлов, если есть.
> 8. Группировка фич для iOS по домену (Auth, Profile, Exercises, Calendar,
>    Training Session, Templates, Analytics, Heatmap, Traffic Light).
>
> Не пиши Swift-код. Не меняй backend. Выведи только файл
> `frontend/API_CONTRACT.md` и краткое резюме в 10 строк: база URL, схема
> авторизации, домен, список эндпоинтов по группам.
>
> После выполнения остановись. Не переходи к Task 1.

**Критерий приёмки:** файл создан, резюме получено, человек подтвердил.

**После задачи:** человек присылает `API_CONTRACT.md` и резюме — проверяем, что все JSONB-структуры видны.

---

## Task 1 — Каркас Core + APIClient + Keychain

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** только `frontend/Slog/Slog/Core/` и `frontend/Slog/SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Создай:
> - `Core/Config/AppConfig.swift` — base URL и порт из Info.plist с дефолтом
>   `http://localhost:8000` для debug.
> - `Core/Networking/Endpoint.swift` — протокол `Endpoint` (method, path,
>   query, body) и generic `Request`.
> - `Core/Networking/HTTPMethod.swift` — enum.
> - `Core/Networking/AppError.swift` — enum ошибок: `.network`, `.unauthorized`,
>   `.validation(String)`, `.server(String)`, `.decoding`, `.unknown`. Все
>   user-facing сообщения на русском inline.
> - `Core/Networking/APIErrorResponse.swift` — модель ошибки по контракту.
> - `Core/Networking/Logger.swift` — обёртка над `os.Logger` с категориями.
> - `Core/Networking/APIClient.swift` — `actor`, единственная точка HTTP.
>   Подставляет Bearer. На 401 вызывает `AuthRefresher.refreshIfNeeded()` и
>   повторяет запрос один раз. Декодирует ISO-8601 с fallback и
>   `convertFromSnakeCase`. Маппит ошибки в `AppError`.
> - `Core/Storage/KeychainStore.swift` — `actor`, get/set/delete.
> - `Core/Storage/TokenStorage.swift` — access и refresh токены.
> - `Core/Networking/AuthRefresher.swift` — `actor`, single-flight refresh.
>   При провале вызывает `SignOutHandling.signOut()` (протокол-заглушка,
>   реальный `AuthSession` появится в Task 3).
>
> Тесты в `SlogTests/APIClientTests.swift` через `URLProtocol`-заглушку:
> - GET декодирует фикстуру в модель.
> - 401 триггерит refresh ровно один раз на N параллельных запросов.
> - Ошибки маппятся в `AppError` корректно.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0. Никаких новых warnings.

---

## Task 2 — Domain-модели (DTO)

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** только `frontend/Slog/Slog/Core/Models/` и `frontend/Slog/SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md`, `frontend/DECISIONS.md` и `frontend/API_CONTRACT.md`.
> Не читай backend.

>Для каждого DTO из раздела 4 `API_CONTRACT.md` создай Swift-модель
под `frontend/Slog/Slog/Core/Models/<Area>/`. Разрешено создавать/менять
только файлы в этой папке и `frontend/Slog/SlogTests/ModelsTests.swift`.

>Требования:
>- Все модели — `nonisolated struct`, `Codable`, `Sendable`, `Equatable`,
  `Identifiable` где уместно. Явно указывать `nonisolated` — даже если
  в проекте `SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated`, требование
  явное, чтобы не зависеть от настроек таргета.
>- Для всех enum'ов из контракта — обязательный `case unknown(String)` fallback,
  реализованный через кастомный `init(from:)` (декодирует известное значение
  или кладёт rawValue в `.unknown`). При кодировании `.unknown` возвращает
  свой rawValue.
>- Для дат — кастомный `init(from:)` через общий декодер из `JSONCoding.swift`,
  ISO-8601 с fallback на ISO-8601 без долей секунды.
>- Вложенные структуры `training_details`, `muscle_group_in_exercise`,
  `TrainingTemplate.details` — типизированные `struct` строго по контракту.
  Никаких `[String: Any]`, никаких `[String: String]` вместо структуры.
>- Прочитай существующий `Core/Models/JSONCoding.swift` (создан в Task 1).
  Если в нём не хватает настроек под контракт — дополни, но не пересоздавай
  с нуля (на него уже опирается `APIClient`).
>- Unit-тест на каждую модель в `frontend/Slog/SlogTests/ModelsTests.swift`:
  реалистичная JSON-фикстура (с snake_case, ISO-8601-датами, всеми enum'ами),
  decode → encode → сравнение с ожидаемым JSON. Отдельно — тест на `.unknown`
  fallback для каждого enum'а (подсунуть несуществующее значение, проверить,
  что модель декодировалась без ошибки).

>Чего НЕ делать:
>- Не создавать расчётные поля как вычисляемые на фронте (в модели они просто
  хранятся, как приходят с сервера).
>- Не добавлять модели, которых нет в контракте (даже если «наверное понадобятся»).
>- Не лезть в `Core/Networking/`, `Core/Storage/`, `Features/`.

>Проверка: `cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build` exit 0,
затем `xcodebuild test` exit 0. Никаких новых warnings.

>В конце — changelog по §8 `AGENTS.md`: файлы, тесты, открытые вопросы,
нужна ли ручка, которой нет.

---

## Task 3 — Auth-фича

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `frontend/Slog/Slog/Features/Auth/`, `frontend/Slog/Slog/App/SlogApp.swift`,
`Core/` при необходимости.

**Промпт:**

>- Прочитай `AGENTS.md`, `frontend/DECISIONS.md` и `frontend/API_CONTRACT.md`.
>- Не читай backend.

>Реализуй Auth end-to-end. Разрешено создавать/менять:
>- `frontend/Slog/Slog/Features/Auth/` (вся папка)
>- `frontend/Slog/Slog/App/SlogApp.swift`
>- `frontend/Slog/SlogTests/AuthTests.swift`

>Требования:
>
>1. `AuthService` (протокол + live через `APIClient`):
>   - `login(credentials:) async throws -> Token` → `POST` логина по контракту.
>   - `register(credentials:) async throws -> Token` → регистрация по контракту.
>   - `refresh(refreshToken:) async throws -> Token` → refresh.
>   - `logout() async throws` → logout, если есть в контракте.
>   - `loadProfile() async throws -> UserProfile` → для восстановления сессии
     после старта (если эндпоинт есть в контракте).

>2. `AuthSession` (`@Observable @MainActor final class`):
>   - `enum State { case checking, authenticated(UserProfile), unauthenticated }`
>   - `var state: State`
>   - `private(set) var currentUser: UserProfile?`
>   - `func signIn(login: String, password: String) async`
>   - `func signUp(login: String, password: String) async` — если регистрация
     требует только эти поля по контракту; если больше — уточни в changelog.
>   - `func signOut() async`
>   - При инициализации: `state = .checking`, читает токены из `TokenStorage`,
     если есть валидный access — вызывает `loadProfile()`, ставит
     `.authenticated(user)` или `.unauthenticated` при ошибке.

>3. `SignOutHandling` (протокол) — реализуется `AuthSession` и подключается
   к `AuthRefresher` из Task 1. При провале refresh в `AuthRefresher`
   вызывает `signOut()` на `AuthSession`.

>4. Views в `Features/Auth/`:
>   - `LoginView` — поля «Логин», «Пароль» (SecureField с кнопкой
     показать/скрыть), кнопка «Войти» (disabled при пустых полях или loading),
     ссылка «Зарегистрироваться» (переход на RegisterView через NavigationStack).
>   - `RegisterView` — поля по контракту регистрации (как минимум логин+пароль,
     остальное — если есть в контракте). Валидация на клиенте по тем же
     правилам, что в контракте.
>   - `.textContentType(.username)` для логина, `.newPassword` для регистрации,
     `.password` для входа.
>   - Инлайн-ошибки под полями: русские сообщения inline.
>   - Haptic при успешном входе и при ошибке.

>5. `SlogApp.swift`:
>   - `@State private var session = AuthSession(...)`
>   - `switch session.state`:
>     - `.checking` → `ProgressView("Загрузка…")`
>     - `.unauthenticated` → `LoginView(session: session)`
>     - `.authenticated(let user)` → `Text("Привет, \(user.name)")` +
       кнопка «Выйти» (плейсхолдер до Task 4).

>6. Unit-тесты в `SlogTests/AuthTests.swift`:
>   - `AuthSession` state transitions на стабе `AuthService`:
>     - успешный signIn → `.authenticated`
>     - неверный пароль → `.unauthenticated`, ошибка
>     - refresh fail в `AuthRefresher` → `AuthSession.signOut()` → `.unauthenticated`
>     - signOut → `.unauthenticated`, токены удалены из `TokenStorage`
>   - `AuthService` декодирование ответов (успешный login → Token).

>Чего НЕ делать:
>- Не создавать `MainTabView` или `Features/Shell/` — это Task 4.
>- Не трогать модели в `Core/Models/`.
>- Не менять `APIClient` и `AuthRefresher` (готовы).
>- Не трогать `Core/Networking/`.

>Проверка: `cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' build` exit 0,
затем `xcodebuild test` exit 0. Никаких новых warnings.

>В конце — changelog по §8 AGENTS.md.

 
### Task 3.1 — Доработка

**Промпт:**

> Прочитай `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.
Не читай backend.

>Мини-задача к Task 3: разделить регистрацию на 2-шаговый онбординг.
Разрешено менять только `frontend/Slog/Slog/Features/Auth/` и
`frontend/Slog/SlogTests/AuthTests.swift`.

>Что сделать:
>
>1. `RegisterView` разбить на два экрана:
>   - `CredentialsView` (или оставить имя `RegisterView`) — логин, пароль,
     подтверждение пароля. Кнопка «Продолжить» → POST /signup/ →
     сохранить токен → переход на ProfileSetupView.
>   - `ProfileSetupView` — имя, фамилия, вес, рост, дата рождения, пол.
     Кнопка «Готово» → POST /signup/profile/ → session.state = .authenticated.
>   - Если пользователь прервал регистрацию (учётка создана, профиль нет) —
     при следующем входе с тем же паролем `AuthSession` уже обрабатывает
     это (см. текущий код). Оставь эту логику, но после логина показывай
     сразу `ProfileSetupView`, а не общий `RegisterView`.
>
>2. Навигация — через `NavigationStack` внутри `RegisterFlow`, не глобальный.
>
>3. `AuthService.register` — разбить на два метода (если ещё не разбито):
>   - `signUpCredentials(login:password:) async throws -> Token` → POST /signup/.
>   - `createProfile(_ profile: UserProfileInput) async throws -> UserProfile` →
     POST /signup/profile/ (уже есть как `createProfile`).
>
>4. `AuthValidator` — отдельные правила для credentials (логин/пароль)
   и для profile (имя/фамилия/вес/рост/дата/пол) по контракту.
>
>5. Тесты:
>   - Полный онбординг: credentials → profile → authenticated.
>   - Прерывание после credentials: повторный запуск → сразу ProfileSetupView.
>   - Валидация каждого экрана отдельно.
>   - Ошибка на POST /signup/profile/ → остаёмся на ProfileSetupView с ошибкой.

>Чего НЕ делать:
>- Не трогать LoginView (вход — отдельный flow).
>- Не трогать AuthSession.State.
>- Не менять модели.

>Проверка: сборка + тесты exit 0.

---

## Task 4 — Каркас приложения + навигация + дизайн-система

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md` (раздел 8). Бэкенд не читать.

**Разрешено:** `Core/UI/`, `Features/Shell/`, `Features/Settings/`,
`App/SlogApp.swift`.

**Промпт:**

>Прочитай `AGENTS.md`, `frontend/DECISIONS.md` и `frontend/API_CONTRACT.md`
(раздел 8 — группировка фич). Не читай backend.

>Реализуй каркас приложения и дизайн-систему. Разрешено создавать/менять:
>- `frontend/Slog/Slog/Core/UI/` (вся папка)
>- `frontend/Slog/Slog/Features/Shell/` (новая папка)
>- `frontend/Slog/Slog/Features/Settings/` (новая папка)
>- `frontend/Slog/Slog/App/SlogApp.swift` (только authenticated-ветка)
>- `frontend/Slog/SlogTests/ShellTests.swift` (новый файл)
>- Заглушки `<Feature>View.swift` для каждой фичи из раздела 8 контракта
  в `frontend/Slog/Slog/Features/<Feature>/`

>Требования:
>
>1. Core/UI:
>   - `ViewState.swift` — `enum ViewState<T> { idle, loading, loaded(T), empty, error(AppError) }`.
>   - `LoadingView.swift` — центрированный ProgressView + подпись «Загрузка…».
>   - `EmptyStateView.swift` — SF Symbol + заголовок + подзаголовок + опциональная кнопка.
>   - `ErrorView.swift` — иконка + текст ошибки + кнопка «Повторить».
>   - `SkeletonListView.swift` — 5–7 серых плейсхолдеров с `.redacted(reason: .placeholder)`.
>   - `ErrorAlertModifier.swift` — `extension View { func errorAlert(_ error: Binding<AppError?>, onRetry: (() -> Void)? = nil) -> some View }`.
>   - `HapticEngine.swift` — `enum HapticEngine { static func success(); static func warning(); static func error(); static func impact(_ style: ...) }`. Внутри — `UINotificationFeedbackGenerator` / `UIImpactFeedbackGenerator`.
>   - `Theme.swift` — статические константы: отступы (4/8/12/16/24/32), радиусы (8/12/16/20), шрифты. Цвета — только системные (`.primary`, `.secondary`, `.accentColor`, `.red`, `.green`). Никаких хардкод-цветов.
>
>2. Features/Shell/MainTabView.swift:
>   - TabView с табами по разделу 8 `API_CONTRACT.md`.
>   - Первый (главный) таб — Календарь.
>   - Каждый таб — свой `NavigationStack` (не общий).
>   - Иконки SF Symbols, русские подписи табов.
>   - Если в контракте разделов <2 — просто NavigationStack без TabView.
>
>3. Заглушки Features/<Feature>View.swift:
>   - Для каждого раздела из §8 контракта — минимальный экран:
>     `.navigationTitle("<Название>")` + `EmptyStateView(...)` с текстом
>     «Раздел в разработке».
>   - Никакой логики, никаких ViewModel, никаких сетевых вызовов.
>   - По одной папке на фичу.
>
>4. Features/Settings/SettingsView.swift:
>   - Профиль сверху: имя + логин из `AuthSession.currentUser`.
>   - Пункт «О приложении» (пустой экран с заглушкой).
>   - Кнопка «Выйти» (destructive, `.red`), при нажатии — `.alert`
>     с подтверждением, затем `await session.signOut()` + `HapticEngine.warning()`.
>
>5. App/SlogApp.swift — только authenticated-ветку:
>   - Было: `Text("Привет, \(user.name)")` + кнопка «Выйти».
>   - Стало: `MainTabView(session: session)`.
>   - `.checking` и `.unauthenticated` ветки — не трогать.
>
>6. Тесты `ShellTests.swift`:
>   - `MainTabView` собирается (не крашится на init).
>   - `ViewState` — покрыть все случаи через простую тестовую модель.
>   - Хватит одного–двух тестов.

>Чего НЕ делать:
>- Не трогать `Features/Auth/` (готова).
>- Не трогать `Core/Networking/`, `Core/Models/`, `Core/Storage/`.
>- Не реализовывать содержимое фич-заглушек — только skeleton с empty state.
>- Не менять `AuthSession.State`, `AuthService`, `AuthRefresher`.

>Проверка: `cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' build` exit 0,
затем `xcodebuild test` exit 0. Никаких новых warnings.

>В конце — changelog:
>- список созданных табов (сколько и какие);
>- какой компонент из Core/UI самый сложный;
>- что человек должен проверить вручную в симуляторе.

---

## Task 5 — Profile

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Profile/`, `SlogTests/`.

**Промпт:**

>Прочитай `AGENTS.md`, `frontend/DECISIONS.md` и `frontend/API_CONTRACT.md`.
>Не читай backend.
>
>Реализуй календарь тренировок — главный экран. Это первая задача
с реальными данными, поэтому внимательно к контракту.
>
>Разрешено создавать/менять:
>- `frontend/Slog/Slog/Features/Calendar/` (вся папка; CalendarView
  из Task 4 заменить на настоящий)
>- `frontend/Slog/SlogTests/CalendarTests.swift` (новый файл)
>- `frontend/Slog/Slog/Core/UI/` — только если нужен новый
  переиспользуемый компонент, который точно понадобится и в других
  фичах (например, `MonthGrid`). Если сомневаешься — не добавляй.
>
>Требования:
>
>1. `CalendarService` (протокол + live через APIClient):
>   - Найди в `API_CONTRACT.md` эндпоинт(ы) для получения списка
     тренировок пользователя. Скорее всего, `GET /calendar/` с
     query-параметрами (диапазон дат, лимит) или без них.
>   - `func fetchTrainings(from: Date?, to: Date?) async throws -> [Training]`
     или по факту контракта.
>   - Если контракт не позволяет фильтровать по диапазону — сделай
     `fetchAll()`, а фильтрацию по месяцу делай на клиенте.
>
>2. `CalendarVM` (`@Observable @MainActor`):
>   - `state: ViewState<[Training]>` — общий список (или по месяцу,
     как удобнее по контракту).
>   - `var displayedMonth: Date` — первое число отображаемого месяца.
>   - `var selectedDate: Date?` — для навигации к DayDetail (пока
     заглушка, но `NavigationLink` или `.sheet` уже должен быть готов).
>   - `func load() async` — при старте.
>   - `func loadNextMonth()` / `func loadPreviousMonth()` — свайп.
>   - `func trainingCount(for date: Date) -> Int` — для индикаторов.
>   - При смене месяца — либо fetch за новый диапазон (если контракт
     позволяет), либо переиспользование загруженного.
>
>3. `CalendarView`:
>   - Месячная сетка: заголовок с названием месяца и годом + кнопки
     «<» и «>» для переключения. Или `.gesture(DragGesture)` для свайпа.
     Лучше и то, и то.
>   - Сетка 7 колонок: Пн–Вс (или Вс–Сб, как в контракте/локали).
     Заголовки дней недели мелким шрифтом.
>   - Числа дней. Сегодняшний день выделен (кружок или фон).
>   - Дни с тренировками — маленькая точка под числом (или несколько
     точек, если >1 тренировки в день — точка может быть одна, детали
     в DayDetail).
>   - Дни вне текущего месяца (хвосты) — приглушённые.
>   - Тап на день → `NavigationLink` или `.sheet` → `DayDetailView`
     (пока создай заглушку `Features/Calendar/DayDetailView.swift`
     с текстом «Тренировки за <дата>, в разработке» и `.navigationTitle`).
>   - Pull-to-refresh (`.refreshable`).
>   - 4 состояния: `loading` (ProgressView или skeleton), `loaded`
     (сетка), `empty` (если данных вообще нет — empty state + кнопка
     «Создать тренировку» — пока disabled), `error` (ErrorView + retry).
>   - Кнопка «+» в навбаре справа → пока заглушка (в Task 9 будет
     открывать создание тренировки).
>
>4. Локализация:
>   - Названия месяцев — через `Calendar.current.monthSymbols` или
     `DateFormatter` с локалью. Никаких захардкоженных «Январь»/«January».
>   - Заголовки дней недели — через `Calendar.current.shortWeekdaySymbols`.
>   - Первый день недели — из `Calendar.current.firstWeekday`.
     В России — понедельник. Не захардкодивай «Пн» первым, считай
     из локали.
>
>5. Тесты `CalendarTests.swift`:
>   - `CalendarVM`: загрузка → loaded, ошибка → error, retry.
>   - `trainingCount(for:)` корректно группирует по дням (граничные
     случаи — тренировка в 23:59, две в один день).
>   - Переключение месяцев: январь → декабрь предыдущего года, декабрь
     → январь следующего.
>   - Если календарь строится через отдельную функцию — тест на
     корректность сетки для месяца, начинающегося в воскресенье и в
     понедельник.
>
>Чего НЕ делать:
>- Не реализовывать `DayDetailView` (только заглушка-переход).
>- Не реализовывать создание тренировки (кнопка «+» — disabled или
  показывает `Text("В разработке")`).
>- Не трогать `Features/Auth/`, `Features/Shell/`, `Features/Settings/`.
>- Не менять `Core/Models/` (модель `Training` готова).
>- Не менять `Core/Networking/`.
>- Не менять `App/SlogApp.swift` и `MainTabView` — они уже связывают
  `CalendarView`.
>
>Проверка:
>`cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' build` exit 0,
>затем `xcodebuild test` exit 0. Никаких новых warnings.
>
>В конце — changelog:
>- какой эндпоинт использовал и с какими параметрами;
>- как решил вопрос с диапазоном (fetch по месяцу или всё сразу);
>- какие edge cases в тестах;
>- что человек должен проверить в симуляторе.

---

## Task 6 — Exercises Catalog

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Exercises/`, `SlogTests/`.

**Промпт:**

>Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
>Не читай backend.
>
>Реализуй детали дня и детали тренировки. Разрешено создавать/менять:
>- frontend/Slog/Slog/Features/Calendar/ (только DayDetailView.swift
  заменить на настоящий + новые файлы в этой папке; CalendarView.swift
  НЕ трогать, только при необходимости уточнить переход на DayDetail)
>- frontend/Slog/SlogTests/DayDetailTests.swift (новый файл)
>
>Требования:
>
>1. DayDetailService (протокол + live через APIClient):
>   - Найди в контракте эндпоинт для получения тренировок за конкретный
     день или конкретную тренировку по id.
>   - func fetchTrainings(for date: Date) async throws -> [Training] —
     или по факту контракта (GET /calendar/ с date_from=date_to=date).
>   - func deleteTraining(id: Int) async throws — если есть DELETE в
     контракте.
>
>2. DayDetailVM (@Observable @MainActor):
>   - state: ViewState<[Training]>
>   - load(for date:) async
>   - delete(training:) async
>   - При пустом списке — empty state с кнопкой "Создать тренировку"
     (пока disabled, в Task 9 будет настоящей).
>
>3. DayDetailView:
>   - Заголовок: дата человекочитаемо ("8 декабря 2026, понедельник"),
     через DateFormatter с локалью, не захардкожено.
>   - Список тренировок за день. Каждая карточка:
     время (если есть в Training), краткая сводка: total_weight кг,
     sets_count подходов, total_reps повторений, sRPE если есть.
>   - Тап на тренировку → TrainingDetailView.
>   - .refreshable.
>
>4. TrainingDetailView:
>   - Полные детали: список упражнений (training_details), для каждого —
     подходы (вес × повторения), метрики тренировки, comment.
>   - Кнопки "Редактировать" и "Удалить" (destructive, .red).
>   - "Удалить" → .alert подтверждение → await vm.delete() → возврат
     на DayDetail → список обновился → HapticEngine.warning().
>   - "Редактировать" → заглушка Text("Редактирование в разработке")
     (в Task 10 будет настоящей).
>
>5. Empty state на DayDetail: если тренировок за день нет — EmptyStateView
   с текстом "Нет тренировок" и кнопкой "Создать тренировку" (disabled).
>
>6. Тесты DayDetailTests.swift:
>   - Загрузка: loaded / empty / error → retry.
>   - Удаление: успешное → список обновился; ошибка → список не
     меняется, ошибка показана.
>   - Форматирование даты с русской локалью (проверить хотя бы одну
     локализованную строку).
>
>Чего НЕ делать:
>- Не реализовывать редактирование (заглушка).
>- Не реализовывать создание (кнопка disabled).
>- Не трогать CalendarView.swift, MainTabView.swift, Auth.
>- Не трогать Core/Networking/, Core/Models/, Core/Storage/.
>
>Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj
-scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.
>
>В конце — changelog: какой эндпоинт(ы) использовал, как решил с
удалением (если DELETE нет в контракте — стоп, следуй §5.7), что
проверить в симуляторе.


## Task 6.1 — Mini-session

>Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
>Не читай backend.
>
>Мини-задача к Task 6: убрать рассинхрон точки в календаре после удаления
тренировки. Разрешено менять только:
>- frontend/Slog/Slog/Features/Calendar/CalendarView.swift
>- frontend/Slog/Slog/Features/Calendar/CalendarVM.swift
>- frontend/Slog/SlogTests/CalendarTests.swift (дополнить)
>
>Что сделать:
>
>1. В CalendarVM добавь метод:
>   func refreshCurrentMonth() async
>   Он загружает данные для текущего displayedMonth, но:
>   - НЕ переключает state в .loading, если данные уже loaded;
>   - при успехе обновляет кэш и список;
>   - при ошибке молча оставляет старые данные (не показывать error state,
     если сетка уже отрисована; ошибку игнорировать или логировать,
     но не выводить пользователю);
>   - если state = .empty или .error — ведёт себя как обычная load().
>
>2. В CalendarView добавь .onAppear (или .task, если вьюха уже использует
   .task для первого load — тогда второй способ):
>   - при появлении экрана (включая возврат с DayDetail через Back)
     вызывай Task { await vm.refreshCurrentMonth() }
>   - не блокируй UI, не показывай индикатор, не дёргай pull-to-refresh.
>
>3. Убедись, что при возврате на CalendarView пользователь НЕ видит
   мигания сетки или ProgressView. Сетка должна оставаться на месте,
   данные тихо обновляться.
>
>4. Тест в CalendarTests.swift:
>   - После удаления тренировки через DayDetail (симулируй через
     мок сервиса) при возврате refreshCurrentMonth() обновляет данные
     и точка исчезает.
>   - При ошибке refresh данные остаются на экране, state не меняется
     на .error.
>
>Чего НЕ делать:
>- Не вводить NotificationCenter, Combine-подписки, делегаты между
  экранами. Только refreshCurrentMonth + onAppear.
>- Не менять DayDetailView, DayDetailVM, TrainingDetailView.
>- Не трогать другие фичи, Core, Auth, MainTabView.
>
>Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj
-scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.
>
>В конце — changelog: как реализовал refreshCurrentMonth, какие edge
cases учтены (ошибка refresh, state .empty, state .error), что проверить
в симуляторе.

---

## Task 7a — Training Session (свободная тренировка)

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/TrainingSession/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй создание свободной тренировки (без шаблона):
> - `TrainingService` — create/update тренировки (`Calendar`), эндпоинты по контракту.
> - `ActiveTrainingVM` — состояние активной тренировки: список упражнений в
>   сессии, для каждого — список подходов (вес, повторения). Локальный расчёт
>   `total_weight`, `total_reps`, `sets_count`, `max_weight` для мгновенного
>   отображения (по правилу 5.6 AGENTS.md — на сервер не отправлять).
> - Таймер: стартует при открытии экрана, `time` = разница в секундах при сохранении.
> - `ActiveTrainingView` — список упражнений с раскрывающимися подходами.
>   Кнопка «Добавить упражнение» → sheet с `ExercisesListView` в режиме выбора.
>   Кнопки «+» / «−» рядом с весом и повторениями — 48×48 pt. Haptic на «Подход сохранён».
> - `AddSetView` или inline — вес (`.decimalPad`), повторения (`.numberPad`).
>   Не больше 3 тапов от появления до сохранения.
> - `SaveTrainingView` (или sheet) — комментарий, кнопка «Сохранить».
> - При сохранении отправляется **только** тело тренировки (`training_details`),
>   `comment`, `time`, `date`. Расчётные поля — нет.
>
> Unit-тесты: локальный расчёт `total_weight` / `sets_count`, парсинг
> десятичных чисел из строки, сериализация `training_details` в JSON.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 7b — Training Session (по шаблону)

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/TrainingSession/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй создание тренировки по шаблону:
> - В `ActiveTrainingView` (из Task 7a) добавь точку входа «Из шаблона».
> - `TemplatePickerView` — список шаблонов пользователя (`TrainingTemplate`),
>   выбор → создаёт активную тренировку с упражнениями из `details` шаблона,
>   подходы пустые для заполнения.
> - Логика сохранения — та же, что в Task 7a.
>
> Unit-тесты: преобразование `TrainingTemplate.details` в структуру активной
> тренировки.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 8a — Training Calendar (главный экран истории)

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Calendar/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй календарь тренировок — **главный (первый) таб приложения**:
> - `CalendarService` — список тренировок пользователя, фильтр по дате/диапазону
>   (по контракту).
> - `CalendarVM` — `state: ViewState<[TrainingSummary]>`, текущий месяц,
>   навигация по месяцам, pull-to-refresh.
> - `CalendarView` — месячная сетка (7 колонок), swipe между месяцами.
>   Сегодняшний день выделен. На датах с тренировками — индикатор (точка).
>   Тап на дату → `DayDetailView`.
> - Кнопка «+» или FAB — создать тренировку → `ActiveTrainingView` (Task 7a)
>   с предзаполненной датой.
>
> Unit-тесты: группировка тренировок по дням, навигация по месяцам
> (граничные случаи — январь/декабрь).
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 8b — Day Detail & Training Detail

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Calendar/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй детали дня и тренировки:
> - `DayDetailView` — список тренировок за день. Если пусто — empty state
>   с кнопкой «Создать тренировку».
> - `TrainingDetailView` — детали тренировки: упражнения, подходы, метрики
>   (sRPE, session_load, total_weight и т.д. — читаются из `CalendarOut`).
>   Кнопки «Редактировать» и «Удалить» (destructive, с подтверждением через
>   `.alert` и haptic).
> - Редактирование доступно всегда, включая прошлые тренировки.
> - `EditTrainingView` — переиспользует `ActiveTrainingVM` из Task 7a в
>   режиме редактирования.
>
> Unit-тесты: state transitions VM, удаление тренировки, редактирование.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 9 — Templates Management

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Templates/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй управление шаблонами тренировок:
> - `TemplatesService` — CRUD шаблонов (`TrainingTemplate`).
> - `TemplatesVM`, `TemplatesListView`, `TemplateEditView` (создание/редактирование
>   шаблона: название + список упражнений с planned sets/reps/weight по структуре
>   `details` из контракта).
> - Удаление с подтверждением и haptic.
>
> Unit-тесты: CRUD, сериализация `details`.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 10 — Analytics (e1RM графики, детектор плато)

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Analytics/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй аналитику:
> - `AnalyticsService` — эндпоинты `e1rm_daily`, прогресс тренировки
>   (`CalendarOutWithProgressSchema.progress`).
> - `AnalyticsVM` — state, выбор упражнения, диапазон дат.
> - `AnalyticsView` — график e1RM по выбранному упражнению за период.
>   Используй `Swift Charts` (встроен в iOS 16+, deployment target 17 — ок).
> - Блок «Прогресс последней тренировки» — если `progress` не пуст, показать
>   приросты по упражнениям (например, «Жим лёжа +3 кг»).
> - Детектор плато: если бэкенд отдаёт признак плато — показать предупреждение.
>   Если не отдаёт — уточнить у человека (согласно правилу 5.7).
>
> Unit-тесты: парсинг `progress`, state transitions.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 11 — Heatmap / Balance

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Heatmap/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй тепловую карту нагрузки за последние 7 дней:
> - `HeatmapService` — эндпоинт (по контракту) или агрегация подходов по
>   muscle_group за 7 дней из списка тренировок.
> - `HeatmapVM` — state: `[MuscleGroupLoad]`, где `MuscleGroupLoad` содержит
>   `muscle_group_id`, `name`, `sets_count`, `color_level`.
> - `HeatmapView` — **сетка карточек** (по 2–3 в ряд на iPhone). Каждая карточка:
>   название группы + количество подходов + цветовой индикатор.
> - Цветовая шкала (полуинтервалы):
>   - `[0, 5)` подходов — серый (нет/мало)
>   - `[5, 10)` — синий (норма)
>   - `[10, 20)` — зелёный (много)
>   - `[20, ∞)` — красный (перетрен)
> - Тёмная тема — приоритет.
>
> Unit-тесты: агрегация подходов, выбор цвета по количеству (граничные
> случаи 0, 4, 5, 9, 10, 19, 20, 100).
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 12 — Traffic Light (травмобезопасность)

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/TrafficLight/`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md` и `frontend/API_CONTRACT.md`. Не читай backend.
>
> Реализуй индикатор травмобезопасности:
> - `TrafficLightService` — эндпоинт, возвращающий число (отношение острой
>   нагрузки к хронической).
> - `TrafficLightVM` — state с числом и вычисленным уровнем.
> - Компонент `TrafficLightBanner` — цветной баннер в начале тренировки:
>   зелёный (норм), жёлтый (осторожно), красный (высокий риск).
>   Пороги — уточнить у человека (правило 5.7), если в контракте их нет.
> - Встраивается в `ActiveTrainingView` (Task 7a) в верхней части экрана.
>
> Unit-тесты: выбор уровня по числу.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task 13 — Защита активной тренировки (draft)

**Вход:** `AGENTS.md`. Бэкенд не читать.

**Разрешено:** `Core/Storage/DraftStorage.swift`, `Features/TrainingSession/`,
`App/SlogApp.swift`, `SlogTests/`.

**Промпт:**

> Прочитай `AGENTS.md`. Не читай backend.
>
> Добавь защиту от потери активной тренировки:
> - `Core/Storage/DraftStorage.swift` — сохранение/чтение JSON-черновика
>   активной тренировки в Documents directory. Actor-safe.
> - В `ActiveTrainingVM`: при каждом изменении (добавлен подход, удалён,
>   изменён вес) — автосохранение черновика (debounce 500мс).
> - При запуске приложения (в `SlogApp` или `MainTabView`): если черновик
>   существует и не старше 24 часов — показать `.alert` «Продолжить
>   тренировку?» с кнопками «Продолжить» / «Удалить черновик».
> - При успешном сохранении тренировки на сервере — черновик удаляется.
>
> Unit-тесты: сохранение/чтение/удаление черновика, восстановление состояния VM.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0.

---

## Task Final — Полировка и миграция строк

**Вход:** `AGENTS.md`. Бэкенд не читать.

**Промпт:**

> Прочитай `AGENTS.md`. Не читай backend. Пройди по всему `frontend/Slog/Slog/`:
> 1. Dark mode контраст на всех экранах.
> 2. Dynamic Type до `.accessibility3`.
> 3. Все списки имеют loading / empty / error.
> 4. Haptics на destructive actions.
> 5. Skeleton-загрузка на списках.
> 6. Отступы соответствуют `Theme`.
> 7. **Миграция UI-строк в `Resources/Localizable.xcstrings`**: все inline
>    русские строки заменены на ключи (`auth.login.button` → «Войти»),
>    язык по умолчанию — `ru`.
> 8. Accessibility label на иконках-кнопках.
> 9. Убраны `TODO`, `try!`, `fatalError` в не-`preconditionFailure` путях.
>
> Проверка: `xcodebuild build` + `xcodebuild test` exit 0. Никаких новых warnings.

---

## [Post-MVP] Интерактивная карта тела

Не входит в MVP. Требует:
- SVG-разбивку тела (передняя + задняя проекция) с отдельными `<path>`
  для каждой из 17 muscle_group.
- Конвертацию SVG-путей в SwiftUI `Path`.
- Маппинг `muscle_group_id → path`.

Можно взять данные из открытых проектов (react-body-highlighter, MIT).
Отдельная задача — после Task Final, если будет желание.

---

## Git-стратегия

- Один `main`.
- Человек коммитит после каждой успешной задачи:
  ```
  feat(ios): task N — <короткое описание>
  ```
- Commit message — на английском.