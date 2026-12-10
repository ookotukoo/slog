# TASKS.md — план работ по Slog iOS

Правила:
- **Одна задача = один сеанс агента.**
- Задача не считается выполненной, пока `xcodebuild build` не вернёт exit 0.
- Задачи выполняются строго по порядку. Не переходить к следующей, пока предыдущая зелёная.
- Человек коммитит результат после каждой задачи.
- Решение в `DECISIONS.md`.

---

## Task 0 — Извлечение API-контракта
**Статус:** ✅ Выполнено.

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
**Статус:** ✅ Выполнено.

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
**Статус:** ✅ Выполнено.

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
**Статус:** ✅ Выполнено.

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
**Статус:** ✅ Выполнено.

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
**Статус:** ✅ Выполнено.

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

## Task 5 — Calendar
**Статус:** ✅ Выполнено.

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Calendar/`.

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

## Task 6 — Day Detail & Training Detail
**Статус:** ✅ Выполнено.

**Вход:** `AGENTS.md`, `frontend/API_CONTRACT.md`. Бэкенд не читать.

**Разрешено:** `Features/Calendar/` (DayDetail + TrainingDetail).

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
**Статус:** ✅ Выполнено.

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

## Task 7 — Profile
**Статус:** ✅ Выполнено.

**Цель:** просмотр и редактирование профиля, хранение логина в `AuthSession`.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/Profile/` (новая папка)
- `frontend/Slog/Slog/Features/Settings/SettingsView.swift` (навигация на ProfileView + логин в шапке)
- `frontend/Slog/Slog/Features/Auth/AuthSession.swift` (login + Keychain)
- `frontend/Slog/Slog/Features/Auth/AuthService.swift` (при необходимости)
- `Core/Storage/` (только storage-ключ для логина, без изменения существующих типов)
- `SlogTests/ProfileTests.swift` (новый), `SlogTests/AuthTests.swift` (дополнить)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Реализуй экран профиля (просмотр и редактирование) и добавь хранение
логина в AuthSession (отложили в Task 4). Разрешено создавать/менять:
- frontend/Slog/Slog/Features/Profile/ (новая папка)
- frontend/Slog/Slog/Features/Settings/SettingsView.swift
- frontend/Slog/Slog/Features/Auth/AuthSession.swift
- frontend/Slog/Slog/Features/Auth/AuthService.swift (если нужно)
- Core/Storage/ (только storage-ключ для логина)
- SlogTests/ProfileTests.swift (новый)
- SlogTests/AuthTests.swift (дополнить)

Требования:

1. Хранение логина (в AuthSession):
   - AuthSession.login: String (пустая строка, если не знаем)
   - signIn(login:password:) — сохранить логин в Keychain
   - signUpCredentials — то же
   - При старте (init / восстановление) — прочитать логин из Keychain
   - signOut — удалить логин из Keychain вместе с токенами
   - KeychainStore/TokenStorage — методы для логина по аналогии с токенами
     (actor-safe)
   - Если пользователь вошёл до обновления (логина в Keychain нет) —
     login = пустая строка до следующего входа. Не угадывать.

2. ProfileService (протокол + live через APIClient из @Environment):
   - fetchProfile() async throws -> UserProfile (GET /user/)
   - updateProfile(_ profile: UserProfileInput) async throws -> UserProfile
     (PUT /user/, полная замена)

3. ProfileVM (@Observable @MainActor):
   - state: ViewState<UserProfile>
   - isEditing: Bool
   - form: UserProfileInput (черновик)
   - load() async, save() async, cancelEditing()
   - Валидация по контракту. Если правила совпадают с AuthValidator.Profile —
     переиспользуй. Иначе — отдельный ProfileValidator.

4. ProfileView (просмотр):
   - Шапка: имя + фамилия + логин (из AuthSession.login)
   - Поля (чтение): вес, рост, дата рождения (DateFormatter с локалью), пол
   - Кнопка "Редактировать" → режим редактирования

5. ProfileEditView (или inline-режим):
   - Поля: имя (.textContentType(.givenName)), фамилия (.familyName),
     вес (кг, .decimalPad), рост (см, .numberPad), дата рождения
     (DatePicker .date, in: ...Date()), пол (Picker/segmented — male/female)
   - Единицы измерения рядом (кг, см)
   - Кнопки "Сохранить" и "Отмена"
   - Валидация инлайн
   - Save disabled при пустых обязательных или loading
   - Успех: HapticEngine.success(), выход из режима, обновление
   - Ошибка: инлайн или .errorAlert

6. SettingsView:
   - Шапка профиля кликабельна → NavigationLink → ProfileView
   - Логин в шапке

7. Тесты:
   - ProfileVM: load → loaded / error → retry
   - save: успех → state обновился
   - save: ошибка → state не меняется, ошибка показана
   - Валидация: пустое имя, вес вне диапазона, будущая дата рождения
   - AuthSession: signIn сохраняет логин в Keychain, signOut очищает,
     init восстанавливает
   - UserProfileInput сериализация: все поля в PUT

Чего НЕ делать:
- Не трогать Features/Calendar/, Features/Shell/MainTabView.
- Не трогать Core/Models/, Core/Networking/.
- Не добавлять аватар / фото (нет в контракте).
- Не реализовывать смену пароля.

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj
-scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

В конце — changelog: эндпоинты, как хранишь логин в Keychain, edge cases
в тестах, что проверить в симуляторе.
```

## Task 7.1 — Mini-session
**Статус:** ✅ Выполнено.

```
**Критерий приёмки:** сборка + тесты exit 0. Ручная проверка: Settings → тап
на шапку → ProfileView → «Редактировать» → изменить → «Сохранить» → данные
обновились. Логин виден после перелогина.

Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Мини-задача к Task 7: принудительно русская локаль для всех
DateFormatter и Calendar-символов до Task Final (когда будет
Localizable.xcstrings и CFBundleLocalizations в Info.plist).

Проблема: даты в профиле и месяцы/дни недели в календаре отображаются
по-английски. Причина: проект использует GENERATE_INFOPLIST_FILE = YES
без CFBundleLocalizations, Xcode неявно ставит CFBundleDevelopmentRegion
= en, и iOS резолвит Locale.current = английский, даже если телефон
на другой локали. Схема Xcode и Info.plist язык не форсят.

Решение: временно зафиксировать ru_RU в одной точке — AppLocale.
В Task Final заменим на Locale.current после миграции на
Localizable.xcstrings и добавления CFBundleLocalizations = [ru, en].

Разрешено менять:
- frontend/Slog/Slog/Core/Config/ (или Core/UI/, где уже лежат
  конфиги) — создать AppLocale.swift
- frontend/Slog/Slog/Features/Profile/ProfileView.swift,
  ProfileEditView.swift, ProfileVM.swift, ProfileForm.swift —
  заменить Locale.current на AppLocale.current, DatePicker
  обернуть в .environment(\.locale, AppLocale.current)
- frontend/Slog/Slog/Features/Calendar/DayTitleFormatter.swift —
  заменить локаль
- frontend/Slog/Slog/Features/Calendar/CalendarVM.swift — если там
  есть форматирование месяцев/дней
- frontend/Slog/Slog/Features/Calendar/CalendarView.swift — если там
  monthSymbols / weekdaySymbols / firstWeekday берутся из
  Calendar.current, заменить на AppCalendar.current
- frontend/Slog/Slog/Features/Calendar/TrainingFormat.swift — если
  есть форматирование (числа, даты)
- frontend/Slog/Slog/Features/Calendar/TrainingMetricsView.swift —
  если там форматирование чисел через NumberFormatter
- SlogTests/ProfileTests.swift, SlogTests/CalendarTests.swift,
  SlogTests/DayDetailTests.swift — дополнить тестами локали

НЕ трогать:
- frontend/Slog/Slog/Core/Models/JSONCoding.swift — там
  Locale(identifier: "en_US_POSIX") стоит правильно (обязательно для
  стабильного парсинга ISO-8601). Оставить как есть.

Требования:

1. Создай в Core/Config (или рядом с AppConfig) файл AppLocale.swift:

   import Foundation

   // Временно: до Task Final приложение только на русском, а системная
   // локаль может резолвиться в английский из-за отсутствия
   // CFBundleLocalizations. После миграции в Localizable.xcstrings
   // заменить на .current.
   enum AppLocale {
       static let current = Locale(identifier: "ru_RU")
   }

   enum AppCalendar {
       static let current: Calendar = {
           var cal = Calendar(identifier: .gregorian)
           cal.locale = AppLocale.current
           return cal
       }()
   }

2. Везде, где создаётся DateFormatter для ОТОБРАЖЕНИЯ пользователю
   (не для парсинга JSON!) — dateFormatter.locale = AppLocale.current,
   а не .current. Найди через grep:
   grep -rn "Locale.current\|\.locale = " frontend/Slog/Slog/Features/
   Замени только в UI-форматтерах.

3. Везде, где используется Calendar.current для UI (месяцы, дни недели,
   firstWeekday, разбиение на дни) — заменить на AppCalendar.current.
   В частности в CalendarView, CalendarVM, DayTitleFormatter.

4. DatePicker в ProfileEditView: добавить
   .environment(\.locale, AppLocale.current)
   чтобы русские названия месяцев в пикере.

5. В TrainingFormat и TrainingMetricsView (если есть) — NumberFormatter
   для чисел тоже через AppLocale.current, чтобы десятичный разделитель
   был запятой (русская локаль), а не точкой.

6. Тесты:
   - ProfileTests: дата рождения содержит русский месяц в родительном
     падеже ("декабря", "января"), независимо от системной локали.
   - CalendarTests: заголовок месяца по-русски ("Декабрь 2026"),
     дни недели по-русски ("Пн", "Вт"...), firstWeekday = 2 (понедельник).
   - DayDetailTests: заголовок дня по-русски ("8 декабря 2026, вторник").
   - Тесты не должны зависеть от Locale.current — они проверяют
     AppLocale.

Чего НЕ делать:
- Не менять Info.plist и project.pbxproj (это делает человек в Task Final).
- Не мигрировать строки в Localizable.xcstrings (Task Final).
- Не трогать JSONCoding.swift и его en_US_POSIX.
- Не трогать другие Features (Auth, TrainingSession, Exercises,
  Templates, Analytics, Heatmap, TrafficLight, Settings).
- Не менять AppLocale.current во время выполнения.

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj
-scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' build
exit 0, затем xcodebuild test exit 0. Все старые тесты зелёные.

Changelog:
- список файлов, где заменил Locale.current/Calendar.current на
  AppLocale/AppCalendar;
- какие форматтеры оставил с en_US_POSIX (JSONCoding);
- что проверить в симуляторе: сменить системный язык симулятора
  на китайский или французский — даты в профиле и календаре должны
  остаться по-русски.
```

---

## Task 8 — Exercises Catalog

**Цель:** справочник упражнений (глобальные + пользовательские) с CRUD.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/Exercises/` (переписать `ExercisesView` из Task 4)
- `frontend/Slog/SlogTests/ExercisesTests.swift` (новый)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Реализуй справочник упражнений. Разрешено создавать/менять только
frontend/Slog/Slog/Features/Exercises/ и SlogTests/ExercisesTests.swift.
Если для UX нужен переиспользуемый компонент в Core/UI — не добавляй,
остановись и напиши в changelog, что именно нужно (как в Task 5).

Важно про существующий код (не пересоздавай):
- Модели Exercise, ExerciseInput, ExerciseType, ExerciseTypeInput,
  MuscleGroup, MuscleGroupCoefficient уже есть в Core/Models/ (Task 2).
  Не менять их. muscle_group_in_exercise — типизированная структура,
  состав и обязательность коэффициента — строго по контракту.
- ExercisesView.swift из Task 4 — существующий файл-заглушка, на тип
  ExercisesView ссылается Templates (иконка dumbbell, DECISIONS Task 4).
  Перепиши содержимое файла, но сохрани имя типа ExercisesView и
  способ открытия из Templates. Новый NavigationStack внутри
  ExercisesView не создавай — он уже в стеке Templates; навигация на
  CreateExerciseView и ExerciseDetailView — через NavigationLink/sheet
  в текущем стеке. Подвьюхи выноси в отдельные файлы, если нужно.
- Поле is_global — только если оно есть в контракте. Если в контракте
  его нет — стоп по §5.7 AGENTS.md.

Требования:

1. ExercisesService (протокол + live через APIClient из
   @Environment(\.apiClient)):
   - list() и/или list(search:) — по контракту. Если серверного поиска
     нет — list() возвращает всё, фильтрация и поиск локальные,
     debounce не нужен. Если серверный поиск есть — debounce 300 мс
     только для сетевого запроса.
   - create(_ input: ExerciseInput), update(_ input: ExerciseInput),
     delete(id:) — пути и методы строго по контракту.
   - Справочники типов упражнений (ExerciseType) и групп мышц
     (MuscleGroup) — отдельный справочный сервис в этой же папке
     Features/Exercises/. Core/ не трогать.
   - Если в контракте есть пагинация/сортировка — учесть, подход
     отметить в changelog (для MVP допустимо загрузить всё, если
     справочник небольшой).

2. ExercisesVM (@Observable @MainActor):
   - state: ViewState<[Exercise]>
   - searchText: String (debounce только если серверный поиск)
   - selectedMuscleGroupId: Int? — single-select фильтр
   - load() async — с loading-состоянием (первый вход, retry)
   - refresh() async — тихий, для pull-to-refresh: не переключает
     state в loading, при ошибке оставляет старые данные (как
     refreshCurrentMonth в Task 6.1)
   - Если фильтр/поиск не дал результатов при непустом исходном
     списке — это не empty, а отдельное состояние «Ничего не найдено»
     с кнопкой сброса фильтра.

3. ExercisesView (переписать содержимое существующего файла):
   - .searchable
   - chip-ряд фильтра по muscle_group (горизонтальный скролл,
     single-select, accessibility label на каждом чипе)
   - список карточек: название + тип + группы мышц
   - 4 состояния (loading / loaded / empty / error) + pull-to-refresh
   - «Ничего не найдено» при пустом результате фильтра
   - Кнопка "+" в навбаре → CreateExerciseView (accessibility label)
   - Global-упражнения (is_global = true, если поле есть в контракте)
     — только просмотр, без кнопок «Редактировать»/«Удалить».
     Пользовательские — редактирование и удаление.

4. CreateExerciseView / ExerciseDetailView:
   - Название, тип (Picker из ExerciseType), muscle_group_in_exercise
     (мультивыбор из MuscleGroup; коэффициент — по контракту)
   - Форма создания не показывает переключатель is_global
     (пользователь не создаёт global)
   - Валидация по контракту, инлайн-ошибки на русском
   - Успешное создание — HapticEngine.success()
   - Удаление — .alert с подтверждением, HapticEngine.warning(),
     путь DELETE строго по контракту
   - Числа (если есть коэффициент) — NumberFormatter через
     AppLocale.current (запятая как разделитель)

5. Тесты (SlogTests/ExercisesTests.swift):
   - Загрузка → loaded, ошибка → error → retry
   - Пустой список → empty
   - Фильтр по muscle_group (локальный и/или серверный — как решил)
   - Поиск (если локальный — граничные случаи: пустая строка,
     регистр, кириллица)
   - Создание → список обновился; удаление → список обновился
   - refresh() при ошибке не меняет state на .error, данные остаются
   - Если есть коэффициент в muscle_group_in_exercise — сериализация
     ExerciseInput в JSON (все поля, включая массив групп)

Чего НЕ делать:
- Не трогать другие Features (Templates, Calendar, TrainingSession,
  Auth, Settings), Core/Models/, Core/Networking/, Core/Storage/.
- Не реализовывать массовый импорт упражнений.
- Не менять модель Exercise и другие модели из Core/Models/.
- Не добавлять аватар/фото упражнения (нет в контракте).
- Не менять способ открытия ExercisesView из Templates.

Проверка (запускать из frontend/Slog/):
cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: эндпоинты (метод, путь, параметры),
как решил с поиском (локальный/серверный), как с пагинацией/
сортировкой (если есть), какие edge cases в тестах, что проверить
в симуляторе, нужна ли ручка, которой нет.
```

Возник вопрос относительно ручек изменения и удаления упражнений. Они были дописаны и отправлен дополнительный промпт:
```
Хорошо, что остановился по §5.7. Ручки теперь есть: человек обновил
openapi.json из актуального бэкенда и закоммитил. Бэкенд по-прежнему
не читать.

Продолжай Task 8 в этой же сессии, но сначала:

1. Открой Slog/openapi.json. Найди путь /exercise/{id}/ — там должны
   быть методы put и delete. Если их нет — стоп, в changelog.

2. Внеси эти ручки в frontend/API_CONTRACT.md (раздел 3, раздел 4 —
   только если появились новые DTO; одна строка в changelog контракта).
   Формат — как у остальных ручек. Коды статусов и схему ответа бери
   из openapi.json, не угадывай.

3. Затем продолжай Task 8 с уточнениями:
   - ExercisesService.update(id:input:) и delete(id:) — по путям
     и кодам из openapi.json.
   - ExerciseDetailView: у пользовательских — кнопки «Редактировать»
     и «Удалить» активны. Удаление — alert + HapticEngine.warning(),
     после успеха refresh() (не load(), чтобы не мигало).
     Редактирование — та же форма, что создание, с предзаполнением
     и вызовом update.
   - Global — только просмотр, кнопок нет; серверный 403 → AppError
     «Нельзя изменить системное упражнение», VM не падает.
   - Тесты: update успех/ошибка, delete успех/ошибка, 403 на global.
   - Core/UI не трогать — если нужен компонент, стоп + changelog.

Changelog по §8 AGENTS.md + отдельной строкой: «API_CONTRACT.md
обновлён: PUT/DELETE /exercise/{id}/ из openapi.json».

Проверка из frontend/Slog/: xcodebuild build exit 0, xcodebuild test
exit 0. Никаких новых warnings.
```

Для устранения бага с коэфициентом использования мышцы. Должно быть строго больше 0 и меньше или равно 1.
```
Task 8 принят. Осталась одна правка, бэкенд уже изменён человеком,
сессия живая — продолжай в ней.

Что изменилось: в схеме ExerciseInput/Exercise на бэкенде поле
coefficient теперь ограничено 0 <= coefficient <= 1. Раньше
проверялся только нижний предел.

Человек перегенерировал Slog/openapi.json из актуального бэкенда
и закоммитил. Бэкенд по-прежнему не читать.

Шаги:

1. Открой Slog/openapi.json. Найди schema с coefficient (в
   MuscleGroupCoefSchema или ExerciseInput — как называется по
   факту). Убедись, что там есть minimum: 0 и maximum: 1. Если
   maximum нет — стоп, напиши в changelog, что openapi.json не
   содержит ожидаемого ограничения, и жди.

2. Обнови frontend/API_CONTRACT.md:
   - В разделе 4 (DTO), у поля coefficient (MuscleGroupCoefSchema
     или как назван) — укажи диапазон: 0 <= coefficient <= 1.
     Если сейчас написано только >= 0 — поправь.
   - Одна строка в разделе 10 (Changelog контракта): дата,
     «coefficient: добавлено ограничение сверху <= 1 (из openapi.json)».

3. Обнови валидацию коэффициента в Features/Exercises/:
   - Где сейчас проверяется coefficient >= 0 — добавь проверку
     coefficient <= 1. Русское сообщение инлайн: «Коэффициент
     должен быть от 0 до 1».
   - Разбор ввода: и с запятой, и с точкой (CoefficientFormat
     уже умеет — переиспользуй).
   - Не менять модели Exercise/MuscleGroupCoefficient в
     Core/Models/ — ограничение живёт в валидации формы,
     не в модели.

4. Тесты в ExercisesTests.swift — добавь:
   - coefficient = 0 — валидно.
   - coefficient = 1 — валидно (новая верхняя граница).
   - coefficient = 1.01 — ошибка, запрос не отправляется.
   - coefficient = 1,5 (через запятую) — ошибка.
   - coefficient = -1 — ошибка (как было).
   - coefficient = пусто — поведение по контракту (если в openapi
     поле required — ошибка; если optional — не отправляется).
   - Ошибка валидации показывается инлайн, форма не отправляется.

Не делать в этом сеансе (отдельные задачи):
- AppError.forbidden для 403 (правка Core/Networking) — не трогай.
- Обязательность хотя бы одной группы мышц — оставь как есть.
- Вынос InlineFieldError в Core/UI — не трогай.
- TASKS.md — не трогай. Если он снова покажется изменённым
  в git — не коммить его и отметь в changelog.

Changelog по §8 AGENTS.md + отдельной строкой: «API_CONTRACT.md
обновлён: coefficient 0..1 из openapi.json. Валидация формы
дополнена верхней границей».

Проверка из frontend/Slog/: xcodebuild build exit 0, затем
xcodebuild test exit 0. Никаких новых warnings.
```

Новая задача: обнаружена некорректная формулировка + нужно обновить файл API_CONTRACT
```
Task 8 принят. Человек закрыл риск с тепловой картой: на бэкенде
схема для /analytics/musclemap/ теперь отдельная, coefficient в ней
без верхней границы (0 < coefficient, сумма долей х подходов).
MuscleGroupCoefSchema (вход упражнения) осталась 0 < k <= 1.
openapi.json перегенерирован и закоммичен человеком. Бэкенд
по-прежнему не читать.

Сделай в этом сеансе две вещи. DECISIONS.md НЕ трогай — человек
сам впишет блок. Task 9 не начинай.

1. Обнови frontend/API_CONTRACT.md:
   - Раздел 4 (DTO): добавь/поправь описание схемы для
     /analytics/musclemap/. coefficient (или как поле названо
     в openapi.json) — сумма, ограничения сверху нет, только
     > 0. Имя схемы возьми из openapi.json, не выдумывай.
   - Рядом с MuscleGroupCoefSchema добавь сноску: «не путать
     со схемой heatmap — там другая семантика, ограничение
     <= 1 не применяется».
   - Раздел 10 (Changelog контракта): строка — дата, «heatmap
     получил отдельную схему, coefficient без верхней границы».

2. Поправь текст ошибки валидации коэффициента в
   Features/Exercises/ExerciseFormVM.swift: сейчас «Коэффициент
   должен быть от 0 до 1», а валидация 0 < k <= 1. Замени на
   «Коэффициент должен быть больше 0 и не больше 1». Тест
   на текст ошибки обнови, если он проверяет строку.

Не делать:
- Не трогать Core/Models/, Core/Networking/, Core/UI/.
- Не трогать модели Exercise/MuscleGroupCoefficient.
- Не трогать TASKS.md и DECISIONS.md.
- Не начинать Task 9.

Проверка из frontend/Slog/: xcodebuild build exit 0, xcodebuild
test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: что изменил в контракте, какие тесты
обновил.
```

## Task 8.1 — Mini task

```
Прочитай AGENTS.md и frontend/DECISIONS.md. Не читай backend.
Task 8 закрыт. Это мини-задача 8.1 перед Task 9 — подготовка.

Задача: вынести ExercisesService и ExerciseCatalogService из
Features/Exercises/ в Core/, потому что в Task 9 (свободная
тренировка) появится второй потребитель — ExercisePickerView.
Держать кросс-фичевую зависимость TrainingSession → Exercises
не хотим.

Разрешено менять:
- frontend/Slog/Slog/Core/Services/ (новая папка)
- frontend/Slog/Slog/Features/Exercises/ (только импорты и точки
  использования сервисов, логику не трогать)
- SlogTests/ExercisesTests.swift (только обновить импорты, если
  нужно; тесты не переписывать)

Требования:

1. Создай папку Core/Services/ (если её нет).

2. Перенеси (удали из Features/Exercises/, создай в
   Core/Services/) — именно перенос, не копирование, чтобы не
   было двух одноимённых типов:
   - ExercisesService (протокол + live-реализация)
   - ExerciseCatalogService (протокол + live-реализация)

3. Оставь в Features/Exercises/ то, что относится к UI этой
   фичи: ExercisesVM, ExerciseFormVM, Views, ExerciseCard,
   MuscleGroupChipsView, CoefficientFormat, InlineFieldError —
   всё это не трогай (кроме импортов).

4. Обнови импорты в Features/Exercises/ там, где используются
   перенесённые сервисы. Типы и сигнатуры сервисов НЕ меняй —
   только путь файлов.

5. Если где-то ещё в проекте используются эти сервисы — обнови
   импорты там же (скорее всего нигде, но проверь grep'ом
   по ExercisesService и ExerciseCatalogService).

6. Не трогать Core/Models/, Core/Networking/, Core/UI/,
   Core/Storage/, Core/Config/, App/, Features/Calendar/,
   Features/TrainingSession/, Features/Shell/, Features/Auth/,
   Features/Profile/, Features/Templates/.

7. Проверка из frontend/Slog/:
   xcodebuild -project Slog.xcodeproj -scheme Slog
   -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
   exit 0, затем xcodebuild test exit 0. Никаких новых warnings.
   Все 223 теста должны остаться зелёными — это рефакторинг,
   поведение не меняется.

8. Не начинать Task 9. Не выносить ничего другого в Core/
   «за компанию». Только эти два сервиса.

Changelog по §8 AGENTS.md: список перенесённых файлов, обновлённые
импорты, что проверено (build, test, отсутствие новых warnings),
нужна ли ручка, которой нет (скорее всего нет).
```

**Критерий приёмки:** список упражнений с поиском и фильтром, создание
пользовательского упражнения, редактирование/удаление.

---

## Task 9 — Training Session (свободная тренировка)

**Цель:** создание свободной тренировки — запись подходов в реальном времени.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/TrainingSession/` (переписать `TrainingHomeView`,
  добавить `ActiveTrainingView`, `AddSetView`, `SaveTrainingView`)
- `SlogTests/TrainingSessionTests.swift` (новый)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend. Task 8 и 8.1 закрыты — начинаем Task 9.

Если в контексте сессии есть упоминания rest как Float, sRPE как
nil, поля «Длительность» в минутах или TextField для времени —
это устаревшие обсуждения, игнорируй. Актуальные решения ниже.

Реализуй создание свободной тренировки ЗА СЕГОДНЯ. Создание за
прошлую дату — Task 10, сейчас UI для него недоступен (кнопки в
календаре и DayDetail disabled), но VM должна быть готова к
параметру trainingDate и startTime: Date?.

Разрешено создавать/менять только:
- frontend/Slog/Slog/Features/TrainingSession/ (вся папка;
  переписать TrainingHomeView из Task 4, добавить
  ActiveTrainingView, ExercisePickerView, SaveTrainingSheet)
- frontend/Slog/Slog/Core/Config/AppConfig.swift (добавить
  секцию констант для тренировок)
- SlogTests/TrainingSessionTests.swift (новый файл)

Если для UX нужен переиспользуемый компонент в Core/UI —
не добавляй, стоп и changelog, что именно нужно.

Контекст (не переоткрывать):
- TrainingInput (отправка) и Training (ответ) уже есть в
  Core/Models/Calendar/. В TrainingInput есть time (Int, секунды)
  и rest (Int, секунды, > 0) в каждом подходе. Поля date НЕТ —
  дата идёт в URL. rest — именно Int, не Float.
- ExercisesService и ExerciseCatalogService — в Core/Services/
  (после 8.1). Features/Exercises/ НЕ трогать.
- APIClient — только через @Environment(\.apiClient).
- Числа для UI — через AppLocale.current (запятая), не
  Locale.current. JSONCoding с en_US_POSIX не трогать.
- AppError.forbidden в Core/Networking НЕТ. Серверный 403
  мапится в .server(message) — показывай как есть, не падай.
- Haptics: HapticEngine.impact(.medium) / .success() / .error().

1. AppConfig.swift (Core/Config/) — добавь секцию
   // MARK: - Тренировки:
   - static let shortTrainingThresholdMinutes = 10
   - static let minimumTrainingSeconds = 60
   Использовать эти константы, не хардкодить.

2. TrainingService (протокол + live через APIClient):
   - create(_ input: TrainingInput, date: Date) async throws ->
     Training. POST /calendar/{date}/ — дата в URL в формате
     YYYY-MM-DD (AppCalendar, ISO-8601 без долей), тело —
     TrainingInput (без date).
   - update/delete НЕ добавлять — Task 10.

3. ActiveTrainingVM (@Observable @MainActor):
   - init(trainingDate: Date) — дата параметризуется, не
     хардкодить «сегодня».
   - startTime: Date? — если
     AppCalendar.current.isDateInToday(trainingDate) →
     Date(), иначе nil. В Task 9 дата всегда сегодня, поэтому
     startTime всегда != nil, но код готов к nil (Task 10).
   - Состояние сессии: массив упражнений, для каждого — id,
     name, массив подходов. Подход: weight: Double,
     reps: Int, rest: Int (секунды), restTimerState
     (idle / running(startedAt: Date) / stopped(seconds: Int)),
     isCompleted: Bool.
   - При добавлении упражнения — ПУСТОЙ массив подходов
     (пользователь сам жмёт «+ подход»). Зафиксируй в changelog.
   - Локальный расчёт (§5.6): total_weight (сумма weight*reps
     по подходам с reps > 0), total_reps, sets_count,
     max_weight. Пересчёт на лету.
   - session_load и e1rm_daily локально НЕ считаем.
   - Методы: addExercise(_:), removeExercise(id:),
     addSet(exerciseId:), updateSet(exerciseId:setId:
     weight:reps:), removeSet(exerciseId:setId:),
     startRestTimer(exerciseId:setId:) — тап по галочке,
     stopRestTimer(exerciseId:setId:) — тап по бегущему
     таймеру.
   - save(sRPE: Int, comment: String?) async:
     * time = если пользователь правил пикер «Длительность» —
       из пикера (ЧЧ*3600 + ММ*60 + СС), иначе
       max(AppConfig.minimumTrainingSeconds,
           Int(Date().timeIntervalSince(startTime!)))
       (startTime в Task 9 всегда != nil).
     * собирает TrainingInput: упражнения с подходами
       (weight, reps, rest), расчётные поля (total_weight,
       total_reps, sets_count, max_weight), time, sRPE,
       comment.
     * вызывает TrainingService.create.
     * успех: state .loaded(Training), HapticEngine.success().
     * ошибка: state .error(AppError), данные сессии НЕ
       теряются, HapticEngine.error().
   - После ответа сервера — хранить серверную Training для
     показа расчётных полей из ответа, не «поправлять» ответ.

4. TrainingHomeView (переписать):
   - Две кнопки: «Свободная тренировка» (активна) и
     «Из шаблона» (disabled, «В разработке» — Task 10).
   - Если есть активная сессия (VM жива на уровне таба) —
     баннер «Продолжить тренировку» → ActiveTrainingView.
     Состояние сессии — в TrainingHomeVM или отдельном
     ActiveTrainingStore в Features/TrainingSession/,
     НЕ в TrainingHomeView и НЕ в SlogApp.
   - Тап «Свободная» → ActiveTrainingView через NavigationLink.

5. ActiveTrainingView:
   - Список упражнений раскрывающимися карточками.
   - В строке подхода: ВЕС (.decimalPad, крупный шрифт,
     «кг» рядом, парсинг «2,5» и «2.5» → 2.5, как в
     CoefficientFormat из Task 8), ПОВТОРЕНИЯ (.numberPad,
     крупный шрифт), и ОДИН элемент в двух состояниях —
     галочка / таймер:
     * Начальное состояние: галочка (checkmark.circle),
       нейтральная.
     * Тап по галочке → подход фиксируется (isCompleted =
       true), галочка исчезает, на её месте таймер 00:00,
       который СРАЗУ бежит (count-up, акцентный цвет,
       моноширинные цифры, подпись «Отдых», НЕ красный,
       НЕ мигает).
     * Пока таймер бежит — можно редактировать вес/повторения
       следующего подхода, добавлять упражнения. Таймер не
       блокирует UI.
     * Тап по бегущему таймеру → стоп, значение фиксируется
       как rest ЭТОГО подхода (Int, секунды, минимум 1,
       округление: 0.4 → 0, 0.5 → 1). Таймер остаётся в
       остановленном состоянии со значением.
   - Кнопки «+» / «−» рядом с весом (шаг 2.5 кг) и
     повторениями (шаг 1), минимум 48×48 pt. Высота полей —
     минимум 44 pt.
   - HapticEngine.impact(.medium) при фиксации подхода
     (тап по галочке).
   - Инлайн-сводка сверху: тоннаж, подходы, время (таймер
     тикает раз в секунду, только для UI; в сохранение идёт
     пересчёт в save()).
   - Кнопка «Завершить»: если в сессии нет ни одного подхода
     с reps > 0 — disabled с подсказкой «Добавьте хотя бы
     один подход». Иначе — тап: если таймер последнего
     подхода бежит, остановить и зафиксировать rest; открыть
     SaveTrainingSheet.
   - Кнопка «Свернуть» (не «Отмена») в навбаре слева →
     TrainingHomeView, состояние сессии сохраняется.
     Back-свайп — так же.

6. ExercisePickerView (в Features/TrainingSession/):
   - Список упражнений с поиском и фильтром по muscle_group.
   - Использовать ExercisesService и ExerciseCatalogService
     из Core/Services/. Features/Exercises/ НЕ трогать и
     НЕ импортировать оттуда ничего.
   - Тап на упражнение → добавляет в сессию, sheet
     закрывается (минимум тапов). Мультивыбор не делаем.
   - Empty/error — EmptyStateView / ErrorView из Core/UI.

7. SaveTrainingSheet (sheet):
   - Сверху сводка (тоннаж, подходы, упражнения, время).
   - Поле «Длительность» — триколоночный wheel-пикер
     ЧЧ:ММ:СС (как в будильнике iOS):
     * HStack с тремя Picker(.wheel): часы 0–23, минуты 0–59,
       секунды 0–59. Ширина колонки ~60, высота контейнера
       216. Разделители ":" между колонками. Числа
       String(format: "%02d", value).
     * Показывается ТОЛЬКО если startTime != nil и
       actualTime < AppConfig.shortTrainingThresholdMinutes *
       60. С предупреждением «Тренировка короче 10 минут —
       проверьте время».
     * Если startTime == nil (Task 10) — пикер показывается
       всегда, без предупреждения. В Task 9 это не
       активируется.
     * Предзаполнение: разложить actualTime на ЧЧ/ММ/СС.
     * Если пользователь не менял пикер → time =
       max(60, actualTime). Если менял → time = ЧЧ*3600 +
       ММ*60 + СС, валидация >= 60.
     * Если время >= 10 мин — пикера нет, time из таймера.
   - sRPE: wheel 1–10, ОБЯЗАТЕЛЕН, без предвыбора (пустой
     сегмент «—» сверху или без значения). «Сохранить»
     disabled, пока не выбран. Подпись «Насколько тяжело
     было? (1 — легко, 10 — тяжело)».
   - Комментарий: TextEditor, minHeight ~80, placeholder
     «Как прошло? (необязательно)». Клавиатура не перекрывает
     поле (safeAreaInset или ScrollView).
   - Кнопки: «Сохранить» (disabled при loading или невалидных
     данных) и «Отмена» (закрывает шит без потери сессии).
   - Успех: HapticEngine.success(), шит закрывается, сессия
     очищается, возврат на TrainingHomeView (НЕ в календарь).
   - Ошибка: .errorAlert с retry, шит НЕ закрывается, sRPE,
     комментарий и сессия не теряются. HapticEngine.error().

8. Тесты (SlogTests/TrainingSessionTests.swift):
   - Локальные расчёты: total_weight, total_reps, sets_count,
     max_weight при добавлении/удалении/изменении подходов.
     Граничные: 0 подходов, 1 подход, несколько упражнений,
     подход с reps = 0 (не идёт в total_reps и тоннаж —
     зафиксируй правило).
   - Парсинг десятичных: «2,5» и «2.5» → 2.5, «0,5» и «0.5» →
     0.5.
   - Таймер отдыха: тап по галочке → состояние running; тап
     по бегущему → stopped, rest зафиксирован (Int, секунды);
     rest < 1 сек → 1; несколько подходов с разными паузами →
     у каждого свой rest; «Завершить» при бегущем таймере →
     rest зафиксирован. Округление: 0.4 → 0 (но минимум 1),
     0.5 → 1, 1.5 → 2.
   - time: замокай startTime, проверь, что save() отправляет
     Int(Date().timeIntervalSince(startTime)) при
     actualTime >= 10 мин. При actualTime < 10 мин без правки
     пикера → max(60, actualTime). С правкой пикера → из
     пикера.
   - Сериализация TrainingInput в JSON: расчётные поля
     отправляются, sRPE отправляется (всегда Int), time
     отправляется, date в теле НЕТ.
   - save(): успех → state .loaded(Training),
     HapticEngine.success. Ошибка → state .error(AppError),
     данные сессии не потеряны.
   - «Сохранить» disabled, пока sRPE не выбран.
   - «Сохранить» disabled, если time из пикера < 60.

Чего НЕ делать:
- Не реализовывать выбор из шаблона (Task 10).
- Не реализовывать редактирование существующей тренировки
  (Task 10).
- Не реализовывать создание за прошлую дату в UI (Task 10).
  VM готова (trainingDate, startTime: Date?), но UI для
  этого не активируется.
- Не реализовывать sRPE/комментарий в TrainingDetailView
  (Task 10).
- Не реализовывать ручной ввод rest (MM:SS wheel) — это
  Task 10 для сценария прошлой даты.
- Не трогать Features/Calendar/, Features/Exercises/,
  Features/Auth/, Features/Profile/, Features/Shell/.
- Не трогать Core/Models/, Core/Networking/, Core/Storage/,
  Core/Services/ (сервисы только используем).
- Не реализовывать draft-защиту на диск (Task 15).
- Не чинить AppError.forbidden.
- Не выносить InlineFieldError в Core/UI — если нужен,
  дублируй локально в Features/TrainingSession/.

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: эндпоинт и формат даты в URL, как
считаешь расчётные поля (правило для reps=0), как отправляешь
time (три случая: >= 10 мин, < 10 мин без правки, < 10 мин
с правкой), механика таймера отдыха (галочка → старт → тап
→ стоп → rest), как решил с пустым массивом подходов при
добавлении упражнения, как решил с ExercisePickerView
(sheet), с SaveTrainingSheet (sheet), что проверить в
симуляторе, нужна ли ручка, которой нет.
```

## Task 9.1 - Correction of completed works (Mini-Task)

```
Правки по Task 9 после ручной проверки. Разрешено менять:
- frontend/Slog/Slog/Features/TrainingSession/ (вся папка)
- frontend/Slog/Slog/Features/Shell/MainTabView.swift (ТОЛЬКО
  добавить .onChange(of: selectedTab), больше ничего)
- SlogTests/TrainingSessionTests.swift (обновить/дополнить)

Core/Models/, Core/Networking/, Core/Storage/, Core/Services/,
Features/Calendar/, Features/Exercises/, Features/Auth/,
Features/Profile/ не трогать.

1. ActiveTrainingView:
   - Убрать кнопку «+» (добавление упражнения) из правого
     верхнего угла навбара.
   - На её место — кнопка-корзина (trash) для удаления ТЕКУЩЕЙ
     тренировки. Тап → .alert подтверждения: заголовок
     «Удалить тренировку?», сообщение «Данные будут потеряны»,
     кнопки «Отмена» (cancel) и «Удалить» (destructive).
     При подтверждении: HapticEngine.warning(), полная очистка
     сессии, возврат на TrainingHomeView в состоянии А (две
     кнопки, без баннера «Продолжить»).
   - Свайп на подходах (нативный .swipeActions в List) —
     ОСТАВИТЬ.
   - Корзина для упражнения в карточке — ОСТАВИТЬ (уже есть).
   - Убрать кастомный свайп от левого края для «Свернуть».
     Оставить только кнопку «Свернуть» в навбаре.

2. NumericStepperField (вес/повторения):
   - Шаг веса: изменить с 2.5 на 1.0. Шаг повторений: 1
     (без изменений).
   - Обнуление поля при фокусе: если значение 0 (дефолт) —
     при получении фокуса стереть (показать пустое поле).
     Если значение != 0 — не стирать, пользователь правит сам.
     При потере фокуса с пустым полем — вернуть 0.
     Без флагов isDefault, только по значению.

3. Таймер отдыха в SetRowView:
   - Заменить статичный акцентный цвет на пульсацию:
     opacity 1.0 ↔ 0.6, цикл ~1.5 сек, .easeInOut,
     .repeatForever(autoreverses: true). Цвет остаётся
     акцентным. НЕ красный, НЕ мигание (не резкое вкл/выкл).

4. TrainingHomeView — три состояния:
   - А. Нет активной сессии, нет только что сохранённой:
     «Начните тренировку» + иконка + две кнопки
     («Свободная тренировка», «Из шаблона» disabled).
   - Б. Есть активная (незавершённая) сессия:
     «Начните тренировку» и иконка СКРЫТЫ. Показать ТОЛЬКО
     одну кнопку «Открыть текущую тренировку» (без «Свободная»,
     без «Из шаблона»). Корзины на этом экране НЕТ.
   - В. Только что сохранённая тренировка (в этой сессии
     приложения): карточка «Тренировка сохранена» (значения
     из серверного ответа) + кнопки «Свободная тренировка»,
     «Из шаблона» disabled.
   - Карточка «Тренировка сохранена» сбрасывается при УХОДЕ
     С ТАБА «Тренировка» (переключение на другой таб и обратно).
     Не сбрасывается при push в ActiveTrainingView.
   - Если пользователь в состоянии В нажимает «Свободная» —
     открывается ActiveTrainingView, карточка «Тренировка
     сохранена» скрывается (но не удаляется из памяти до
     ухода с таба — при возврате из ActiveTrainingView карточка
     снова видна, если ещё не уходили с таба).

5. MainTabView:
   - Добавить .onChange(of: selectedTab) (или как у вас
     называется selection в TabView): при уходе с таба
     «Тренировка» на любой другой — сбросить карточку
     «Тренировка сохранена» в TrainingHomeVM (lastSavedTraining
     = nil).
   - ТОЛЬКО это. Ничего больше в MainTabView не менять.

6. SaveTrainingSheet:
   - Если внутри шита есть карточка/секция «Тренировка
     сохранена» — убрать. Карточка теперь только в
     TrainingHomeView (состояние В).

7. Тесты (SlogTests/TrainingSessionTests.swift):
   - Удаление текущей тренировки через корзину: сессия
     очищается, state возвращается в исходное.
   - TrainingHomeView три состояния: А (пусто), Б (активная
     сессия → только «Открыть текущую»), В (сохранённая →
     карточка + две кнопки).
   - Сброс lastSavedTraining при смене таба (если VM
     позволяет замокать — проверь метод сброса).
   - NumericStepperField: шаг веса 1.0, шаг повторений 1.
   - Обнуление: фокус на 0 → пусто; фокус на 5 → остаётся 5;
     потеря фокуса с пустым → 0.
   - Пульсация — визуальный тест, в unit-тестах не проверяем.

Не делать:
- Не реализовывать Task 10 (TrainingDetailView — редактирование,
  перенос кнопок, алерт «Отменить изменения?»). Это
  откладывается, зафиксировано в DECISIONS.md.
- Не трогать Core/Models/ (rest — Int, time — Int).
- Не трогать Core/Networking/ (AppError.forbidden — техдолг).
- Не трогать Features/Calendar/.
- Не выносить parseWeight и MuscleGroupChipsView в Core/ —
  техдолг, при третьем потребителе.
- Не менять навигацию (navigationDestination(isPresented:)),
  кроме удаления кастомного свайпа.

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: что изменил в каждом файле, как
реализовал три состояния TrainingHomeView, как сбрасывается
карточка при смене таба, какие тесты добавил, что проверить
в симуляторе (удаление тренировки, три состояния, шаг веса 1,
пульсация, обнуление поля, возврат с другого таба — карточки
нет).
```

Были обнаружены 2 бага (Кнопка «Завершить» перекрывает поля ввода при
появлении клавиатуры и В алерте удаления упражнения длинное название
попадает в текст кнопки, кнопка растягивается), промпт для их устранения:
```
Два бага по Task 9 после ручной проверки. Разрешено менять
только Features/TrainingSession/ (ActiveTrainingView.swift,
SetRowView.swift, и файлы, где лежит .alert удаления
упражнения). Core/ и другие фичи не трогать.

Баг 1. Кнопка «Завершить» перекрывает поля ввода при
появлении клавиатуры.
Причина: кнопка лежит в том же скроллящемся контейнере, что
и поля, и при появлении клавиатуры уезжает вверх.
Исправление:
- Вынести кнопку «Завершить» из ScrollView/List в
  .safeAreaInset(edge: .bottom) на ActiveTrainingView.
  Кнопка прибита к низу, клавиатура поднимает сам инсет,
  поля скроллятся под кнопкой и не перекрываются.
- Фон кнопки — .bar или .regularMaterial, чтобы поля
  под ней не просвечивали.
- Кнопка «Добавить упражнение» (если она внизу списка) —
  тоже вынести в тот же safeAreaInset или оставить в
  скролле, но убедиться, что она не перекрывает поля.
- Проверить: тап в поле веса → клавиатура → «Завершить»
  остаётся внизу, поля не перекрыты, скролл работает.

Баг 2. В алерте удаления упражнения длинное название
попадает в текст кнопки, кнопка растягивается.
Исправление:
- Заголовок алерта: «Удалить упражнение?»
- message: ««\(exercise.name)» и все его подходы будут
  удалены.» (название в теле, не в кнопке).
- Кнопки: «Отмена» (.cancel) и «Удалить» (.destructive) —
  короткие, стандартные.
- То же правило для алерта удаления подхода (если там
  название подхода в кнопке — убрать, оставить «Удалить»).

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog: как вынес «Завершить» в safeAreaInset, как
переписал алерты, что проверить в симуляторе (клавиатура +
«Завершить», длинное название в алерте).
```


**Критерий приёмки:** запуск свободной тренировки, добавление упражнений,
запись подходов с весами, сохранение на бэкенд. Ручная проверка — записать
2-3 подхода, сохранить, увидеть тренировку в календаре.

---

## Task 10 — Training Session (по шаблону)

**Цель:** создание тренировки из шаблона + редактирование существующих.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/TrainingSession/` (дополнить)
- `frontend/Slog/Slog/Features/Calendar/CalendarView.swift` (переход на
  редактирование из DayDetail)
- `SlogTests/TrainingSessionTests.swift` (дополнить)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Добавь два сценария в TrainingSession:

1. Создание из шаблона:
   - В TrainingHomeView кнопка "Из шаблона" — активна
   - TemplatePickerView — список шаблонов пользователя (GET /template/)
   - Тап на шаблон → создаёт ActiveTrainingVM с упражнениями из details
     шаблона, подходы пустые для заполнения
   - Дальше — как свободная (Task 9)

2. Редактирование существующей тренировки:
   - TrainingDetailView → "Редактировать" (сейчас заглушка) →
     открывает ActiveTrainingVM в режиме редактирования (с загруженными
     данными существующей тренировки)
   - Сохранение: PUT /calendar/{date}/{id} (если есть в контракте)
   - При успехе — обновить DayDetail

Разрешено менять:
- frontend/Slog/Slog/Features/TrainingSession/
- frontend/Slog/Slog/Features/Calendar/CalendarView.swift (только переход
  на edit-режим из DayDetail)
- frontend/Slog/Slog/Features/Calendar/TrainingDetailView.swift (кнопка
  "Редактировать" → не заглушка)
- SlogTests/TrainingSessionTests.swift

Требования:

- TrainingService: добавить createFromTemplate(template:date:) и
  updateTraining(id:input:)
- ActiveTrainingVM: поддержка режима редактирования (init с готовым
  Training)
- Тесты: загрузка шаблона в VM, сохранение изменений (PUT)

Чего НЕ делать:
- Не трогать другие Features, Core, Auth.
- Не реализовывать управление шаблонами (Task 11).

Проверка: xcodebuild build + test exit 0.

Changelog: как работает edit-режим, что проверить.
```

**Критерий приёмки:** создание тренировки из шаблона, редактирование
существующей тренировки (прошлой даты — тоже).

---

## Task 11 — Templates Management

**Цель:** CRUD шаблонов тренировок.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/Templates/` (переписать `TemplatesView`)
- `SlogTests/TemplatesTests.swift` (новый)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Реализуй управление шаблонами. Разрешено менять только
Features/Templates/ и SlogTests/TemplatesTests.swift.

1. TemplatesService:
   - list (GET /template/)
   - create / update / delete
   - getById если нужно

2. TemplatesVM, TemplatesListView (переписать из Task 4):
   - Список шаблонов с названием, кол-вом упражнений
   - Pull-to-refresh, 4 состояния
   - "+" в навбаре → TemplateEditView
   - Сохранить кнопку-гантель в навбаре (переход на ExercisesView из Task 4)

3. TemplateEditView:
   - Название шаблона
   - Список упражнений (как в ActiveTrainingView, но с planned sets/reps/weight)
   - Добавление упражнений из справочника
   - Валидация по контракту
   - Сохранение через PUT/POST

4. Тесты:
   - Загрузка / создание / редактирование / удаление шаблона
   - Сериализация details

Чего НЕ делать:
- Не трогать TrainingSession, Calendar, Auth, Core.

Проверка: xcodebuild build + test exit 0.

Changelog: эндпоинты, что проверить.
```

**Критерий приёмки:** CRUD шаблонов, создание нового шаблона с упражнениями.

---

## Task 12 — Analytics (e1RM графики, детектор плато)

**Цель:** графики e1RM по упражнению, прогресс последней тренировки, детектор плато.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/Analytics/` (переписать `AnalyticsHomeView`,
  `AnalyticsChartsView`)
- `SlogTests/AnalyticsTests.swift` (новый)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Реализуй аналитику. Разрешено менять только Features/Analytics/ и
SlogTests/AnalyticsTests.swift.

1. AnalyticsService:
   - e1rm_daily по exercise_id и диапазону дат (GET /e1rm/...)
   - прогресс последней тренировки (CalendarOutWithProgressSchema.progress)
   - детектор плато (если есть ручка) — если нет, стоп по §5.7

2. AnalyticsVM:
   - выбор упражнения (picker)
   - выбор диапазона (7/30/90 дней)
   - state: ViewState<[E1RMRecord]>
   - прогресс последней тренировки — отдельная секция

3. AnalyticsChartsView:
   - Swift Charts: линейный график e1RM по датам
   - При пустом массиве — empty state
   - "Прогресс последней тренировки": если progress не пуст —
     список приростов "Жим лёжа +3 кг"
   - Детектор плато: если ручка отдаёт признак — показать предупреждение

4. AnalyticsHomeView (переписать из Task 4):
   - Три строки: "Графики прогресса" → AnalyticsChartsView,
     "Нагрузка по мышцам" → HeatmapView (Task 13),
     "Светофор нагрузки" → TrafficLightView (Task 14)

5. Тесты:
   - парсинг progress
   - парсинг e1rm
   - выбор диапазона

Чего НЕ делать:
- Не реализовывать Heatmap / Traffic Light (Task 13, 14).
- Не трогать другие Features.

Проверка: xcodebuild build + test exit 0.
```

**Критерий приёмки:** график e1RM по выбранному упражнению, прогресс
последней тренировки.

---

## Task 13 — Heatmap / Balance

**Цель:** тепловая карта нагрузки за 7 дней по группам мышц.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/Heatmap/` (переписать `HeatmapView`)
- `SlogTests/HeatmapTests.swift` (новый)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Реализуй тепловую карту за 7 дней. Разрешено менять только
Features/Heatmap/ и SlogTests/HeatmapTests.swift.

1. HeatmapService:
   - если есть ручка — использовать
   - если нет — агрегировать подходы по muscle_group за 7 дней из
     GET /calendar/?date_from=...&date_to=... + training_details

2. HeatmapVM:
   - state: ViewState<[MuscleGroupLoad]>
   - MuscleGroupLoad: muscle_group_id, name, sets_count, color_level

3. HeatmapView:
   - Сетка карточек 2–3 в ряд (зависит от iPhone SE / Pro Max)
   - Каждая карточка: название группы + количество подходов + цвет
   - Цветовая шкала (полуинтервалы):
     [0, 5) серый, [5, 10) синий, [10, 20) зелёный, [20, ∞) красный
   - Тёмная тема — приоритет

4. Тесты:
   - агрегация подходов
   - цвет по количеству (граничные случаи 0, 4, 5, 9, 10, 19, 20, 100)
   - пустой список

Чего НЕ делать:
- Не реализовывать интерактивную карту тела (Post-MVP).
- Не трогать другие Features.

Проверка: xcodebuild build + test exit 0.
```

**Критерий приёмки:** сетка карточек по группам мышц с цветовым
индикатором, данные за последние 7 дней.

---

## Task 14 — Traffic Light

**Цель:** индикатор травмобезопасности (acute/chronic) перед тренировкой.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`, `frontend/API_CONTRACT.md`.

**Разрешено:**
- `frontend/Slog/Slog/Features/TrafficLight/` (переписать `TrafficLightView`)
- `frontend/Slog/Slog/Features/TrainingSession/ActiveTrainingView.swift`
  (встроить баннер)
- `SlogTests/TrafficLightTests.swift` (новый)

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md и frontend/API_CONTRACT.md.
Не читай backend.

Реализуй индикатор травмобезопасности. Разрешено менять только
Features/TrafficLight/, ActiveTrainingView.swift и SlogTests/TrafficLightTests.swift.

1. TrafficLightService:
   - ручка возвращает число (отношение острой нагрузки к хронической)
   - если порогов в контракте нет — стоп по §5.7, спросить человека

2. TrafficLightVM:
   - state: ViewState<TrafficLightLevel>
   - level: .green / .yellow / .red / .unknown

3. TrafficLightView (отдельный экран из Analytics):
   - число + уровень + объяснение
   - рекомендации по уровню

4. TrafficLightBanner (компонент):
   - цветной баннер в начале ActiveTrainingView
   - зелёный (норм), жёлтый (осторожно), красный (высокий риск)
   - компактный, не занимает много места

5. Тесты:
   - выбор уровня по числу (граничные значения)

Чего НЕ делать:
- Не трогать другие Features (кроме ActiveTrainingView для баннера).

Проверка: xcodebuild build + test exit 0.
```

**Критерий приёмки:** баннер в начале тренировки, отдельный экран в
Аналитике.

---

## Task 15 — Draft Protection

**Цель:** защита активной тренировки от потери при закрытии приложения.

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`.

**Разрешено:**
- `frontend/Slog/Slog/Core/Storage/DraftStorage.swift` (новый)
- `frontend/Slog/Slog/Features/TrainingSession/ActiveTrainingVM.swift`
- `frontend/Slog/Slog/App/SlogApp.swift` (показ alert при старте)
- `SlogTests/DraftStorageTests.swift` (новый)

**Промпт:**

```
Прочитай AGENTS.md и frontend/DECISIONS.md. Не читай backend.

Добавь защиту от потери активной тренировки:

1. Core/Storage/DraftStorage.swift:
   - actor, сохранение/чтение/удаление JSON-черновика активной тренировки
   - Documents directory
   - struct с полями: startTime, exercises, comment
   - кодирование через JSONCoding

2. ActiveTrainingVM:
   - При каждом изменении (add/update/remove подход, add/remove упражнение,
     изменение комментария) — автосохранение черновика с debounce 500мс
   - При успешном сохранении тренировки на сервере — черновик удаляется
   - При старте VM в режиме создания (не редактирования) — проверка
     черновика, восстановление state

3. SlogApp:
   - При старте приложения, если черновик существует и не старше 24 часов —
     показать .alert "Продолжить тренировку?" с кнопками "Продолжить" /
     "Удалить черновик"
   - "Продолжить" → восстановление и переход в ActiveTrainingView
   - "Удалить" → удаление черновика

4. Тесты:
   - сохранение / чтение / удаление черновика
   - восстановление состояния VM из черновика
   - черновик старше 24 часов не восстанавливается
   - успешное сохранение тренировки удаляет черновик

Чего НЕ делать:
- Не реализовывать offline-режим, синхронизацию, SwiftData.
- Не трогать другие Features.

Проверка: xcodebuild build + test exit 0.
```

**Критерий приёмки:** записал 2 подхода → убил приложение → запустил →
получил алерт «Продолжить?» → восстановил данные.

---

## Task Final — Полировка + миграция строк

**Вход:** `AGENTS.md`, `frontend/DECISIONS.md`.

**Промпт:**

```
Прочитай AGENTS.md и frontend/DECISIONS.md. Не читай backend.
Пройди по всему frontend/Slog/Slog/:

1. Dark mode контраст на всех экранах (приоритет)
2. Dynamic Type до .accessibility3
3. Все списки: loading / empty / error
4. Haptics на destructive actions
5. Skeleton-загрузка на списках (использовать SkeletonListView)
6. Отступы соответствуют Theme
7. Миграция UI-строк в Resources/Localizable.xcstrings:
   все inline-русские строки → ключи (auth.login.button → "Войти"),
   язык по умолчанию — ru
8. Accessibility label на иконках-кнопках
9. Убрать TODO, try!, fatalError в не-preconditionFailure путях
10. UI-тесты: убрать SlogUITests из схемы, если ещё там (если решено
    не использовать)

Проверка: xcodebuild build + test exit 0. Никаких новых warnings.
```

---

## [Post-MVP] Интерактивная карта тела

Не входит в MVP. Требует:
- SVG-разбивку тела (передняя + задняя проекция) с отдельными `<path>`
  для каждой из 17 muscle_group.
- Конвертацию SVG-путей в SwiftUI `Path`.
- Маппинг `muscle_group_id → path`.

Можно взять данные из открытых проектов (react-body-highlighter, MIT).
Отдельная задача после Task Final.

---

## Git-стратегия

- Один `main`, работа на ветке `feature/ios-mvp`.
- Человек коммитит после каждой успешной задачи:
  ```
  feat(ios): task N — <короткое описание>
  ```
- Commit message — на английском.