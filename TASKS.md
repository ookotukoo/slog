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
Не читай backend. Task 9 закрыт — начинаем Task 10.

Task 10 объединяет три вещи:
1. Создание тренировки из шаблона.
2. Редактирование существующей тренировки (включая sRPE,
   комментарий, время, rest).
3. Активация создания тренировки за прошлую дату из DayDetailView.

Разрешено создавать/менять:
- frontend/Slog/Slog/Features/TrainingSession/ (вся папка;
  дополнить ActiveTrainingVM, TrainingService,
  TrainingHomeView, добавить TemplatePickerView)
- frontend/Slog/Slog/Core/Services/TemplatesService.swift
  (новый файл; сразу в Core, потому что в Task 11 будет
  второй потребитель)
- frontend/Slog/Slog/Features/Calendar/CalendarView.swift
  (только переход на редактирование из DayDetail, если
  понадобится)
- frontend/Slog/Slog/Features/Calendar/DayDetailView.swift
  (кнопка «Создать тренировку» становится активной,
  переход в ActiveTrainingView с trainingDate = выбранная
  дата)
- frontend/Slog/Slog/Features/Calendar/TrainingDetailView.swift
  (кнопки «Редактировать»/«Удалить», sRPE, комментарий)
- SlogTests/TrainingSessionTests.swift (дополнить)
- SlogTests/DayDetailTests.swift (дополнить, если нужно)

Если для UX нужен компонент в Core/UI — не добавляй,
стоп и changelog.

Контекст из Task 9 (не переоткрывать):
- ActiveTrainingVM уже принимает trainingDate: Date и
  хранит startTime: Date? (Date() если сегодня, nil иначе).
  В Task 9 UI для startTime == nil не активировался —
  теперь активируется.
- TrainingService.create(_ input: TrainingInput, date: Date)
  → POST /calendar/{date}/, ответ TrainingWithProgress,
  наружу training.
- TrainingHomeVM: screen = start / activeSession / saved(Training).
  Сессия переживает переключение табов.
- SaveTrainingSheet: пикер ЧЧ:ММ:СС (wheel) для time,
  sRPE wheel 1–10 обязателен, comment TextEditor.
- rest: таймер (галочка → старт → тап → стоп → rest в
  секундах, min 1).
- AppConfig: shortTrainingThresholdMinutes = 10,
  minimumTrainingSeconds = 60.
- AppLocale.current = ru_RU, AppCalendar.current.
- AppError.forbidden нет, 403 → .server(message).
- Модели TrainingTemplate, TrainingTemplateSummary,
  TemplateExercise, Training, TrainingInput уже есть в
  Core/Models/. Не трогать.

1. TemplatesService (Core/Services/TemplatesService.swift):
   - Протокол + live через APIClient.
   - list() async throws -> [TrainingTemplateSummary] —
     GET /template/ (по контракту).
   - get(id:) async throws -> TrainingTemplate — если нужен
     для деталей шаблона (details с упражнениями).
   - create/update/delete — НЕ добавлять, это Task 11.

2. TrainingService — дополнить:
   - update(id: Int, date: Date, input: TrainingInput)
     async throws -> Training — PUT /calendar/{date}/{id}
     (метод, путь, тело, ответ — строго по контракту и
     openapi.json; ответ может быть Training или
     TrainingWithProgress — проверь и используй фактический).
   - createFromTemplate(template: TrainingTemplate, date:
     Date, ...) — если по контракту есть отдельная ручка,
     используй её. Если нет — собирай TrainingInput локально
     из template.details и вызывай create(). Зафиксируй
     решение в changelog.

3. ActiveTrainingVM — режим редактирования:
   - Новый init(editing training: Training) — trainingDate
     из training.date, startTime = nil, упражнения и подходы
     загружены из training.training_details (вес, reps, rest,
     номера подходов), sRPE и comment из training.
   - Режим: enum Mode { case create, edit(trainingId: Int) }.
   - При edit: time инициализируется из training.time
     (пикер ЧЧ:ММ:СС предзаполнен), startTime = nil.
   - save() при edit вызывает TrainingService.update,
     при create — TrainingService.create.
   - При edit: rest в подходах показывается и редактируется
     (поле MM:SS, wheel: минуты 0–59, секунды 0–59, min 1).
     Таймер отдыха в режиме редактирования НЕ используется
     (прошлая тренировка, замерять нечего).
   - При create: rest замеряется таймером (как в Task 9).
   - sRPE и comment: в режиме edit загружаются из training,
     редактируются в SaveTrainingSheet (или на экране
     редактирования — см. п.6). В режиме create — как в
     Task 9.

4. TemplatePickerView (в Features/TrainingSession/):
   - Список шаблонов через TemplatesService.list().
   - Каждая строка: название, количество упражнений.
   - Тап на шаблон → загрузить TrainingTemplate.get(id:)
     (если list() не отдаёт details) → создать
     ActiveTrainingVM в режиме create с упражнениями из
     template.details. Подходы: если в шаблоне есть
     planned reps/weight (ExerciseTemplateSchema) —
     предзаполнить ими первый подход каждого упражнения,
     иначе пустой массив. Зафиксируй решение в changelog.
   - Пустой список шаблонов — EmptyStateView с текстом
     «Нет шаблонов» и кнопкой «Создать шаблон» (disabled,
     Task 11).
   - Ошибка — ErrorView с retry.

5. TrainingHomeView:
   - Кнопка «Из шаблона» становится активной. Тап →
     TemplatePickerView (sheet или push — реши).
   - После выбора шаблона → ActiveTrainingView в режиме
     create (как свободная тренировка, но с упражнениями
     из шаблона).

6. TrainingDetailView (Features/Calendar/) — режимы
   просмотра и редактирования:
   - Просмотр (по умолчанию):
     * Список упражнений с подходами (вес × повторения,
       rest если есть), сводка (тоннаж, подходы, время),
       sRPE и comment — показывать если есть.
     * Правый верхний угол навбара — «Редактировать»
       (кнопка, не внизу).
     * Кнопки «Удалить» внизу НЕТ.
   - Редактирование (после тапа «Редактировать»):
     * Открывается форма: упражнения/подходы редактируются
       (вес, reps, rest через MM:SS wheel), время через
       пикер ЧЧ:ММ:СС (предзаполнен текущим time), sRPE
       (wheel 1–10), comment (TextEditor).
     * Левый верхний угол — «Вернуться назад» (кнопка
       навбара). Тап → .alert «Отменить изменения?»
       с кнопками «Продолжить редактирование» (.cancel,
       нативная) и «Выйти без сохранения» (.destructive).
     * Правый верхний угол — галочка «Сохранить».
     * Внизу — кнопка «Удалить» (.destructive, красная),
       удаляет ВСЮ тренировку (DELETE /calendar/{date}/{id}),
       .alert подтверждения, HapticEngine.warning(), после —
       возврат в DayDetailView, список обновился через
       refresh (не load).
     * После успешного сохранения (PUT) — вернуться в режим
       просмотра с обновлёнными данными (из ответа сервера),
       HapticEngine.success.
     * При ошибке сохранения — .errorAlert с retry, остаёмся
       в режиме редактирования, данные не теряются.

7. DayDetailView:
   - Кнопка «Создать тренировку» (сейчас disabled) —
     становится активной. Тап → ActiveTrainingView с
     trainingDate = выбранная дата, режим create,
     startTime = nil (сценарий Б из Task 9).
   - После сохранения — возврат в DayDetailView, список
     обновился через refresh.

8. SaveTrainingSheet — дополнить для режима edit:
   - При edit: time из пикера ЧЧ:ММ:СС (предзаполнен),
     rest из полей MM:SS подходов, sRPE и comment из формы.
   - При create: как в Task 9.
   - Кнопка «Сохранить» disabled при невалидных данных
     (time < 60, sRPE не выбран, rest < 1 в любом подходе).

9. Тесты:
   - TemplatesService.list() → [TrainingTemplateSummary],
     ошибка → AppError.
   - TemplatePickerView: пустой список, ошибка, выбор
     шаблона → VM в режиме create с упражнениями из
     details.
   - ActiveTrainingVM.init(editing:): загрузка упражнений,
     подходов, rest, sRPE, comment, time из training.
   - save() в режиме edit → PUT с правильным id и date,
     ответ обновляет состояние.
   - save() в режиме create (из шаблона) → POST.
   - rest в режиме edit: поле MM:SS, валидация min 1,
     сериализация в TrainingInput.
   - time в режиме edit: пикер предзаполнен, изменение
     уходит в PUT.
   - sRPE и comment в edit: загрузка, изменение,
     сериализация.
   - Режим просмотра TrainingDetailView: sRPE и comment
     показываются если есть.
   - «Отменить изменения?»: cancel → остаёмся, destructive
     → выходим без сохранения.
   - «Удалить» в edit → DELETE, возврат в DayDetail,
     список обновился (refresh).

Чего НЕ делать:
- Не реализовывать управление шаблонами (CRUD шаблонов —
  Task 11). Только list() и get() для выбора.
- Не реализовывать draft-защиту (Task 15).
- Не чинить AppError.forbidden (техдолг).
- Не выносить parseWeight и MuscleGroupChipsView в Core/
  (техдолг).
- Не реализовывать один активный таймер отдыха (отложено).
- Не трогать Core/Models/, Core/Networking/, Core/Storage/.
- Не трогать Features/Exercises/, Features/Auth/,
  Features/Profile/, Features/Shell/ (кроме случая, если
  для TemplatePickerView нужен push из TrainingHomeView —
  тогда минимальная правка).

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: эндпоинты (create, update,
template list/get), как собрал TrainingInput из шаблона
(предзаполнение подходов), как работает режим edit
(загрузка, rest MM:SS, time пикер, sRPE/comment),
как реализованы кнопки в TrainingDetailView (навбар,
алерт «Отменить изменения?», удаление внизу), какие
тесты, что проверить в симуляторе, нужна ли ручка,
которой нет.
```

**Возник вопрос:
В строке пикера нужно «название + количество упражнений», но GET /user/trainingtemplates/
(TrainingTemplateSummary) отдаёт только {id, name}. GET /trainingtemplate/fid}/ нет - детали только
из GET /trainingtemplate/all/ (там name + details). Как грузить пикер?**

**Промпт ответ:**
```
Решение: грузить all() одним запросом (как вариант 1),
но в строке показывать ТОЛЬКО название шаблона, без
количества упражнений. Количество — излишне, убираем.

TemplatesService:
- all() async throws -> [TrainingTemplate] — GET
  /trainingtemplate/all/. Используется в TemplatePickerView.
- list() async throws -> [TrainingTemplateSummary] — GET
  /user/trainingtemplates/. Оставить в сервисе, но в Task 10
  UI не использует (Task 11).
- get(id:) НЕ добавлять.

TemplatePickerView:
- Грузит all() одним запросом при открытии.
- Строка: только name (без счётчика упражнений).
- Тап → сразу TrainingTemplate с details, второй запрос
  не нужен, ActiveTrainingVM создаётся из details.
- Loading / empty / error — стандартные состояния
  (SkeletonListView / EmptyStateView / ErrorView из
  Core/UI).

В changelog: почему all() вместо list()+get(), почему
без счётчика упражнений, что list() оставлен для Task 11.
```

**Возник 2 вопрос:
В шаблоне у каждого упражнения массив sets (approach_number, weight, repetitions, rest), а не одно «плановое» значение. Как предзаполнять сессию?**

**Промпт ответ:**
```
Решение: вариант 1 (все подходы шаблона).

При создании тренировки из шаблона:
- Каждый подход шаблона (ExerciseTemplateSchema.sets)
  превращается в отдельный SessionSet с weight и
  repetitions из шаблона.
- approach_number пересчитывается с 1 (служебное,
  не показывается пользователю как поле).
- rest из шаблона НЕ берём — замеряется таймером
  (как в Task 9). Если таймер не запускали — rest = 1.
- Подходы создаются в состоянии «не отмечен»,
  таймер idle. Пользователь отмечает галочкой по мере
  выполнения.
- Если у упражнения в шаблоне 0 подходов (не должно
  быть, но на всякий случай) — создать пустой массив,
  пользователь жмёт «+ Подход».

Про создание шаблона (минимум 1 подход, значения по
умолчанию approach_number=1, weight=0, repetitions=0,
rest=0) — это Task 11, не Task 10. В Task 10 шаблон
уже существует с подходами, мы их только загружаем.

В changelog: как предзаполняются подходы, что rest
из шаблона не берётся, что approach_number
пересчитывается.
```

**Возник вопрос:
Режимы просмотр/редактирование, алерт «Отменить изменения?», удаление+refresh и показ данных из ответа PUT нужно покрыть тестами, значит нужен VM. DayDetailVM.swift и новые файлы в Calendar/ в списке разрешённых нет. Куда положить?**

**Промпт:**
```
Решение: вариант 1. Новый файл
Features/Calendar/TrainingDetailVM.swift — разрешён
(расширение списка разрешённых файлов Task 10,
обосновано необходимостью тестов экрана).

TrainingDetailVM:
- @Observable @MainActor final class.
- Режим: enum Mode { case view, edit }.
- state: ViewState<Training> (или TrainingWithProgress —
  по факту ответа).
- Алерты: showDiscardAlert: Bool (для «Отменить
  изменения?»), showDeleteAlert: Bool.
- save() — вызывает ActiveTrainingVM(editing:).save()
  или TrainingService.update, обновляет state из ответа
  PUT (показываем серверные значения, не локальные).
- delete() — вызывает DayDetailVM.delete (или
  TrainingService.delete напрямую, если DayDetailVM
  не даёт нужного API), после успеха — сигнал
  DayDetailVM.refresh() (или возврат с флагом
  needsRefresh, как в Task 6.1).
- discardChanges() — сброс режима edit без сохранения.
- DayDetailVM НЕ менять (кроме, если нужно добавить
  метод refresh — тогда минимальная правка, отметить
  в changelog).

TrainingDetailView:
- Тонкая View, принимает @Bindable var vm:
  TrainingDetailVM.
- Вся логика режимов, алертов, save/delete — в VM.
- Тесты — на TrainingDetailVM в
  SlogTests/DayDetailTests.swift (или новый
  TrainingDetailTests.swift, если так чище —
  реши и зафиксируй).

В changelog: почему TrainingDetailVM в Calendar/,
что изменил в DayDetailVM (если что-то), где тесты.
```

**Проблемы, с которыми столкнулся при тестировании:
1. Таймер не идёт при создании из DayDetail на сегодня;
2. Выбор «свободная / из шаблона» при создании из DayDetail;
3. Вопрос агента про «+» в CalendarView.**

**Промпт ответ:**
```
Правки по Task 10 после ручной проверки. Разрешено менять:
- frontend/Slog/Slog/Features/TrainingSession/
- frontend/Slog/Slog/Features/Calendar/CalendarView.swift
  (только подключение «+» к созданию — см. п.2)
- frontend/Slog/Slog/Features/Calendar/DayDetailView.swift
- frontend/Slog/Slog/Features/Calendar/TrainingDetailView.swift
  (если нужно для п.1)
- SlogTests/TrainingSessionTests.swift,
  SlogTests/DayDetailTests.swift (обновить/дополнить)

1. Баг: таймер не идёт при создании тренировки на СЕГОДНЯ
   из DayDetailView.
   Причина: в Task 10 было решено «создание из DayDetail
   даже за сегодня — без таймера». Это неверно.
   Правило: startTime = Date() если
   AppCalendar.current.isDateInToday(trainingDate),
   независимо от точки входа (TrainingHomeView или
   DayDetailView). startTime = nil только если дата
   не сегодня. То же для создания из шаблона.
   Если пользователь вносит сегодняшнюю тренировку
   задним числом — он поправит время в пикере
   SaveTrainingSheet (пикер показывается и при
   time < 10 мин, и при startTime == nil).

2. Создание тренировки из DayDetailView — выбор
   «Свободная / Из шаблона», как на TrainingHomeView.
   - Новый компонент TrainingCreateChoiceSheet
     (в Features/TrainingSession/): .confirmationDialog
     с двумя кнопками «Свободная тренировка» и
     «Из шаблона».
   - DayDetailView: тап «+» в навбаре или «Создать
     тренировку» в empty state → TrainingCreateChoiceSheet
     с trainingDate = выбранная дата. Выбор:
     * «Свободная» → ActiveTrainingView в режиме create
       с trainingDate.
     * «Из шаблона» → TemplatePickerView → выбор
       шаблона → ActiveTrainingView в режиме create
       с trainingDate и упражнениями из шаблона.
   - «Из шаблона» не блокируется на уровне диалога:
     если шаблонов нет, TemplatePickerView покажет
     пустое состояние «Нет шаблонов».
   - CalendarView: «+» в навбаре (сейчас ведёт на
     заглушку «В разработке») → тот же
     TrainingCreateChoiceSheet с trainingDate = сегодня
     (или выбранная в календаре дата, если есть
     selectedDate; если нет — сегодня). Использовать
     тот же компонент, не дублировать логику.
   - После сохранения — возврат в DayDetailView или
     CalendarView (откуда пришли), refresh.

3. Тесты:
   - startTime = Date() для trainingDate = сегодня,
     независимо от точки входа (DayDetailView,
     CalendarView, TrainingHomeView).
   - startTime = nil для trainingDate = прошлая дата.
   - TrainingCreateChoiceSheet: выбор «Свободная» →
     ActiveTrainingView create; «Из шаблона» →
     TemplatePickerView.
   - CalendarView «+» → TrainingCreateChoiceSheet
     (если тестируется на уровне VM — иначе
     зафиксировать в changelog, что только сборка).

В changelog: как исправил startTime (единое правило
isDateInToday), как реализовал TrainingCreateChoiceSheet
(общий для DayDetail и Calendar), что проверить
в симуляторе (таймер при создании на сегодня из
DayDetail и Calendar, выбор свободная/из шаблона).
```

**Возникла проблема с модальным окном при создании тренировки из календаря.**

Промпт правка:
```
Правка по Task 10 после ручной проверки. Разрешено менять:
- frontend/Slog/Slog/Features/TrainingSession/
  (TrainingCreateChoiceSheet.swift → переписать)
- frontend/Slog/Slog/Features/Calendar/DayDetailView.swift,
  CalendarView.swift (только если меняется способ
  вызова — сам вызов остаётся)
- SlogTests/TrainingSessionTests.swift (обновить, если
  нужно)

Проблема: TrainingCreateChoiceSheet реализован как
.confirmationDialog (action sheet снизу, «язычок»).
Для выбора «Свободная / Из шаблона» это выглядит
неуместно, особенно для прошлых дней.

Требование: заменить на центральный модальный overlay
(баннер поверх всего, затемнение фона), как кастомный
алерт.

Реализация:
- Новый компонент TrainingCreateChoiceOverlay
  (в Features/TrainingSession/, заменить
  TrainingCreateChoiceSheet или переписать его).
- ZStack поверх экрана:
  * затемнение: Color.black.opacity(0.4), игнорирует
    safe area, перехватывает тапы (onTapGesture →
    закрыть без выбора);
  * центральная карточка: RoundedRectangle (радиус 16),
    фон .regularMaterial или системный, padding 24;
  * заголовок «Новая тренировка» (headline);
  * подзаголовок с датой (subheadline, .secondary) —
    формат как в DayTitleFormatter;
  * две кнопки в столбик:
    - «Свободная тренировка» (borderedProminent,
      акцентная, полная ширина);
    - «Из шаблона» (bordered, полная ширина).
- Тап по затемнённому фону → закрыть overlay без
  выбора (onDismiss).
- Анимация появления: opacity 0 → 1, scale 0.95 → 1.0,
  .easeOut, 0.2 сек. Закрытие: opacity 1 → 0, 0.15 сек.
- Accessibility:
  * на карточке .accessibilityAddTraits(.isModal);
  * фоновый контент (за затемнением) — скрыть от
    VoiceOver через .accessibilityHidden(true);
  * фокус на первую кнопку при появлении
    (@AccessibilityFocusState);
  * кнопки с accessibilityLabel, если текст не
    очевиден.
- Вызов: DayDetailView и CalendarView показывают
  overlay через @State (showCreateChoice: Bool) или
  через VM TrainingCreateFlow. Способ — как удобнее,
  но не .sheet и не .confirmationDialog.
- После выбора «Свободная» → закрыть overlay →
  ActiveTrainingView (create). «Из шаблона» → закрыть
  overlay → TemplatePickerView → после выбора шаблона
  → ActiveTrainingView (create). Логика
  TrainingCreateFlow сохраняется, меняется только
  визуальный контейнер.

Тесты:
- TrainingCreateFlow: выбор «Свободная» / «Из шаблона» /
  закрытие по фону (dismiss без выбора) — на уровне VM
  (если overlay тестируется через VM). Если overlay —
  чисто View, зафиксировать в changelog, что только
  сборка.

В changelog: как реализован overlay (ZStack,
затемнение, карточка), как работает
tap-outside-to-dismiss, что с accessibility,
что проверить в симуляторе (тёмная тема, Dynamic
Type, VoiceOver — хотя бы базово).
```

**Модальное окно выглядит ненативно. Принято решение изменить его.**

**Промпт**

```
Правка по Task 10. Разрешено менять:
- frontend/Slog/Slog/Features/TrainingSession/
  (TrainingCreateChoiceSheet.swift и TrainingCreateFlow.swift,
  если нужно)
- frontend/Slog/Slog/Features/Calendar/DayDetailView.swift,
  CalendarView.swift (только способ показа — сам вызов
  остаётся)
- SlogTests/TrainingSessionTests.swift (обновить, если
  нужно)

Проблема: TrainingCreateChoiceSheet реализован как
кастомный overlay — выглядит ненативно (не как системный
алерт iOS).

Требование: заменить на системный .alert с тремя
кнопками. Никакого кастомного overlay, ZStack,
затемнения, анимаций — только .alert.

Реализация:
- В DayDetailView и CalendarView: @State
  showCreateChoice: Bool (или через TrainingCreateFlow,
  как удобнее — главное, не кастомный overlay).
- .alert("Новая тренировка", isPresented: $showCreateChoice,
  presenting: trainingDate) { date in
    Button("Свободная тренировка") { ... }
    Button("Из шаблона") { ... }
    Button("Отмена", role: .cancel) { }
  } message: { date in
    Text("Выберите тип тренировки на \(форматированная
    дата)")  // дата через DayTitleFormatter или
    // аналогичный форматтер, AppLocale
  }
- «Свободная тренировка» → закрыть алерт →
  ActiveTrainingView (create) с trainingDate.
- «Из шаблона» → закрыть алерт → TemplatePickerView
  → после выбора шаблона → ActiveTrainingView
  (create) с trainingDate и упражнениями из шаблона.
- «Отмена» (.cancel) → закрыть, ничего не делать.
- Логика TrainingCreateFlow сохраняется, меняется
  только визуальный контейнер (alert вместо overlay).
- Удалить TrainingCreateChoiceSheet.swift (или
  переписать его как обёртку над .alert, если так
  чище — реши и зафиксируй).
- Кастомный overlay (ZStack, затемнение, карточка,
  анимация) — удалить полностью.

Тесты:
- TrainingCreateFlow: выбор «Свободная» / «Из шаблона»
  / «Отмена» (dismiss без выбора) — на уровне VM.
- Если алерт — чисто View-обёртка, зафиксировать
  в changelog, что только сборка подтверждает
  показ.

В changelog: как заменил overlay на .alert, какие
кнопки (три, с «Отмена»), что проверить в симуляторе
(алерт на сегодня и прошлой дате, обе кнопки,
«Отмена»).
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
Не читай backend. Task 10 закрыт — начинаем Task 11.

Реализуй управление шаблонами тренировок (CRUD). Список
шаблонов уже используется в Task 10 для пикера, но UI
управления (создание, редактирование, удаление) — это
Task 11. Просмотра шаблона НЕТ — только список и
редактирование.

Разрешено создавать/менять:
- frontend/Slog/Slog/Features/Templates/ (вся папка;
  переписать TemplatesView из Task 4, добавить
  TemplateEditView, TemplatesVM, TemplateEditVM и
  вспомогательные)
- frontend/Slog/Slog/Core/Services/TemplatesService.swift
  (ДОПОЛНИТЬ методами create/update/delete; all() и
  list() уже есть из Task 10 — не пересоздавать)
- SlogTests/TemplatesTests.swift (новый файл)

Если для UX нужен компонент в Core/UI — не добавляй,
стоп и changelog.

Контекст из Task 10 (не переоткрывать):
- TemplatesService в Core/Services/ уже имеет:
  * all() async throws -> [TrainingTemplate] — GET
    /trainingtemplate/all/.
  * list() async throws -> [TrainingTemplateSummary] —
    GET /user/trainingtemplates/.
  * get(id:) НЕ добавлять — ручки нет.
- Модели TrainingTemplate, TrainingTemplateInput,
  TrainingTemplateSummary, TemplateExercise уже есть
  в Core/Models/. Не трогать. details — типизированная
  структура (ExerciseTemplateSchema → TemplateExercise
  с approach_number, weight, repetitions, rest).
- ExercisesService (Core/Services/) — для выбора
  упражнений при создании шаблона.
- APIClient — только через @Environment(\.apiClient).
- AppLocale.current = ru_RU, AppCalendar.current.
- AppError.forbidden нет, 403 → .server(message).
- Haptics: HapticEngine.success/warning/error.

0. Проверь API_CONTRACT.md на наличие POST / PUT /
   DELETE для шаблонов:
   - Если ручки есть — используй их (пути, тела,
     ответы — строго по контракту).
   - Если ручек нет — СТОП по §5.7 AGENTS.md. Напиши
     в changelog: «Для Task 11 нужна ручка X: что
     принимает, что возвращает, зачем». Не угадывай
     пути, не лезь в backend.

1. TemplatesService — дополнить:
   - create(_ input: TrainingTemplateInput) async throws
     -> TrainingTemplate — POST по контракту.
   - update(_ input: TrainingTemplateInput) async throws
     -> TrainingTemplate — PUT по контракту (id в теле
     или в URL — по контракту).
   - delete(id: Int) async throws — DELETE по контракту.
   - list() и all() не трогать.

2. TemplatesVM (@Observable @MainActor):
   - state: ViewState<[TrainingTemplateSummary]>
   - load() async — с loading (первый вход, retry)
   - refresh() async — тихий, для pull-to-refresh
     (не переключает state в loading, при ошибке
     оставляет данные)
   - delete(template:) async — удаление, после успеха
     refresh(), HapticEngine.warning()
   - Если список пуст — empty state с кнопкой
     «Создать шаблон».

3. TemplatesView (переписать из Task 4):
   - Список шаблонов: название, количество упражнений
     (из details.count, если list() отдаёт; если нет —
     загрузить all() для счётчика, реши и зафиксируй).
   - Pull-to-refresh, 4 состояния (loading / loaded /
     empty / error).
   - «+» в навбаре → TemplateEditView (create).
   - Тап на шаблон → TemplateEditView (edit) с
     загруженными данными. ПРОСМОТРА НЕТ.
   - Свайп влево на строке → «Удалить» (destructive),
     алерт подтверждения, HapticEngine.warning(),
     refresh после успеха. Это единственное место
     удаления из списка.
   - Кнопка-гантель в навбаре (если была в Task 4) —
     переход на ExercisesView, оставить.

4. TemplateEditVM (@Observable @MainActor):
   - mode: create / edit(templateId: Int)
   - name: String
   - exercises: [TemplateExercise] (planned подходы)
   - load() async для edit — загрузить шаблон (через
     all() + фильтр по id; list() без details, если
     понадобится — реши и зафиксируй).
   - addExercise(_ exercise: Exercise) — добавить
     упражнение с одним planned подходом по умолчанию:
     approach_number = 1, weight = 0, repetitions = 1,
     rest = 1. (repetitions и rest — минимум 1,
     Pydantic не принимает 0; weight = 0 допустим.)
   - removeExercise(id:)
   - addSet(exerciseId:) — добавить planned подход
     (approach_number = следующий, weight/reps/rest
     копировать с предыдущего или 0/1/1 — реши).
   - updateSet(exerciseId:setId:weight:repetitions:rest:)
   - removeSet(exerciseId:setId:)
   - save() async — валидация, create или update,
     HapticEngine.success, при ошибке — .errorAlert
     с retry, данные не теряются.
   - delete() async — удаление в режиме edit,
     HapticEngine.warning, после успеха — сигнал
     TemplatesVM.refresh() и возврат в список.
   - Валидация: name не пустое, хотя бы 1 упражнение,
     у каждого упражнения хотя бы 1 подход,
     repetitions >= 1, rest >= 1 (weight >= 0).
     Если контракт требует больше — по контракту.
   - Есть изменения / нет изменений — сравнение по
     значению (name, exercises, подходы), как в
     TrainingDetailVM из Task 10.

5. TemplateEditView:
   - Название (TextField).
   - Список упражнений: название, planned подходы
     (вес, повторения, rest). Для каждого подхода:
     weight (.decimalPad, кг), repetitions (.numberPad,
     мин 1), rest (.numberPad, секунды, мин 1).
   - «Добавить упражнение» → ExercisePickerView.
     Переиспользовать ExercisePickerView из
     TrainingSession/ нельзя (кросс-фичевая
     зависимость). Варианты:
     * создать свой ExercisePickerView в
       Features/Templates/ (дублирование, но чисто);
     * вынести ExercisePickerView в Core/ (правка
       за пределами Task 11 — стоп и changelog);
     * переиспользовать через @Environment, если
       уже так сделано (маловероятно).
     Реши и зафиксируй в changelog. Я за свой
     ExercisePickerView в Features/Templates/ с
     переиспользованием ExercisesService из
     Core/Services/.
   - «+ подход» для каждого упражнения.
   - Свайп на подходе → удалить (если > 1 подхода;
     последний подход удалить нельзя — минимум 1).
   - Свайп на упражнении → удалить (если > 1
     упражнения; последнее нельзя — минимум 1).
   - Навбар: левый верхний — «Назад». Без изменений →
     сразу возврат в TemplatesView. С изменениями →
     .alert «Отменить изменения?» с кнопками
     «Продолжить редактирование» (.cancel, нативная)
     и «Выйти без сохранения» (.destructive).
     Второй — сброс формы, возврат в список, экран
     не закрывается (как в TrainingDetailVM).
   - Навбар: правый верхний — галочка «Сохранить»,
     disabled при loading или невалидных данных.
   - Внизу — «Удалить шаблон» (destructive, красная),
     ТОЛЬКО в режиме edit (в create нет). .alert
     подтверждения «Удалить шаблон?», HapticEngine.warning,
     после успеха — возврат в TemplatesView, refresh.
   - HapticEngine.success при сохранении, возврат в
     TemplatesView, refresh.

6. Тесты (SlogTests/TemplatesTests.swift):
   - TemplatesService: create/update/delete через
     подменённую сеть (пути, тела, ответы).
   - TemplatesVM: load → loaded, empty, error → retry;
     delete → refresh, ошибка → данные не потеряны.
   - TemplateEditVM: create → save → POST, список
     обновился; edit → load → save → PUT; валидация
     (пустое имя, 0 упражнений, 0 подходов,
     repetitions = 0, rest = 0, repetitions = 1,
     rest = 1 — валидно).
   - addExercise: предзаполнение approach_number = 1,
     weight = 0, repetitions = 1, rest = 1.
   - addSet: копирование с предыдущего или 0/1/1
     (зафиксируй правило).
   - removeSet/removeExercise: нельзя удалить
     последний.
   - «Есть изменения»: сравнение по значению,
     «Назад» без изменений → сразу список, с
     изменениями → алерт.
   - delete в edit → возврат в список, refresh.
   - Сериализация TrainingTemplateInput в JSON:
     details с planned подходами (approach_number,
     weight, repetitions, rest >= 1).

Чего НЕ делать:
- Не реализовывать Analytics, Heatmap, TrafficLight
  (Task 12–14).
- Не трогать Features/TrainingSession/,
  Features/Calendar/, Features/Auth/,
  Features/Profile/, Features/Shell/.
- Не трогать Core/Models/, Core/Networking/,
  Core/Storage/.
- Не трогать all() и list() в TemplatesService.
- Не реализовывать get(id:) для шаблона.
- Не делать просмотр шаблона — только список и
  редактирование.
- Не чинить AppError.forbidden.
- Не выносить parseWeight/MuscleGroupChipsView в
  Core/.

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: эндпоинты (create/update/
delete — или стоп по §5.7), как загружается шаблон
для edit, как реализован ExercisePickerView (свой
или вынос в Core), правило addSet (копирование или
0/1/1), валидация (repetitions/rest >= 1), что
проверить в симуляторе, нужна ли ручка.
```

## Правки к задаче 11 + мини-задача

**Промпт**
```
Правки по Task 11 после ручной проверки. Разрешено менять
только frontend/Slog/Slog/Features/Templates/ и
SlogTests/TemplatesTests.swift.

Проблема: при создании шаблона поля подхода предзаполнены
дефолтами, и пользователю приходится стирать, чтобы
ввести своё.

Требование: при создании подхода все три поля пустые.
Обязательны к заполнению только repetitions и rest
(>= 1). weight может остаться пустым — при сохранении
пустота превращается в 0. Баннер и подсветка — только
для repetitions и rest.

1. TemplateExerciseDraft (UI-модель):
   - weight: Double? — опциональный, при создании nil.
     Пустой weight допустим, при сохранении nil → 0.
   - repetitions: Int? — опциональный в UI, при создании
     nil. Обязателен при сохранении (>= 1).
   - rest: Int? — опциональный в UI, при создании nil.
     Обязателен при сохранении (>= 1).
   - Новое упражнение → один подход: все три = nil.
   - addSet(exerciseId:): копирует значения с предыдущего
     подхода, включая nil (если предыдущий weight nil —
     новый nil; если repetitions nil — новый nil; и т.д.).
   - Конвертация в TrainingTemplateInput: только после
     валидации repetitions и rest. weight: nil → 0,
     non-nil → значение (округление до сотых).

2. TemplateNumberField:
   - Все три поля могут быть пустыми (placeholder пустой
     или «—»).
   - При вводе значение появляется, при очистке — nil.
   - Для repetitions и rest: при пустом поле — красная
     рамка (подсветка), потому что обязательны.
   - Для weight: при пустом поле — БЕЗ подсветки
     (пустой weight допустим).

3. Валидация при «Сохранить»:
   - Проверка: у каждого подхода repetitions != nil
     и >= 1, rest != nil и >= 1. weight не проверяется
     на заполненность (nil → 0).
   - Если repetitions или rest пусты:
     * «Сохранить» disabled;
     * баннер сверху формы (над списком упражнений):
       «Заполните повторения и отдых» — появляется,
       когда есть пустые reps/rest, исчезает, когда
       всё заполнено. Стиль: жёлтый/оранжевый фон,
       иконка exclamationmark.triangle.
     * подсветка: красная рамка (overlay
       RoundedRectangle stroke .red, lineWidth 1.5)
       вокруг полей repetitions и rest, у которых
       nil.
   - Вес: если пуст — при сохранении уходит 0, никакой
     ошибки и подсветки.

4. Не трогать:
   - Валидацию name (не пустое, ≤ 50 символов).
   - Валидацию weight >= 0 (когда заполнен).
   - Копирование в addSet (копирует все три, включая nil).
   - Удаление последнего подхода/упражнения (нельзя).
   - «Есть изменения», «Назад» с алертом, «Удалить
     шаблон» внизу — оставить.

5. Тесты (TemplatesTests.swift):
   - Новое упражнение → один подход: weight = nil,
     repetitions = nil, rest = nil.
   - addSet: предыдущий (62.5, 5, 90) → копирует;
     предыдущий (nil, nil, nil) → все nil;
     предыдущий (62.5, nil, 90) → weight и rest
     скопированы, repetitions nil.
   - Валидация: repetitions = nil → ошибка, rest = nil
     → ошибка, repetitions = 0 → ошибка, rest = 0 →
     ошибка. weight = nil + repetitions = 5 + rest = 90
     → валидно.
   - Конвертация в TrainingTemplateInput: weight = nil
     → 0; weight = 62.5 → 62.5; repetitions/rest
     non-nil.
   - «Сохранить» disabled при пустых repetitions или
     rest.
   - Баннер: флаг hasMissingRequiredFields на уровне
     VM (repetitions/rest пустые). Если чисто View —
     зафиксировать в changelog, что только сборка.

В changelog: как хранятся поля (опциональные в драфте,
все nil при создании), что weight при сохранении
nil → 0, что repetitions/rest обязательны, как
реализован баннер (стиль, где), как подсвечиваются
только reps/rest, что проверить в симуляторе.
```

## Правки: убрать баннер 

**Промпт**
```
Две правки по Task 11.

1. Убрать баннер «Заполните повторения и отдых» из
   TemplateEditView полностью:
   - Удалить секцию баннера между названием и списком
     упражнений (и пустое место, где она была).
   - Удалить hasMissingRequiredFields из TemplateEditVM,
     если он использовался только для баннера.
   - Оставить: «Сохранить» disabled при пустых
     repetitions/rest, красная рамка вокруг пустых
     repetitions/rest (isRequired = true), VoiceOver
     «Не заполнено, обязательное поле».
   - Вес: пустой — без рамки, при сохранении → 0.
   - Тесты: убрать проверки флага баннера, остальные
     (валидация, «Сохранить» disabled, рамки через
     isRequired) оставить. Если hasMissingRequiredFields
     удалён — убрать соответствующие тесты.

2. Исправить баг в тестах Task 10
   (SlogTests/TrainingSessionTests.swift):
   - Разрешаю минимальную правку: только заменить
     request.url?.path на
     request.url?.path(percentEncoded: false) в
     TemplatesServiceTests (там, где сравнивается
     путь запроса, два места: /user/trainingtemplates/
     и /trainingtemplate/all/).
   - Больше в файле ничего не менять: остальные
     тесты Task 10 не трогать.
   - Это чинит ложно-зелёные тесты, которые сейчас
     не проверяют завершающий слэш.
   - После правки убедиться, что все тесты зелёные
     (включая Task 10).

В changelog: что убрал баннер (и флаг), что исправил
в тестах Task 10 (одна строка, два места), что
проверить в симуляторе (только рамки, без баннера).
```

## Task 11.1 - вынос parseWeightм

**Промпт**

```
Прочитай AGENTS.md и frontend/DECISIONS.md. Не читай
backend. Task 11 закрыт — мини-задача 11.1 перед Task 12.

Задача: вынести парсинг и форматирование веса в
Core/Formatting/WeightFormat.swift, потому что правила
скопированы в трёх местах (техдолг, порог достигнут).

Разрешено создавать/менять:
- frontend/Slog/Slog/Core/Formatting/ (новая папка,
  новый файл WeightFormat.swift)
- frontend/Slog/Slog/Features/Exercises/CoefficientFormat.swift
  (заменить реализацию на вызов WeightFormat, или
  удалить файл, если он больше ничего не делает)
- frontend/Slog/Slog/Features/TrainingSession/TrainingSessionFormat.swift
  (то же)
- frontend/Slog/Slog/Features/Templates/TemplateNumberFormat.swift
  (то же)
- SlogTests/WeightFormatTests.swift (новый)
- SlogTests/ExercisesTests.swift,
  SlogTests/TrainingSessionTests.swift,
  SlogTests/TemplatesTests.swift (только если нужно
  обновить импорты/ссылки, тесты не переписывать)

Требования:

1. Core/Formatting/WeightFormat.swift:
   - enum WeightFormat (или struct с static).
   - static func parseWeight(_ string: String) -> Double?
     — принимает запятую и точку, возвращает nil для
     невалидного (пусто, буквы, несколько разделителей).
   - static func formatWeight(_ value: Double) -> String
     — округление до сотых, разделитель из
     AppLocale.current (запятая), без лишних нулей
     (62.5 → «62,5», 62.0 → «62»).
   - static func roundToHundredths(_ value: Double) -> Double
     — если используется отдельно.

2. Заменить реализации в трёх местах:
   - CoefficientFormat: parseWeight → WeightFormat.parseWeight,
     format → WeightFormat.formatWeight. Если файл больше
     ничего не делает — удалить, обновить импорты/ссылки
     в ExercisesTests.swift.
   - TrainingSessionFormat: то же. Если остаются другие
     методы (formatTime и т.п.) — оставить их, убрать
     только вес.
   - TemplateNumberFormat: то же.
   - Реши по каждому файлу: удалить или оставить
     тонкой обёрткой. Зафиксируй в changelog.

3. Тесты:
   - WeightFormatTests.swift: parseWeight (запятая,
     точка, 62,5, 62.5, 0,5, 0.5, невалидные: «»,
     «abc», «1,2,3»), formatWeight (62.5 → «62,5»,
     62.0 → «62», 0.01 → «0,01», округление до сотых),
     roundToHundredths.
   - Существующие тесты в ExercisesTests,
     TrainingSessionTests, TemplatesTests должны
     остаться зелёными (поведение не меняется).

Чего НЕ делать:
- Не трогать другие фичи, Core/Models/, Core/Networking/,
  Core/Storage/, Core/Services/.
- Не менять поведение парсинга (те же правила, что были).
- Не начинать Task 12.

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: где создан WeightFormat, какие
файлы заменены/удалены, что осталось тонкой обёрткой,
все старые тесты зелёные, нужна ли ручка (нет).
```

**Критерий приёмки:** CRUD шаблонов, создание нового шаблона с упражнениями.

---

## Task 12.0 — вынести MuscleGroupChipsView в Core/UI/, добавить фильтр по группам мышц в TemplateExercisePickerView

**Промпт**
```
Прочитай AGENTS.md и frontend/DECISIONS.md. Не читай backend.
Task 11 и 11.1 закрыты — мини-задача 12.0 перед Task 12.

Задача: вынести MuscleGroupChipsView в Core/UI/ и добавить
фильтр по группам мышц в TemplateExercisePickerView
(сейчас его там нет, в отличие от ExercisePickerView
в TrainingSession).

Разрешено создавать/менять:
- frontend/Slog/Slog/Core/UI/ (новая папка или
  существующая — MuscleGroupChipsView.swift)
- frontend/Slog/Slog/Features/TrainingSession/
  ExercisePickerView.swift, ExercisePickerVM.swift
  (только импорт/вызов MuscleGroupChipsView из
  Core/UI/, поведение не менять)
- frontend/Slog/Slog/Features/TrainingSession/
  MuscleGroupChipsView.swift — удалить (перенесён
  в Core/UI/)
- frontend/Slog/Slog/Features/Templates/
  TemplateExercisePickerView.swift,
  TemplateExercisePickerVM.swift (добавить фильтр
  по группам мышц)
- SlogTests/TrainingSessionTests.swift,
  SlogTests/TemplatesTests.swift (обновить, если
  нужно)
- SlogTests/MuscleGroupChipsTests.swift (новый, если
  нужен для компонента — реши)

Контекст:
- MuscleGroupChipsView сейчас в
  Features/TrainingSession/. Используется в
  ExercisePickerView (TrainingSession) для фильтра
  по группам мышц. НЕ копировать в Templates —
  вынести в Core/UI/.
- ExerciseCatalogService (Core/Services/) — загрузка
  групп мышц (GET /musclegroup/all/). Используется
  в обоих пикерах.
- TemplateExercisePickerView (Templates) сейчас без
  фильтра по группам мышц. Нужно добавить — как в
  ExercisePickerView.
- APIClient — через @Environment(\.apiClient).
- AppLocale.current = ru_RU.

1. Core/UI/MuscleGroupChipsView.swift:
   - Перенести из Features/TrainingSession/ (не
     копировать — удалить старый файл, создать новый
     в Core/UI/).
   - API компонента не менять (те же параметры,
     callbacks). Если что-то было private — оставить
     private. Если нужны изменения для
     переиспользования — минимальные, зафиксировать
     в changelog.
   - Обновить импорты/вызовы в
     Features/TrainingSession/ExercisePickerView.swift
     (теперь из Core/UI/).

2. Features/Templates/TemplateExercisePickerView.swift
   + TemplateExercisePickerVM.swift:
   - Добавить фильтр по группам мышц, как в
     ExercisePickerView (TrainingSession):
     * чипы MuscleGroupChipsView из Core/UI/ под
       поиском;
     * selectedMuscleGroupId: Int? в VM;
     * фильтрация списка упражнений по выбранной
       группе (локальная, как в TrainingSession);
     * «Все» / сброс фильтра, если так сделано в
       TrainingSession.
   - Логику скопировать/переиспользовать из
     ExercisePickerVM (TrainingSession), но не
     импортировать оттуда (кросс-фичевая
     зависимость). Если нужен общий код фильтрации —
     стоп и changelog (но лучше продублировать
     минимально, это несколько строк).
   - Загрузка групп мышц через ExerciseCatalogService
     (уже есть в Core/Services/).
   - Если справочник групп не загрузился — чипы
     строятся из групп самих упражнений (как в
     TrainingSession) или скрываются. Реши и
     зафиксируй.

3. Не трогать:
   - ExercisePickerView (TrainingSession) —
     поведение не меняется, только импорт
     MuscleGroupChipsView из Core/UI/.
   - Другие фичи, Core/Models/, Core/Networking/,
     Core/Storage/, Core/Services/.
   - Унификацию пикеров (общий ExercisePickerView) —
     это отдельная задача 12.1, не сейчас.

4. Тесты:
   - TrainingSessionTests: ExercisePickerView
     работает как раньше (фильтр по группам мышц
     не сломан), MuscleGroupChipsView из Core/UI/
     используется.
   - TemplatesTests: TemplateExercisePickerView
     фильтр по группам мышц работает (выбор группы
     → список фильтруется, сброс → все упражнения),
     поиск + фильтр вместе.
   - MuscleGroupChipsTests (если создаёшь): компонент
     рендерится, выбор группы, сброс.
   - Если что-то чисто View — зафиксировать в
     changelog, что только сборка.

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: где MuscleGroupChipsView
(перенесён, не скопирован), какие импорты обновлены,
как добавлен фильтр в TemplateExercisePickerView
(чипы, selectedMuscleGroupId, сброс), что с
падением ExerciseCatalogService, что проверить в
симуляторе (фильтр в шаблонах, фильтр в тренировке
не сломан), нужна ли ручка (нет).
```

Возник вопрос от агента:
Расхождение с задачей: в Features/TrainingSession/ нет файла MuscleGroupChipsView.swift.

```
Решение: вариант 1.

1. Перенести MuscleGroupChipsView из
   Features/Exercises/ в Core/UI/ (git mv, без
   изменения API). ExercisesView продолжит
   использовать его (модуль один, импорт не нужен).
   Разрешаю правку Features/Exercises/ — только
   перенос файла, больше ничего в Exercises не
   трогать.

2. В Features/TrainingSession/ExercisePickerView.swift:
   удалить приватную копию PickerMuscleGroupChips,
   заменить на MuscleGroupChipsView из Core/UI/.
   Поведение ExercisePickerView не должно измениться.

3. Сверить API: если публичный MuscleGroupChipsView
   не покрывает то, что делал приватный
   PickerMuscleGroupChips (другие параметры,
   callbacks, поведение) — минимально расширить
   публичный API так, чтобы ExercisesView не
   сломался (новый параметр с дефолтом), и
   использовать его в ExercisePickerView.
   Не копировать приватную логику обратно в
   публичный — привести к общему виду, который
   покрывает оба случая. Зафиксировать в changelog,
   что именно расширил и почему.

4. Дальше по задаче 12.0 (как в исходном промпте):
   добавить фильтр по группам мышц в
   TemplateExercisePickerView, используя
   MuscleGroupChipsView из Core/UI/.

5. Тесты:
   - ExercisesView: чипы работают как раньше
     (регрессия после переноса).
   - ExercisePickerView (TrainingSession): фильтр
     по группам мышц работает как раньше (после
     замены приватной копии на общую).
   - TemplateExercisePickerView: фильтр по группам
     мышц работает (новое).
   - MuscleGroupChipsView (Core/UI/): если
     расширял API — тест на новый параметр.
   - Если что-то чисто View — changelog, только
     сборка.

В changelog: где MuscleGroupChipsView (перенесён
из Exercises в Core/UI/), что удалено в
ExercisePickerView (приватная копия), расширялся
ли публичный API (и почему), как добавлен фильтр
в TemplateExercisePickerView, что проверить в
симуляторе (Exercises, TrainingSession picker,
Templates picker — все три с чипами).
```

---

## Task 12.1 - Mini-Task 

**Промпт**
```
Прочитай AGENTS.md и frontend/DECISIONS.md. Не читай backend.
Task 12.0 закрыт — мини-задача 12.1 перед Task 12.

Задача: вынести общий ExercisePickerView в Core/UI/,
использовать его в TrainingSession и Templates. Сейчас
есть две копии (ExercisePickerView в TrainingSession и
TemplateExercisePickerView в Templates), поведение у
них ОДИНАКОВОЕ: уже добавленные упражнения помечены
галочкой и неактивны, нельзя добавить дважды. В Task 12
появилась бы третья копия. Унифицируем до Task 12.

Разрешено создавать/менять:
- frontend/Slog/Slog/Core/UI/ExercisePicker/ (новая
  папка: ExercisePickerView.swift, ExercisePickerVM.swift)
- frontend/Slog/Slog/Features/TrainingSession/
  ExercisePickerView.swift, ExercisePickerVM.swift
  (удалить), ActiveTrainingView.swift (только вызов
  пикера)
- frontend/Slog/Slog/Features/Templates/
  TemplateExercisePickerView.swift,
  TemplateExercisePickerVM.swift (удалить),
  TemplateEditView.swift (только вызов пикера)
- SlogTests/TrainingSessionTests.swift,
  SlogTests/TemplatesTests.swift (обновить тесты
  пикеров)
- SlogTests/ExercisePickerTests.swift (новый, для
  общего компонента)

Контекст:
- MuscleGroupChipsView уже в Core/UI/ (12.0), API не
  менять, используется в общем пикере.
- ExerciseCatalogService, ExercisesService — в
  Core/Services/.
- APIClient — @Environment(\.apiClient).
- AppLocale.current = ru_RU.
- AppError.forbidden нет, 403 → .server(message).

1. Core/UI/ExercisePicker/ExercisePickerView.swift
   + ExercisePickerVM.swift:
   - Общий компонент. API:
     * title: String — заголовок навбара.
     * excludedExerciseIds: Set<Int> — ОБЯЗАТЕЛЬНЫЙ
       параметр. Упражнения из этого Set помечены
       галочкой и неактивны (нельзя добавить дважды).
       TrainingSession и Templates передают уже
       добавленные. Analytics (Task 12) будет
       передавать пустой Set.
     * onSelect: (Exercise) -> Void — вызывается при
       тапе. Пикер сам закрывается (dismiss) после
       onSelect.
   - Внутри:
     * поиск (.searchable) по названию.
     * чипы MuscleGroupChipsView (Core/UI/) под
       поиском.
     * список упражнений: название, тип, группы
       мышц. Для excludedExerciseIds — галочка и
       неактивность (как было в обоих пикерах).
     * «Ничего не найдено» → «Сбросить фильтр»
       (сбрасывает поиск и группу).
     * Loading / empty / error (SkeletonListView /
       EmptyStateView / ErrorView из Core/UI).
     * ExerciseCatalogService и ExercisesService
       создаются ВНУТРИ через @Environment(\.apiClient)
       (LiveExerciseCatalogService,
       LiveExercisesService). Снаружи не передаются.
       Если справочник групп упал — чипы из групп
       самих упражнений (как в 12.0).
   - Логика фильтрации (searchText +
     selectedMuscleGroupId) — в ExercisePickerVM,
     скопирована из существующих пикеров (они будут
     удалены, импортировать не из чего). Не тянуть
     код из TrainingSession/Templates после удаления.

2. Features/TrainingSession/ExercisePickerView.swift,
   ExercisePickerVM.swift — удалить. В
   ActiveTrainingView (или где вызывался) заменить
   на ExercisePickerView(
     title: "Добавить упражнение",
     excludedExerciseIds: <уже добавленные в сессии>,
     onSelect: { exercise in addExercise(exercise) }
   ). Поведение не меняется.

3. Features/Templates/TemplateExercisePickerView.swift,
   TemplateExercisePickerVM.swift — удалить. В
   TemplateEditView (или где вызывался) заменить
   на ExercisePickerView(
     title: "Добавить упражнение",
     excludedExerciseIds: <уже добавленные в шаблоне>,
     onSelect: { exercise in addExercise(exercise) }
   ). Поведение не меняется: уже добавленные
   помечены галочкой и неактивны, нельзя добавить
   дважды.
   - catalogService из TemplateExercisePickerVM
     уходит вместе с файлом (общий пикер создаёт
     сервисы сам). Фильтр по группам мышц в шаблонах
     должен работать через общий пикер.

4. Поведение в обоих местах не меняется:
   - TrainingSession: создание тренировки → «Добавить
     упражнение» → поиск, чипы, добавленные помечены
     и неактивны, тап добавляет и закрывает.
   - Templates: создание/редактирование шаблона →
     «Добавить упражнение» → то же самое.

5. Тесты:
   - SlogTests/ExercisePickerTests.swift (новый):
     общий компонент — поиск, фильтр по группам,
     сброс фильтра, excludedExerciseIds (помечены
     и неактивны), onSelect вызывается, падение
     справочника (fallback на группы упражнений).
   - TrainingSessionTests: регрессия — вызов общего
     пикера из TrainingSession работает (добавленные
     помечены, тап добавляет). Старые тесты
     удалённого ExercisePickerView заменить/удалить,
     если ExercisePickerTests покрывает.
   - TemplatesTests: регрессия — вызов общего
     пикера из Templates работает. То же.
   - Если что-то чисто View — changelog, только
     сборка.

Чего НЕ делать:
- Не трогать Analytics (Task 12 — следующая).
- Не трогать Core/Models/, Core/Networking/,
  Core/Storage/, Core/Services/.
- Не трогать Features/Exercises/,
  Features/Calendar/, Features/Auth/,
  Features/Profile/, Features/Shell/.
- Не менять API MuscleGroupChipsView.
- Не добавлять новых зависимостей.
- Не начинать Task 12.

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: где общий ExercisePicker
(Core/UI/ExercisePicker/), API (title,
excludedExerciseIds обязательный, onSelect), что
удалено в TrainingSession и Templates (файлы),
как создаются сервисы (@Environment(\.apiClient)
внутри), как сохранено поведение (оба пикера —
пометка добавленных, без дублирования), какие
тесты добавлены/обновлены, что проверить в
симуляторе, нужна ли ручка (нет).
```

## Вопрос 1: 
Features/Calendar/TrainingDetailView.swift (режим edit тренировки, строка 167) тоже вызывает
ExercisePickerView(apiClient:isAdded:) из TrainingSession. После удаления файла Calendar не
соберется, а Calendar в списке «не трогать». Как поступить?

**Промпт**

```
Да, упустили третьего потребителя. Решение: вариант 1.

Разрешаю минимальную правку
Features/Calendar/TrainingDetailView.swift:
- Только вызов пикера (строка 167) заменить на
  ExercisePickerView(
    title: "Добавить упражнение",
    excludedExerciseIds: <уже добавленные упражнения
    в редактируемой тренировке>,
    onSelect: { exercise in addExercise(exercise) }
  ).
- Больше ничего в Calendar не трогать: ни логику
  TrainingDetailVM, ни другие View, ни DayDetail,
  ни CalendarView.
- Поведение то же: добавленные помечены галочкой и
  неактивны, нельзя добавить дважды.

В changelog: отметить, что Calendar затронут
минимально (только вызов пикера в
TrainingDetailView), что excludedExerciseIds =
упражнения редактируемой тренировки, что остальное
в Calendar не менялось.
```

## Tast 12.2 - Перегенерировать API_CONTRACT из-за добавления новой ручки session_load

**Промпт**
```
Прочитай AGENTS.md и frontend/DECISIONS.md. Не читай backend.
Мини-задача перед Task 12: обновить frontend/API_CONTRACT.md
по актуальному Slog/openapi.json.

Разрешено менять только frontend/API_CONTRACT.md.

1. Открой Slog/openapi.json. Сравни с текущим
   frontend/API_CONTRACT.md — какие эндпоинты, DTO, поля
   появились или изменились. Не перегенерируй контракт
   с нуля (потеряются ручные пометки: changelog §10,
   сноски про heatmap/коэффициент, пометки «ручки нет»).
   Обнови ТОЧЕЧНО то, что изменилось в openapi.json.

2. Особое внимание — новые ручки для Task 12:
   - /analytics/e1rm/ — если появилась или изменилась,
     опиши: метод, путь, параметры (exercise_id, период),
     ответ (E1RMSchema: date, e1rm_daily), коды, авторизация.
   - Ручка session_load (путь и параметры — по факту
     openapi.json) — список (date, session_load) по
     пользователю и периоду. Опиши в §3 (эндпоинты) и
     §4 (DTO, если новая схема).
   - Если появились другие новые ручки/DTO — тоже
     внеси, но отметь в changelog, что именно.

3. Если в openapi.json есть ручка, которой в контракте
   не было, — добавь её в правильный раздел (§3 по
   группам, §4 DTO). Формат — как у существующих ручек
   в контракте (метод, путь, параметры, тело, ответ,
   коды, авторизация).

4. В §10 (Changelog контракта) — одна строка с датой:
   «обновлён из openapi.json: <что добавилось/изменилось>».

5. Не трогать backend, код, DECISIONS.md, TASKS.md.
   Только API_CONTRACT.md.

Проверка: файл читается, структура разделов сохранена,
ручные пометки на месте. xcodebuild не нужен (это
документ, не код).

Changelog: что добавил/изменил в контракте, какие ручки
для Task 12 теперь описаны, что осталось без изменений.
```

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
Не читай backend. Task 12.0, 12.1 закрыты, контракт обновлён
(session_load с date_from/date_to, сумма по дню, ASC на бэкенде) —
начинаем Task 12.

Реализуй аналитику: график e1RM и session_load по выбранному
упражнению за последние 28 дней, детектор плато на основе
трендов, баннер с рекомендацией перед графиками.

Разрешено создавать/менять:
- frontend/Slog/Slog/Features/Analytics/ (вся папка;
  переписать AnalyticsHomeView из Task 4, добавить
  AnalyticsChartsView, AnalyticsVM, AnalyticsService,
  TrendAnalyzer, PlateauDetector)
- frontend/Slog/Slog/Core/Config/AppConfig.swift (добавить
  секцию // MARK: - Аналитика с порогами детектора плато)
- SlogTests/AnalyticsTests.swift (новый)

Общий ExercisePickerView уже в Core/UI/ExercisePicker/
(12.1) — используй его. MuscleGroupChipsView уже в Core/UI/
(12.0) — внутри общего пикера. Если нужен другой компонент
в Core/UI — стоп и changelog.

Контекст (по контракту, обновлён 2026-12-13):
- GET /analytics/e1rm/?exercise_id=&date_from=&date_to=
  → [E1RMSchema] (date, e1rm_daily). Период задаётся
  параметрами, границы включаются.
- GET /analytics/session_load/?date_from=&date_to=
  → [CalendarSessionLoad] (date: date, session_load: int).
  Период задаётся параметрами, границы включаются.
  ОДНА запись на день (бэкенд уже суммирует session_load
  за все тренировки этого дня). Ответ отсортирован по
  date ASC (подтверждено). [] если тренировок нет.
- session_load — сумма за день в AU (arbitrary units),
  большие значения (тысячи) нормальны. Средняя НЕ
  используется.
- Клиент НЕ агрегирует session_load (бэкенд суммирует
  по дню) и НЕ сортирует (бэкенд отдаёт ASC). Потребляем
  в порядке ответа.
- Дней без тренировок в ответе НЕТ. Клиент НЕ дополняет
  нулями: session_load = 0 означал бы «тренировался без
  нагрузки», а не «не тренировался». Для графика —
  соединяем только фактические точки; для регрессии —
  только фактические точки (нули исказят тренд).
- e1RM не агрегировать и не сортировать (одна запись на
  день, порядок по контракту).
- E1RMRecord в Core/Models/ уже есть (Task 2).
- ExercisePickerView (Core/UI/ExercisePicker/) — общий
  пикер (12.1). API: ExercisePickerView(title:
  excludedExerciseIds: onSelect:).
- APIClient — @Environment(\.apiClient).
- AppLocale.current = ru_RU, AppCalendar.current.
- Swift Charts доступен (iOS 17).
- AppError.forbidden нет, 403 → .server(message).
- Haptics: HapticEngine.success/warning/error.

1. AppConfig.swift — секция // MARK: - Аналитика:
   - static let analyticsPeriodDays = 28
   - static let plateauE1RMThresholdPctPerWeek = 0.5
   - static let plateauLoadThresholdPctPerWeek = 1.0
   - static let minDataPointsForTrend = 4
   - static let minRSquaredForTrend = 0.2
   Использовать эти константы, не хардкодить.

2. AnalyticsService (Features/Analytics/AnalyticsService.swift):
   - fetchE1RM(exerciseId: Int, from: Date, to: Date)
     async throws -> [E1RMRecord] — GET /analytics/e1rm/
     с параметрами date_from, date_to (формат YYYY-MM-DD,
     через AppCalendar/JSONCoding — как в DayDetailService).
   - fetchSessionLoad(from: Date, to: Date) async throws
     -> [SessionLoadRecord] — GET /analytics/session_load/
     с параметрами date_from, date_to. SessionLoadRecord
     — минимальная модель (date: Date, sessionLoad: Double)
     в Features/Analytics/ (не в Core/Models/).
     Клиент НЕ агрегирует и НЕ сортирует (бэкенд уже
     суммирует по дню и отдаёт ASC). Потребляем в
     порядке ответа. [] → пустой массив (не ошибка).

3. TrendAnalyzer (Features/Analytics/TrendAnalyzer.swift) —
   чистая логика, unit-тестируемая, без UI:
   - Линейная регрессия (МНК) по ряду (дата, значение):
     * x = количество дней от начала периода (0..27),
       Double.
     * y = значение (e1RM кг или session_load AU).
     * slope = Σ((x_i - x̄)(y_i - ȳ)) / Σ((x_i - x̄)²)
     * intercept = ȳ - slope * x̄
     * R² = 1 - SS_res / SS_tot, где
       SS_res = Σ(y_i - (slope*x_i + intercept))²,
       SS_tot = Σ(y_i - ȳ)².
     * Если точек < 2 или все x одинаковые — nil.
   - Нормализация наклона:
     * mean = среднее y.
     * slopePctPerWeek = (slope / mean) * 7 * 100.
       Если mean == 0 — вернуть 0.
   - Ряды НЕЗАВИСИМЫ: e1RM и session_load могут быть в
     разные дни, не выравнивать по общим датам. Оба за
     период сегодня-28 .. сегодня. Пропуски не
     заполняются нулями (см. контекст).

4. PlateauDetector (Features/Analytics/PlateauDetector.swift):
   - enum TrendStatus { case progress, plateau, stagnation,
     regress, insufficientData }
   - func detect(e1rmSlopePctPerWeek: Double?,
     e1rmRSquared: Double?,
     loadSlopePctPerWeek: Double?,
     e1rmPointCount: Int) -> TrendStatus
   - Правила:
     * e1rmPointCount < minDataPointsForTrend ИЛИ
       e1rmSlopePctPerWeek == nil ИЛИ
       e1rmRSquared == nil ИЛИ
       e1rmRSquared < minRSquaredForTrend →
       .insufficientData.
     * e1rmSlopePctPerWeek > plateauE1RMThresholdPctPerWeek
       → .progress.
     * e1rmSlopePctPerWeek < -plateauE1RMThresholdPctPerWeek
       → .regress.
     * Иначе (e1RM в пределах ±порога):
       - loadSlopePctPerWeek != nil и >
         plateauLoadThresholdPctPerWeek → .plateau.
       - иначе → .stagnation.

5. AnalyticsVM (@Observable @MainActor):
   - state: ViewState<AnalyticsData>. AnalyticsData:
     e1rmPoints: [(date, Double)],
     loadPoints: [(date, Double)], trendStatus: TrendStatus,
     e1rmSlope, loadSlope, e1rmRSquared.
   - selectedExerciseId: Int?
   - bannerAcknowledged: Bool — при смене упражнения
     сбросить в false.
   - load() async — e1RM (сегодня-28..сегодня) и
     session_load (те же даты) параллельно, независимо.
     Регрессия через TrendAnalyzer, статус через
     PlateauDetector.
   - selectExercise(id:) async — загрузка, сброс
     bannerAcknowledged.
   - refresh() async — тихий, при ошибке оставляет данные,
     bannerAcknowledged не сбрасывает.
   - acknowledgeBanner() — bannerAcknowledged = true.

6. AnalyticsHomeView (переписать из Task 4):
   - Три строки: «Графики прогресса» → AnalyticsChartsView;
     «Нагрузка по мышцам» → HeatmapView (Task 13, заглушка
     «Раздел в разработке», если ещё нет);
     «Светофор нагрузки» → TrafficLightView (Task 14,
     заглушка).
   - Только навигация, никакой логики.

7. AnalyticsChartsView:
   - Пикер: ExercisePickerView(title: "Выбрать упражнение",
     excludedExerciseIds: [],
     onSelect: { vm.selectExercise(id: $0.id) }).
   - Нет упражнения — EmptyStateView «Выберите упражнение
     для графика».
   - Баннер ПЕРЕД графиками:
     * Показывать, если !bannerAcknowledged,
       state == .loaded,
       trendStatus != .insufficientData.
     * Системный .alert с одной кнопкой «ОК».
     * Текст:
       - .progress: «Прогресс! Сила растёт. Продолжайте
         в том же духе.»
       - .plateau: «Плато: нагрузка растёт, а сила
         стоит. Рекомендуется отдых или разгрузочная
         неделя.»
       - .stagnation: «Стагнация: ни сила, ни нагрузка
         не растут. Попробуйте изменить программу.»
       - .regress: «Регресс: сила падает. Проверьте
         сон, питание и восстановление.»
     * После «ОК» — acknowledgeBanner(), графики.
   - График (Swift Charts):
     * Две линии: e1RM (кг) и session_load (AU), разные
       цвета, легенда.
     * Ось X — даты за 28 дней (сегодня-28..сегодня),
       формат «дд.мм» (AppLocale).
     * Ось Y — две шкалы (левая e1RM кг, правая
       session_load AU).
     * Точки + линии, подписи осей.
     * Loading / loaded / empty / error (ViewState).
   - Под графиком — сводка трендов (если R² достаточный):
     «e1RM: +0.8%/нед, session_load: +1.5%/нед». Если R²
     низкий — «Тренд слабый, нужно больше данных».
   - Pull-to-refresh (тихий refresh, bannerAcknowledged
     не сбрасывать).
   - Тёмная тема — приоритет, график читаемый.
   - Dynamic Type до .accessibility3 — график не
     разъезжается.

8. Тесты (SlogTests/AnalyticsTests.swift):
   - TrendAnalyzer: регрессия на известных точках ((0,100),
     (7,105), (14,110) → slope 10/14, R² 1.0);
     нормализация (slope/mean*7*100); шумный R²; 0/1/2
     точки — nil; все x одинаковые — nil; mean == 0.
   - PlateauDetector: все комбинации статусов по правилам
     п.4; граничные ±0.5, ±1.0; R² < 0.2 →
     insufficientData; точек < 4 → insufficientData;
     loadSlope == nil, e1RM в норме → stagnation.
   - AnalyticsService: fetchE1RM (путь, параметры, ответ),
     fetchSessionLoad (путь, параметры date_from/date_to,
     ответ, [] → пустой массив), порядок из ответа
     сохраняется (клиент не пересортировывает), ошибки
     → AppError.
   - AnalyticsVM: load → loaded, пусто, ошибка → retry;
     selectExercise → загрузка, сброс bannerAcknowledged;
     refresh не сбрасывает данные; acknowledgeBanner.
   - Парсинг фикстур e1RM и session_load (реальные
     фикстуры из контракта).
   - Пикер не тестировать — общий (ExercisePickerTests).

Чего НЕ делать:
- Не реализовывать Heatmap (Task 13) и TrafficLight
  (Task 14) — заглушки.
- Не создавать свой пикер — общий ExercisePickerView
  из Core/UI/ExercisePicker/.
- Не трогать Features/TrainingSession/, Features/Templates/,
  Features/Exercises/, Features/Calendar/, Features/Auth/,
  Features/Profile/, Features/Shell/.
- Не трогать Core/Models/, Core/Networking/, Core/Storage/,
  Core/Services/, Core/UI/.
- Не считать e1RM или session_load локально — только
  с сервера.
- Не агрегировать и не сортировать session_load на
  клиенте (бэкенд суммирует по дню и отдаёт ASC).
- Не заполнять пропуски (дни без тренировок) нулями.
- Не добавлять progress последней тренировки (POST/PUT) —
  отдельная задача.
- Не реализовывать «недостаточно данных» как ошибку —
  TrendStatus.insufficientData, empty state без баннера.
- Не хардкодить пороги — только через AppConfig.

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: эндпоинты (e1rm, session_load
с date_from/date_to), формулы регрессии и нормализации,
правила классификации (progress/plateau/stagnation/
regress/insufficientData), пороги в AppConfig, что
session_load уже сумма по дню и ASC (клиент не агрегирует,
не сортирует, не заполняет нулями), баннер (alert, когда
показывается, когда сбрасывается), график (Swift Charts,
две линии, две шкалы), что проверить в симуляторе, нужна
ли ручка.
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
Не читай backend. Task 12 закрыт — начинаем Task 13.

Реализуй тепловую карту нагрузки за последние 7 дней по
группам мышц.

Разрешено создавать/менять:
- frontend/Slog/Slog/Features/Heatmap/ (вся папка;
  переписать HeatmapView из Task 4, добавить HeatmapVM,
  HeatmapService, MuscleGroupLoad, HeatmapCard и
  вспомогательные)
- frontend/Slog/Slog/Core/Config/AppConfig.swift (добавить
  секцию // MARK: - Heatmap с порогами цветов)
- SlogTests/HeatmapTests.swift (новый)

Если нужен компонент в Core/UI — не добавляй, стоп и
changelog. MuscleGroupChipsView в Core/UI/ (12.0) здесь
не нужен (heatmap показывает все группы, не фильтрует).

0. Проверь API_CONTRACT.md:
   - Ручка /analytics/musclemap/ — агрегация нагрузки по
     группам мышц. Период ЗАШИТ НА СЕРВЕРЕ: сегодня-7 ..
     сегодня, клиент параметры НЕ передаёт. Если в
     контракте у ручки есть date_from/date_to, но бэкенд
     их игнорирует — всё равно не передавать, зафиксировать
     в changelog «параметры игнорируются сервером, период
     фиксированный 7 дней». Если ручки НЕТ — СТОП по
     §5.7, напиши в changelog «Для Task 13 нужна ручка X:
     что принимает, что возвращает, зачем». Не угадывать,
     не считать локально.
   - Что возвращает ручка: все группы мышц (включая
     нулевые) или только использованные? Зафиксируй в
     changelog. Если только использованные — показываем
     их; если все — показываем все, нулевые серые.
   - Схема ответа: отдельная от MuscleGroupCoefSchema
     (в обсуждениях — coefficient как сумма, без верхней
     границы <= 1). Поля — по контракту. Не путать с
     MuscleGroupCoefSchema (вход упражнения, 0 < k <= 1).

Контекст:
- AnalyticsHomeView (Task 12) уже ведёт строку «Нагрузка
  по мышцам» на HeatmapView. AnalyticsHomeView НЕ трогать,
  только переписать HeatmapView.
- APIClient — @Environment(\.apiClient).
- AppLocale.current = ru_RU, AppCalendar.current.
- AppError.forbidden нет, 403 → .server(message).
- Haptics не нужны (heatmap — только просмотр).

1. AppConfig.swift — секция // MARK: - Heatmap:
   - static let heatmapLightThreshold = 5
   - static let heatmapMediumThreshold = 10
   - static let heatmapHighThreshold = 20
   (Период НЕ добавлять — он зашит на сервере, 7 дней.)
   Использовать константы, не хардкодить.

2. HeatmapService (Features/Heatmap/HeatmapService.swift):
   - fetchMuscleGroupLoad() async throws -> [MuscleGroupLoad]
     — GET /analytics/musclemap/ БЕЗ параметров (период
     фиксированный 7 дней на сервере). [] → пустой массив
     (не ошибка).
   - MuscleGroupLoad — модель в Features/Heatmap/ (не в
     Core/Models/): muscleGroupId: Int, name: String,
     load: Double (AU, без верхней границы). Если в
     контракте поле называется иначе (coefficient) —
     использовать контрактное имя.

3. HeatmapVM (@Observable @MainActor):
   - state: ViewState<[MuscleGroupLoad]>
   - load() async — один вызов fetchMuscleGroupLoad()
     без параметров.
   - refresh() async — тихий, для pull-to-refresh, при
     ошибке оставляет данные.
   - Сортировка: по load убыванию (самые нагруженные
     сверху). Если бэкенд уже сортирует — не
     пересортировывать, зафиксируй в changelog. Если нет —
     сортировать на клиенте.
   - colorLevel(for load: Double) -> HeatmapColorLevel —
     чистая функция, unit-тестируемая:
     * [0, 5) — серый (нет/минимальная нагрузка)
     * [5, 10) — синий (лёгкая)
     * [10, 20) — зелёный (средняя)
     * [20, ∞) — красный (высокая)
     Границы: 0 включительно, 5 не включается и т.д.
     Пороги — из AppConfig.

4. HeatmapView (переписать из Task 4):
   - Заголовок «Нагрузка по мышцам» (навбар) + подзаголовок
     «за последние 7 дней» (текст, не параметр запроса).
   - Сетка карточек: 2 колонки на iPhone SE, 3 колонки на
     iPhone 13 Pro / Pro Max (адаптивно, через LazyVGrid
     с adaptive minimum: ~110 pt).
   - Карточка (HeatmapCard):
     * Название группы мышц (крупно).
     * Значение нагрузки (AU) — крупно.
     * Фон карточки — цвет по colorLevel (серый/синий/
       зелёный/красный). В тёмной теме — приглушённые
       варианты (opacity или адаптивные цвета), чтобы
       текст оставался читаемым. Контраст текста на фоне
       — обязательно проверить.
     * Скруглённые углы (Theme.cornerRadius), padding.
   - 4 состояния: loading (SkeletonListView из Core/UI),
     loaded (сетка), empty (EmptyStateView «Нет данных
     за последние 7 дней»), error (ErrorView с retry).
   - Pull-to-refresh (тихий refresh).
   - Тёмная тема — приоритет проверки.
   - Dynamic Type до .accessibility3 — карточки не
     разъезжаются (LazyVGrid адаптивный, текст
     переносится).

5. Тесты (SlogTests/HeatmapTests.swift):
   - colorLevel: граничные значения 0, 4.9, 5, 9.9, 10,
     19.9, 20, 100 — правильный уровень.
   - HeatmapVM: load → loaded, пусто, ошибка → retry;
     refresh не сбрасывает данные при ошибке; сортировка
     по load убыванию (если клиент сортирует).
   - HeatmapService: fetchMuscleGroupLoad через подменённую
     сеть (путь БЕЗ параметров, ответ, [] → пустой массив),
     ошибки → AppError.
   - Парсинг фикстуры MuscleGroupLoad из контракта.
   - Если бэкенд возвращает только использованные группы —
     тест на это (в фикстуре только использованные).

Чего НЕ делать:
- Не реализовывать TrafficLight (Task 14) — заглушка.
- Не трогать Features/Analytics/ (AnalyticsHomeView уже
  связан с HeatmapView, менять не нужно).
- Не трогать Features/TrainingSession/, Features/Templates/,
  Features/Exercises/, Features/Calendar/, Features/Auth/,
  Features/Profile/, Features/Shell/.
- Не трогать Core/Models/, Core/Networking/, Core/Storage/,
  Core/Services/, Core/UI/.
- Не считать нагрузку локально — только с сервера.
- Не передавать date_from/date_to в /analytics/musclemap/
  (период зашит на сервере, 7 дней).
- Не добавлять фильтр по группам мышц (heatmap показывает
  все, что вернул бэкенд).
- Не хардкодить пороги цветов — только через AppConfig.
- Не добавлять интерактивную карту тела (Post-MVP).

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: эндпоинт (/analytics/musclemap/,
без параметров — период фиксированный 7 дней на сервере),
что возвращает бэкенд (все группы или только
использованные), сортировка (бэкенд или клиент), пороги
цветов в AppConfig, как реализована сетка (LazyVGrid,
колонки), как цвета адаптируются под тёмную тему, что
проверить в симуляторе, нужна ли ручка.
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
Не читай backend. Task 13 закрыт — начинаем Task 14.

Реализуй индикатор травмобезопасности (Traffic Light) на
основе отношения острой нагрузки к хронической (ACWR,
acute:chronic workload ratio). Два места: отдельный экран
из Analytics и компактный баннер в начале активной
тренировки.

Разрешено создавать/менять:
- frontend/Slog/Slog/Features/TrafficLight/ (вся папка;
  переписать TrafficLightView из Task 4, добавить
  TrafficLightVM, TrafficLightService, TrafficLightLevel,
  TrafficLightBanner, вспомогательные)
- frontend/Slog/Slog/Features/TrainingSession/ActiveTrainingView.swift
  (только встраивание баннера в начало экрана, больше
  ничего не менять)
- frontend/Slog/Slog/Core/Config/AppConfig.swift (секция
  // MARK: - TrafficLight с порогами ACWR)
- SlogTests/TrafficLightTests.swift (новый)

Если нужен компонент в Core/UI — не добавляй, стоп и
changelog.

0. Проверь API_CONTRACT.md:
   - Ручка Traffic Light (в обсуждениях — что-то вроде
     /analytics/traffic_light/ или аналог). Что возвращает:
     * готовый уровень (green/yellow/red) — использовать
       как есть, пороги не нужны;
     * число ACWR (ratio, Double) — пороги задаём на клиенте
       (см. п.1);
     * null/0 — нет данных для расчёта (недостаточно
       тренировок в истории), показать «Недостаточно
       данных», баннер скрыть.
     Точный путь, параметры, ответ — по контракту. Если
     ручки НЕТ — СТОП по §5.7, напиши в changelog «Для
     Task 14 нужна ручка X: что принимает, что возвращает,
     зачем». Не угадывать, не считать ACWR локально.
   - Если ручка возвращает число, но в контракте есть
     описание порогов — использовать их. Если порогов в
     контракте нет — используем стандартные ACWR из
     литературы (см. п.1), зафиксировать в changelog и
     DECISIONS.md «пороги заданы на клиенте, стандартные
     ACWR, подтверждены человеком».

Контекст:
- AnalyticsHomeView (Task 12) уже ведёт строку «Светофор
  нагрузки» на TrafficLightView. AnalyticsHomeView НЕ
  трогать, только переписать TrafficLightView.
- ActiveTrainingView (Task 9/10) — экран тренировки, в
  начале списка упражнений встроить TrafficLightBanner.
  ActiveTrainingView используется и для create, и для
  edit. Баннер показывать ТОЛЬКО в режиме create (новая
  тренировка), в edit (прошлая тренировка) — не
  показывать, потому что acute/chronic — про текущее
  состояние перед тренировкой, а не про прошлую.
  Как определить режим — по ActiveTrainingVM (mode),
  если есть; если нет — по startTime != nil (create
  сегодня) или trainingDate == сегодня.
- APIClient — @Environment(\.apiClient).
- AppLocale.current = ru_RU.
- AppError.forbidden нет, 403 → .server(message).
- Haptics не нужны (traffic light — только просмотр).

1. AppConfig.swift — секция // MARK: - TrafficLight
   (только если ручка возвращает число, не готовый
   уровень; если готовый уровень — секцию не добавлять):
   - static let acwrUndertrainedThreshold = 0.8
   - static let acwrOptimalUpperThreshold = 1.3
   - static let acwrCautionUpperThreshold = 1.5
   Стандартные пороги ACWR из литературы:
   * < 0.8 — недостаточная нагрузка (undertrained)
   * 0.8 ..< 1.3 — оптимально (sweet spot)
   * 1.3 ..< 1.5 — осторожно (caution)
   * >= 1.5 — высокий риск (high risk)
   Если хочешь другую трактовку < 0.8 (например, тоже
   «осторожно», а не «недостаточно») — реши и зафиксируй.

2. TrafficLightService (Features/TrafficLight/TrafficLightService.swift):
   - fetchTrafficLight() async throws -> TrafficLightData
     — GET по контракту. TrafficLightData: ratio: Double?
     (nil — нет данных), level: TrafficLightLevel? (если
     бэкенд возвращает готовый уровень). Если бэкенд
     возвращает только число — level = nil, вычисляется
     на клиенте.
   - [] / null / 0 — трактовать как «нет данных» (не
     ошибка), зафиксировать в changelog.

3. TrafficLightLevel (Features/TrafficLight/TrafficLightLevel.swift):
   - enum TrafficLightLevel { case undertrained, optimal,
     caution, highRisk, noData } (или green/yellow/red/
     noData — по факту того, что нужно для UI).
   - Статические функции:
     * static func from(ratio: Double) -> TrafficLightLevel
       — чистая логика, unit-тестируемая. Пороги из
       AppConfig (если ручка возвращает число).
     * var color: Color — системные цвета (.blue или
       .gray для undertrained, .green, .yellow, .red).
     * var title: String — русский заголовок («Высокий
       риск», «Осторожно», «Оптимально», «Недостаточно
       нагрузки»).
     * var explanation: String — краткое объяснение.
     * var recommendation: String — рекомендация.

4. TrafficLightVM (@Observable @MainActor):
   - state: ViewState<TrafficLightData>
   - load() async — загрузка при открытии экрана.
   - refresh() async — тихий, для pull-to-refresh.
   - computed level: TrafficLightLevel — из data (если
     level от бэкенда — использовать, иначе from(ratio)).
   - computed ratioText: String — формат числа (например,
     «1.42», запятая через AppLocale, 2 знака).
   - Для баннера: отдельный метод или тот же VM — реши.
     Я за один VM, баннер читает те же данные. Но баннер
     в ActiveTrainingView, а VM TrafficLight — в
     Features/TrafficLight/. Значит, ActiveTrainingVM
     должен либо сам запрашивать traffic light, либо
     ActiveTrainingView создаёт TrafficLightVM и передаёт
     в баннер. Реши и зафиксируй в changelog. Я за:
     ActiveTrainingVM получает TrafficLightService через
     @Environment(\.apiClient) и загружает данные
     параллельно с инициализацией, баннер читает из
     ActiveTrainingVM. Или проще: TrafficLightBanner сам
     создаёт TrafficLightVM внутри. Реши, но без
     дублирования логики.

5. TrafficLightView (переписать из Task 4):
   - Заголовок «Светофор нагрузки» (навбар).
   - Большой цветной индикатор: круг/карточка цвета
     уровня, внутри — крупное число ACWR (например,
     «1.42») и уровень словом («Осторожно»).
   - Ниже — объяснение (что значит ACWR, почему такой
     уровень).
   - Ниже — рекомендация (что делать: «снизьте нагрузку
     на 20%», «продолжайте в том же духе», «добавьте
     объём»).
   - Для .noData — EmptyStateView «Недостаточно данных
     для расчёта. Нужно минимум N тренировок» (N — из
     контракта/литературы, если известно; иначе просто
     «Недостаточно данных»).
   - 4 состояния: loading (SkeletonListView), loaded,
     empty/noData, error (ErrorView с retry).
   - Pull-to-refresh.
   - Тёмная тема — приоритет, контраст текста на цветном
     фоне.
   - Dynamic Type до .accessibility3.

6. TrafficLightBanner (Features/TrafficLight/TrafficLightBanner.swift):
   - Компактный горизонтальный баннер: цветной фон
     (полупрозрачный, как в HeatmapCard), иконка уровня,
     короткий текст («Осторожно: ACWR 1.42», «Оптимально»).
   - Высота ~44–56 pt, не занимает много места.
   - Встраивается в ActiveTrainingView в начало списка
     упражнений (перед первым упражнением), с отступами
     Theme.
   - Показывать ТОЛЬКО:
     * режим create (новая тренировка сегодня);
     * данные загружены, level != .noData.
   - Скрывать: edit mode, .noData, ошибка загрузки
     (баннер не должен блокировать тренировку — если
     traffic light не загрузился, тренировка работает
     как обычно).
   - Тап по баннеру → NavigationLink на TrafficLightView
     (полный экран с деталями). Или без тапа (только
     информация) — реши; я за тап, чтобы можно было
     посмотреть рекомендацию.

7. ActiveTrainingView — встроить баннер:
   - В начало ScrollView/List (перед упражнениями),
     после сводки (тоннаж/подходы/время), если она есть.
   - Только в режиме create, только если данные
     загружены и level != .noData.
   - Ничего больше в ActiveTrainingView не менять.

8. Тесты (SlogTests/TrafficLightTests.swift):
   - TrafficLightLevel.from(ratio:): граничные значения
     0, 0.7, 0.79, 0.8, 0.81, 1.29, 1.3, 1.49, 1.5, 2.0
     — правильный уровень (если ручка возвращает число).
   - TrafficLightService: fetchTrafficLight через
     подменённую сеть (путь, ответ, null/0 → noData,
     ошибки → AppError).
   - TrafficLightVM: load → loaded, noData, error →
     retry; refresh не сбрасывает данные.
   - Парсинг фикстуры TrafficLightData из контракта.
   - Баннер: показывается в create mode при loaded и
     level != .noData, скрывается в edit mode, при
     ошибке, при noData (если тестируется на уровне VM —
     флаг showBanner; если чисто View — changelog, только
     сборка).
   - Если ручка возвращает готовый уровень — тест на
     маппинг уровней из ответа.

Чего НЕ делать:
- Не реализовывать ничего из Task 15 (Draft Protection).
- Не трогать Features/Analytics/ (AnalyticsHomeView
  уже связан с TrafficLightView, менять не нужно).
- Не трогать Features/Templates/, Features/Exercises/,
  Features/Calendar/, Features/Auth/, Features/Profile/,
  Features/Shell/.
- Не трогать Core/Models/, Core/Networking/, Core/Storage/,
  Core/Services/, Core/UI/.
- Не считать ACWR локально — только с сервера.
- Не показывать баннер в edit mode (прошлая тренировка).
- Не блокировать тренировку, если traffic light не
  загрузился (ошибка → баннер скрыт, всё работает).
- Не хардкодить пороги — только через AppConfig (если
  ручка возвращает число).
- Не добавлять Haptics (только просмотр).

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: эндпоинт (путь, параметры,
ответ — или стоп по §5.7), что возвращает (число или
готовый уровень), пороги ACWR (если на клиенте — какие,
почему такие), где живёт TrafficLightVM и как баннер
получает данные (без дублирования), когда баннер
показывается/скрывается, как реализован экран (цвет,
объяснение, рекомендация), что проверить в симуляторе,
нужна ли ручка.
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
Прочитай AGENTS.md, frontend/DECISIONS.md. Не читай backend.
Task 14 закрыт — начинаем Task 15.

Задача: защита активной тренировки от потери при закрытии
приложения. Черновик активной сессии сохраняется на диск
с debounce, при старте приложения — предложение продолжить.

Разрешено создавать/менять:
- frontend/Slog/Slog/Core/Storage/DraftStorage.swift (новый)
- frontend/Slog/Slog/Features/TrainingSession/ActiveTrainingVM.swift
  (автосохранение черновика, восстановление)
- frontend/Slog/Slog/Features/TrainingSession/TrainingHomeVM.swift
  (метод restore(from:), проверка черновика)
- frontend/Slog/Slog/Features/TrainingSession/TrainingHomeView.swift
  (если alert показывается здесь — см. п.4)
- frontend/Slog/Slog/App/SlogApp.swift (показ alert при
  старте, если выбран этот вариант)
- frontend/Slog/Slog/Features/Shell/MainTabView.swift (если
  нужно переключить таб на «Тренировка» при восстановлении)
- frontend/Slog/Slog/Features/Auth/AuthSession.swift
  (ТОЛЬКО если нужно удалить черновик при signOut —
  минимальная правка)
- SlogTests/DraftStorageTests.swift (новый)

Если для архитектуры нужен файл вне списка — стоп и
changelog. Не трогать Core/Models/, Core/Networking/,
Core/Services/, Core/UI/, другие фичи.

Контекст:
- ActiveTrainingVM (Task 9/10): mode create / edit.
  В create — startTime != nil (сегодня), таймер идёт,
  состояние сессии живёт в TrainingHomeVM (таб
  «Тренировка»), переживает переключение табов.
  В edit — startTime == nil, это редактирование
  существующей тренировки.
- TrainingHomeVM (Task 9/10): держит активную сессию,
  screen = start / activeSession / saved(Training),
  navigationDestination(isPresented:) для ActiveTrainingView.
- DraftStorage — actor, Documents directory, JSONCoding
  (Core/Models/JSONCoding.swift, en_US_POSIX — не трогать).
- Черновик нужен ТОЛЬКО для mode == create (новая
  тренировка). Для edit — не сохраняем (редактирование
  существующей, там свои механизмы, при краше можно
  перезагрузить).
- APIClient — @Environment(\.apiClient).
- AppLocale.current = ru_RU, AppCalendar.current.

1. DraftStorage (Core/Storage/DraftStorage.swift):
   - actor. Документы: Documents directory, файл
     draft_training.json (или с userId — см. п.5).
   - struct TrainingDraft: Codable, Sendable, Equatable:
     * version: Int (= 1, для будущей миграции)
     * userId: Int (владелец черновика — см. п.5)
     * trainingDate: Date (дата тренировки)
     * startTime: Date (когда начали — для time)
     * exercises: [DraftExercise] (id, name, sets:
       [DraftSet])
     * comment: String
     * sRPE: Int? (не выбран = nil)
     DraftSet: weight: Double?, repetitions: Int?,
     rest: Int?, isCompleted: Bool.
     (restTimerState НЕ сохраняем: при восстановлении
     таймер idle, зафиксированный rest — в rest.)
   - save(_ draft: TrainingDraft) async throws
   - load() async throws -> TrainingDraft? (nil если файла
     нет; corrupted JSON → nil + лог, не краш)
   - delete() async throws
   - Проверка возраста: static func isRestorable(_ draft:
     TrainingDraft, now: Date = Date()) -> Bool —
     startTime в пределах 24 часов от now. Возраст по
     startTime (когда начали тренировку), не по времени
     последнего сохранения черновика.

2. ActiveTrainingVM — автосохранение (только mode == create):
   - При каждом изменении состояния сессии (addExercise,
     removeExercise, addSet, updateSet/updateWeight/
     updateRepetitions/updateRest, removeSet,
     startRestTimer, stopRestTimer, updateComment,
     updateSRPE, isCompleted toggle) — планируется
     сохранение черновика с debounce 500 мс.
   - Debounce: задача Task с задержкой 500 мс,
     отменяется и пересоздаётся при новом изменении.
     Не блокирует UI. Сохранение в фоне (Task { await
     storage.save(draft) }).
   - При успешном save() на сервере — черновик удаляется
     (DraftStorage.delete()).
   - При удалении тренировки (корзина в ActiveTrainingView,
     Task 9) — черновик удаляется.
   - При «Свернуть» — черновик уже сохранён (debounce),
     ничего дополнительно не делать.
   - Метод restore(from draft: TrainingDraft) — загрузить
     упражнения, подходы (weight/reps/rest/isCompleted),
     comment, sRPE, startTime, trainingDate. Восстановить
     сессию. Таймер отдыха — idle (не бежит).
   - mode == edit: автосохранение НЕ делать, черновик
     не трогать.

3. TrainingHomeVM — восстановление:
   - Метод restore(from draft: TrainingDraft): создаёт
     ActiveTrainingVM в режиме create, вызывает
     ActiveTrainingVM.restore(from: draft), переводит
     screen в .activeSession (чтобы TrainingHomeView
     открыл ActiveTrainingView через
     navigationDestination(isPresented:)).
   - Метод discardDraft(): удаляет черновик, сессия пуста.
   - Если ActiveTrainingVM создаётся лениво при переходе —
     решить, как встроить restore. Зафиксируй в changelog.

4. Показ alert при старте приложения — где и как:
   - Требование TASKS.md: SlogApp, при старте, если
     черновик есть и не старше 24 часов — .alert
     «Продолжить тренировку?» с кнопками «Продолжить» /
     «Удалить черновик».
   - Вариант А (рекомендую): SlogApp на authenticated-
     ветке в .task читает DraftStorage. Если черновик
     есть и isRestorable → показывает .alert на корневом
     View. «Продолжить» → переключить таб на «Тренировка»
     и передать черновик в TrainingHomeVM.restore(from:).
     «Удалить черновик» → DraftStorage.delete().
     Как передать черновик в TrainingHomeVM: через
     @State в SlogApp + binding в MainTabView (MainTabView
     переключает selection на .training и при переходе
     вызывает restore), или через environment. Реши и
     зафиксируй.
   - Вариант Б: alert в TrainingHomeView (при первом
     появлении таба «Тренировка»). Проще, но
     пользователь может не увидеть alert, если не зайдёт
     на таб «Тренировка». Менее надёжно.
   - Я за вариант А (alert сразу при старте). Если
     реализация А требует слишком много правок в
     SlogApp/MainTabView — стоп и changelog.
   - Alert показывается ОДИН раз при старте. После
     «Продолжить»/«Удалить» — не повторяется (до
     следующего запуска).
   - Если черновик старше 24 часов — alert не
     показывается, черновик удаляется (молча, при
     старте).

5. Привязка к пользователю:
   - Черновик хранит userId. При загрузке в SlogApp
     (после authenticated) — проверить, что userId
     черновика совпадает с текущим. Если нет — удалить
     черновик (чужой).
   - При signOut — удалить черновик (минимальная правка
     AuthSession.signOut, если нужно; иначе — проверка
     userId при следующем входе).
   - Если правка AuthSession нужна — стоп и changelog
     (или минимальная правка, как в Task 10).

6. Тесты (SlogTests/DraftStorageTests.swift):
   - DraftStorage: save / load / delete; corrupted file
     → nil (не краш); отсутствие файла → nil;
     кодирование/декодирование JSON (все поля
     TrainingDraft, включая вложенные DraftExercise /
     DraftSet).
   - isRestorable: startTime 23 ч назад → true; 24 ч 1
     мин назад → false; ровно 24 ч → граница (решить и
     зафиксировать).
   - Автосохранение с debounce: замокать время/задачу,
     проверить, что при серии изменений сохраняется
     последнее состояние (не каждое); сохранение не
     блокирует.
   - ActiveTrainingVM.restore(from:): упражнения, подходы
     (weight/reps/rest/isCompleted), comment, sRPE,
     startTime, trainingDate восстановлены; rest-таймер
     idle.
   - save() успех → черновик удалён.
   - Удаление тренировки → черновик удалён.
   - mode == edit: черновик не сохраняется.
   - Alert (если тестируется на уровне VM/логики):
     черновик < 24h → показывается; нет / стар →
     не показывается; чужой userId → удаляется.

Чего НЕ делать:
- Не реализовывать offline-режим, синхронизацию,
  SwiftData.
- Не трогать Features/Analytics/, Features/Heatmap/,
  Features/TrafficLight/, Features/Templates/,
  Features/Exercises/, Features/Calendar/,
  Features/Profile/.
- Не трогать Core/Models/, Core/Networking/,
  Core/Services/, Core/UI/.
- Не сохранять черновик для mode == edit.
- Не сохранять restTimerState (running) — при
  восстановлении idle.
- Не показывать alert, если черновик старше 24 часов
  или чужой.
- Не блокировать UI при автосохранении (фон).

Проверка из frontend/Slog/:
xcodebuild -project Slog.xcodeproj -scheme Slog
-destination 'platform=iOS Simulator,name=iPhone 17' -quiet build
exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: где лежит черновик (Documents
directory, имя файла, userId), формат TrainingDraft,
debounce (500 мс, как реализован), где показывается
alert (SlogApp или TrainingHomeView), как черновик
передаётся в TrainingHomeVM.restore, привязка к
пользователю (userId, signOut), что с restTimerState,
какие тесты, что проверить в симуляторе (записать
подходы → убить приложение → запустить → alert →
продолжить → данные на месте), нужна ли ручка (нет).
```

**Критерий приёмки:** записал 2 подхода → убил приложение → запустил →
получил алерт «Продолжить?» → восстановил данные.

---

## Task Final 1 — правки и баги

**Промпт:**

```
Прочитай AGENTS.md, frontend/DECISIONS.md, frontend/API_CONTRACT.md. Не читай backend.

Задача Final-1: правки и баги после ручной проверки. Разрешено менять только:
- frontend/Slog/Slog/Features/Exercises/
- frontend/Slog/Slog/Features/TrainingSession/
- frontend/Slog/Slog/Features/TrafficLight/
- frontend/Slog/SlogTests/ExercisesTests.swift
- frontend/Slog/SlogTests/TrainingSessionTests.swift
- frontend/Slog/SlogTests/TrafficLightTests.swift

Не трогать Core/Networking, Core/Models, Core/Storage, другие Features, App, Shell, pbxproj.

1. Редактирование упражнений — единый паттерн.
Сейчас в ExerciseDetailView старый вариант: стрелка назад и две кнопки внизу. Приведи к паттерну TrainingDetailView (Task 10): в режиме редактирования левый верхний угол — стрелка назад (отмена), правый верхний угол — галочка (сохранить и закрыть), внизу — «Удалить» (красная, destructive). Для global-упражнений кнопок редактирования и удаления нет (только просмотр). Для пользовательских — есть. Отмена с изменениями — как в TrainingDetailView: алерт «Отменить изменения?» с «Продолжить редактирование» (.cancel) и «Выйти без сохранения» (.destructive). После сохранения — HapticEngine.success(), возврат в просмотр, данные из ответа сервера. После удаления — HapticEngine.warning(), возврат к списку, refresh списка (не load, чтобы не мигало).

2. Баннер Traffic Light — фикс формы и съезжания.
Сейчас при добавлении первого упражнения баннер съезжает вниз и углы становятся круглее (похоже на Capsule или радиус от высоты), бордер обрезается. Исправь:
- форма — RoundedRectangle(cornerRadius: 16), фиксированный радиус, не Capsule, не height/2;
- бордер — через .overlay(RoundedRectangle(cornerRadius: 16).stroke(...)), не clipShape на изменяющемся контейнере;
- в List зафиксируй .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)) и .listRowBackground(Color.clear), чтобы секция не меняла отступы при появлении упражнений;
- баннер остаётся в List и скроллится вместе с упражнениями (не выносить в VStack над списком).
Проверь, что при пустом списке и при добавлении упражнений баннер не двигается и бордер ровный.

3. Таймер отдыха — ручное редактирование после остановки.
Жизненный цикл:
- пока нет повторений — неактивный плей (уже есть);
- повторения добавлены — кнопка активна (уже есть);
- нажатие на плей — таймер бежит (уже есть);
- нажатие на бегущий таймер — остановка (уже есть);
- повторное нажатие на остановленный таймер — открывается поле ввода MM:SS (как для прошлой даты) с предзаполнением текущим значением rest, кнопки «Готово» и «Отмена», валидация 0–59/0–59, минимум 1 сек. После «Готово» rest обновляется, поле закрывается. Повторное нажатие на таймер снова открывает поле ввода.
- Для прошлой даты поведение не меняется (там уже поле MM:SS).
- Кнопка плей после первого запуска таймера не показывается. Повторный запуск таймера не предусмотрен — только редактирование значения. Если в текущей реализации плей остаётся видимым после остановки — скрой его.
- Не добавляй отдельную иконку «запустить заново» и не добавляй плей рядом с полем.

4. Поиск в ExercisesView.
В разделе «Упражнения» (открывается из шаблонов по иконке гантели) добавь поиск по названию упражнения, как в ExercisePickerView. Локальный, без debounce. Поиск комбинируется с фильтром по группам мышц. При пустом результате — состояние «Ничего не найдено» с кнопкой сброса фильтра/поиска. Не ломай существующий фильтр по группам и чипы.

5. Тесты.
Добавь unit-тесты:
- таймер отдыха: после остановки повторное нажатие открывает поле, ввод MM:SS обновляет rest, валидация (0–59/0–59, минимум 1), отмена не меняет rest, плей после остановки не показывается;
- поиск в ExercisesView: фильтрация по названию, комбинация с группой, пустой результат.
Существующие тесты должны остаться зелёными.

Чего не делать:
- Не трогать AppError.forbidden (403) — задача пропущена, локальные проверки работают.
- Не трогать InlineFieldError — это Final-2.
- Не менять модели Core/Models.
- Не менять APIClient.
- Не менять pbxproj.
- Не добавлять сторонние зависимости.

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: файлы, тесты, что проверено, открытые вопросы, нужна ли ручка.                      
```

## Фикс 3 кнопок в "Продолжить тренировку"

**Промпт:**
```
Продолжение Final-1, та же сессия. Ещё один фикс к тому, что ты сделал.
Алерт «Продолжить тренировку?» на корне MainTabView (draft protection, Task 15). Сейчас там три кнопки: «Продолжить», «Удалить черновик» и системный cancel. «Удалить черновик» и cancel делают одно и то же — это дублирование. Оставь ровно две кнопки:
- «Продолжить» — восстановить сессию (как сейчас);
- «Удалить черновик» (destructive) — deleteDraft() + HapticEngine.warning() (как сейчас).
Кнопку .cancel убери. Проверь, что после удаления .cancel алерт закрывается только по выбору одного из двух действий и не зависает. Проверь, что «Удалить черновик» реально удаляет файл (deleteDraft), а не просто закрывает алерт — если сейчас он только закрывает, это и есть причина, почему ты видел дублирование; исправь.
Разрешено менять только тот файл, где строится этот алерт (MainTabView или связанный draft-alert код). Не трогай DraftStorage, DraftCreateFlow, TrainingHomeVM — логика восстановления и удаления уже готова, меняется только состав кнопок.
Тесты: если есть тест на состав кнопок алерта — поправь. Если нет — достаточно сборки и существующих тестов.
Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build exit 0, затем xcodebuild test exit 0. Никаких новых warnings.
Changelog: одна строка — что изменено, и результат тестов.
```

## Final-2 — полировка UI + InlineFieldError

**Промпт:**
```
Прочитай AGENTS.md, frontend/DECISIONS.md, frontend/API_CONTRACT.md. Не читай backend.

Задача Final-2: полировка UI и InlineFieldError. Разрешено менять:
- frontend/Slog/Slog/Core/UI/ (новый InlineFieldError)
- frontend/Slog/Slog/Features/ (все фичи, осторожно, без изменения логики)
- frontend/Slog/SlogTests/ (дополнить)
Не трогать Core/Networking, Core/Models, Core/Storage, App/SlogApp.swift, Shell/MainTabView, pbxproj.

1. InlineFieldError в Core/UI.
Сейчас компонент показа ошибки под полем дублируется в TrainingSession и Templates. Вынеси в Core/UI/InlineFieldError.swift (публичная struct View). Используй в TrainingSession и Templates вместо локальных копий. Поведение не меняется: красный текст под полем, русское сообщение. Если в других фичах есть такая же копия — тоже замени. Не меняй тексты ошибок.

2. Полировка по чек-листу AGENTS §6.
Пройдись по всем экранам Features/ и проверь:
- Dark mode: контраст текста и фонов, особенно на карточках, баннерах, чипах, графиках. Проверять в dark mode первым.
- Dynamic Type до .accessibility3: layout не ломается, текст не обрезается, кнопки не уезжают. Если где-то фиксированные высоты — замени на гибкие.
- Все списки имеют 4 состояния: loading / loaded / empty / error. Если где-то нет — добавь.
- Haptics на destructive и confirm actions: удаление, сохранение, выход. Проверь, что HapticEngine вызывается.
- Skeleton-загрузка: используй SkeletonListView из Core/UI в списках при loading, где это уместно (не на всех экранах, а где список). Если уже есть ProgressView — можно оставить, но skeleton предпочтительнее для списков.
- Отступы соответствуют Theme (Core/UI/Theme.swift): 4/8/12/16/24/32, радиусы 8/12/16/20. Найди хардкод-числа и замени на константы, где явно.
- Accessibility label на иконках-кнопках: все кнопки с иконкой без текста должны иметь accessibilityLabel.
- Убери TODO, try!, fatalError в не-precondition путях. Если try! в тестах — можно оставить. Если fatalError в невозможной ветке — замени на preconditionFailure или обработай.
Не делай редизайн, не меняй навигацию, не меняй логику. Только полировка.

3. Тесты.
Если менял логику (например, состояния списков, валидацию) — добавь/поправь unit-тесты. Если только UI — достаточно сборки и существующих тестов. Проверь, что все старые тесты зелёные.

Чего не делать:
- Не трогать Auth (готова).
- Не трогать Core/Networking, Core/Models, Core/Storage.
- Не менять AppLocale.
- Не менять pbxproj.
- Не добавлять зависимости.
- Не делать Final-1 и Final-3 (это отдельные задачи).

Проверка: build + test exit 0. Никаких новых warnings.

Changelog: что исправлено по каждому пункту, что уже было ок, какие файлы затронуты, тесты.
```

## Final-3 — локализация: миграция строк

**Промпт:**
```
Прочитай AGENTS.md, frontend/DECISIONS.md, frontend/API_CONTRACT.md. Не читай backend.

Задача Final-3: миграция inline-русских строк в Localizable.xcstrings. Разрешено менять:
- frontend/Slog/Slog/Features/ (все строки)
- frontend/Slog/Slog/Core/UI/ (строки)
- frontend/Slog/Slog/Resources/Localizable.xcstrings (создать)
- frontend/Slog/SlogTests/ (только если тесты проверяют конкретные строки)
Не трогать Core/Models/JSONCoding.swift, pbxproj, backend, AppLocale.swift (оставить ru_RU), Core/Networking, Core/Storage, App/SlogApp.swift.

1. Найди все inline-русские строки, которые видит пользователь, в Features/ и Core/UI/ (кроме комментариев в коде). Замени на ключи вида "feature.screen.element" (например, "auth.login.button", "calendar.empty.title", "training.save.title"). Ключи — латиница, точка, нижний регистр, без пробелов. Не используй русский текст как ключ.

2. Для SwiftUI Text: если строка — литерал без интерполяции, Text("...") уже работает как LocalizedStringKey — просто замени литерал на ключ. Если строка интерполирована (Text("Привет, \(name)")), используй String(localized:) с ключом и форматом, либо Text с ключом и аргументами. Для строк, формируемых в коде (не в Text), используй String(localized: "key") или NSLocalizedString. Проверь, что нигде не осталось Text(verbatim:) с русским текстом и String(format:) без локализации.

3. Создай frontend/Slog/Slog/Resources/Localizable.xcstrings в формате Xcode String Catalog (JSON):
- "sourceLanguage": "ru"
- "strings": { "key": { "localizations": { "ru": { "stringUnit": { "state": "translated", "value": "русский текст" } }, "en": { "stringUnit": { "state": "translated", "value": "english text" } } } } }
Язык по умолчанию — ru. Для en дай качественные переводы. Если строка сложная и перевод неочевиден — оставь перевод с пометкой в комментарии, но не пустой. Для строк с плейсхолдерами (например, "Упражнение %d") сохрани плейсхолдеры в обоих языках.

4. Оставь AppLocale.current = ru_RU. Не переключай на Locale.current. Это сделает человек после добавления локализаций в Xcode UI. Не меняй AppLocale.swift.

5. Не добавляй Localizable.xcstrings в pbxproj. Человек добавит файл в проект через Xcode UI (File → Add Files to Slog), если синхронизированные группы Xcode его не подхватят автоматически. Ты только создаёшь файл в Resources/. Проверь, что папка Resources/ существует; если нет — создай.

6. Проверь, что все строки, которые видит пользователь, используют ключи. Если где-то строка формируется динамически (например, "Упражнение \(id)") — используй String(localized:) с форматом. Не переводи комментарии в коде. Не меняй логику, навигацию, поведение.

7. Тесты: если тесты проверяют конкретные русские строки — поправь на ключи или на локализованные значения через AppLocale (но AppLocale остаётся ru_RU, так что русские значения должны остаться русскими). Если тесты не проверяют строки — не трогай. После миграции сборка и тесты exit 0. Если строк слишком много и ты не успеваешь — остановись, зафиксируй прогресс в changelog, сообщи, что осталось. Но старайся завершить.

Чего не делать:
- Не менять AppLocale.current.
- Не менять JSONCoding.swift.
- Не трогать pbxproj.
- Не добавлять зависимости.
- Не переводить комментарии в коде.
- Не менять логику.
- Не трогать AboutView (заглушка Post-MVP).

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: сколько строк мигрировано, список ключей (или сводка по фичам), какие файлы затронуты, что нужно человеку (добавить файл в проект, если не подхватился; добавить локализации Russian и English в Target → Info → Localizations), что осталось, если не всё. Отдельной строкой: подтверждение, что AppLocale.current не менялся и pbxproj не тронут.
```

## Final-3.1 — plain text, самодостаточный

**Промпт:**
```
Прочитай AGENTS.md, frontend/DECISIONS.md. Не читай backend.

Мини-задача Final-3.1: переключение AppLocale на Locale.current. Разрешено менять только:
- frontend/Slog/Slog/Core/Config/AppLocale.swift
- frontend/Slog/SlogTests/ (если тесты проверяют локаль или строки через AppLocale)

Человек уже добавил Localizable.xcstrings в проект (синхронизированные группы Xcode подхватили его автоматически) и добавил локализации Russian и English в Project → Info → Localizations. developmentRegion был en, теперь есть ru и en.

Что сделать:
1. В AppLocale.swift замени AppLocale.current = Locale(identifier: "ru_RU") на AppLocale.current = Locale.current. Если AppCalendar использует AppLocale.current — он подхватит автоматически. Комментарий про «временно ru_RU до Task Final» обнови: теперь Locale.current, мультиязычность работает.
2. Проверь, что сборка exit 0 и тесты exit 0. Если тесты проверяют русские строки через AppLocale и падают на симуляторе с системной локалью en — поправь тесты так, чтобы они не зависели от системной локали: либо проверяй ключи, либо используй явную локаль в тесте (Locale(identifier: "ru_RU")), либо проверяй локализованное значение через String(localized:locale:). Не меняй продакшен-код ради тестов.
3. Никаких других изменений. Не трогай Localizable.xcstrings (если Xcode при сборке добавил ключ вроде e1RM, % — не убирай, это безобидно). Не трогай pbxproj. Не трогай JSONCoding.swift. Не трогай App/SlogApp.swift. Не трогай Core/Networking, Core/Storage, Core/Models.

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog: одна строка — что изменено, результат тестов, и отдельно: если тесты пришлось править — какие и почему. Подтверди, что AppLocale.current теперь Locale.current и что Localizable.xcstrings / pbxproj не тронуты.
```

## Final-4 — plain text, самодостаточный

**Промпт:**
```
Прочитай AGENTS.md, frontend/DECISIONS.md, frontend/API_CONTRACT.md. Не читай backend.

Задача Final-4: интерактивная карта тела (схема нагрузки по мышцам) в разделе «Аналитика» → «Нагрузка по мышцам» (HeatmapView). Разрешено менять:
- frontend/Slog/Slog/Features/Heatmap/
- frontend/Slog/Slog/Core/UI/ (только если нужен новый переиспользуемый компонент)
- frontend/Slog/SlogTests/HeatmapTests.swift (дополнить) и/или новый SlogTests/BodyMapTests.swift
Не трогать Core/Networking, Core/Models, Core/Storage, App/SlogApp.swift, pbxproj, другие Features (кроме Heatmap).

Что сделать:

1. Схема тела сверху экрана HeatmapView.
Две фигуры рядом: front (слева) и back (справа). Силуэт стоящего человека с чуть отведёнными руками: голова (овал), шея, торс, руки (две полосы/овалы), ноги (две полосы/овалы). Базовый силуэт — нейтральным системным цветом (например, Color(.systemGray5) или Theme.Palette.secondary с opacity). Поверх силуэта — 18 регионов (многоугольники), каждый соответствует группе мышц. Регионы не выходят за пределы силуэта, не перекрываются, между ними зазор 1–2 pt. Заливка региона — цвет уровня с полупрозрачностью как в HeatmapCard (0.35 dark / 0.22 light). Обводка — тот же цвет уровня, но насыщенный (opacity 1.0), толщина 1–1.5 pt. Зазор гарантирует, что бордюры соседних регионов не соприкасаются.

2. Маппинг id → регион (жёстко зашить в коде, словарь [Int: BodyRegionId] или switch). Список id из БД:
1 — Квадрицепсы
2 — Бицепс бедра
3 — Ягодицы
4 — Приводящие
5 — Икры
6 — Нижняя часть спины (разгибатели)
7 — Широчайшие
8 — Трапеции
9 — Ромбовидные / середина спины
10 — Грудь
11 — Передняя дельта
12 — Средняя дельта
13 — Задняя дельта
14 — Бицепс
15 — Трицепс
16 — Пресс
17 — Косые
18 — Предплечья

3. Расположение регионов на силуэте (front/back, зона, форма). Это ориентир для подбора координат; точные точки — на усмотрение агента, но с соблюдением: не перекрываются, внутри силуэта, зазор 1–2 pt.
Front (вид спереди):
- Грудь (10) — верх торса, две симметричные половины по бокам от центра, овал/прямоугольник.
- Передняя дельта (11) — плечо спереди, овал сбоку от верха торса (слева и справа).
- Средняя дельта (12) — плечо сбоку, овал (на обеих фигурах: front и back).
- Бицепс (14) — передняя часть руки между плечом и предплечьем, вытянутый овал.
- Пресс (16) — центр торса, вертикальная полоса (можно 2–3 сегмента).
- Косые (17) — по бокам от пресса, две симметричные полосы.
- Квадрицепсы (1) — передняя часть бедра, две симметричные половины, вытянутый овал.
- Приводящие (4) — внутренняя часть бедра, две симметричные полосы ближе к центру.
- Предплечья (18) — нижняя часть руки (от локтя до кисти), вытянутый овал.
Back (вид сзади):
- Трапеции (8) — верх спины от шеи к плечам, две симметричные половины или V-образная.
- Ромбовидные / середина спины (9) — центр верха спины между лопатками, ромб/овал.
- Широчайшие (7) — по бокам спины, две симметричные половины от подмышек к пояснице.
- Нижняя часть спины (6) — низ спины (поясница), горизонтальная полоса/овал.
- Задняя дельта (13) — задняя часть плеча, овал сбоку.
- Трицепс (15) — задняя часть руки, вытянутый овал.
- Бицепс бедра (2) — задняя часть бедра, две симметричные половины, вытянутый овал.
- Ягодицы (3) — две симметричные половины, овал/полукруг.
- Икры (5) — задняя часть голени, две симметричные половины, вытянутый овал.
- Средняя дельта (12) — на обеих фигурах (см. front).

4. Данные и цвета.
Источник — GET /analytics/musclemap/ (7 дней), уже есть в HeatmapService. Модель MuscleGroupLoad (id, name, coefficient) не менять. Цвет уровня — AppConfig // MARK: - Heatmap: [0,5) серый, [5,10) синий, [10,20) зелёный, [20,∞) красный. Пороги не менять. Для региона: если группа есть в ответе — цвет по coefficient; если группы нет в ответе — серый (уровень 0). Если бэк вернул id, которого нет в маппинге — в таблице внизу показываем (как сейчас), на схеме не заливаем (регион серый/пропуск).

5. Таблица внизу.
Существующая сетка карточек (LazyVGrid adaptive min 110 pt) остаётся, всегда развёрнута, без кнопки «Свернуть/развернуть». Сортировка — по coefficient убыванию, при равенстве по name (как сейчас). Не менять.

6. Empty state (ответ []).
Схема серая (все регионы серые, уровень 0), под схемой — текущие тексты «Нет данных за последние 7 дней» / «Нагрузка появится после сохранённой тренировки». Сетка карточек при empty не показывается (как сейчас). Pull-to-refresh остаётся.

7. VoiceOver.
Схема — один accessibility-элемент с accessibilityLabel «Схема нагрузки по мышцам за 7 дней» и accessibilityValue (например, «Затронуто N групп из 18» или перечисление уровней). Таблица внизу озвучивается как обычно. Регионы по отдельности не озвучиваются.

8. Масштабируемость.
Две фигуры рядом (front слева, back справа), масштабируются под ширину экрана. На SE 3 (375×667) — тоже рядом, мельче, без переключения на вертикальную компоновку. Высота схемы — разумная (например, 300–400 pt, зависит от ширины), без обрезки.

9. Тесты.
Добавить в HeatmapTests (или новый BodyMapTests):
- маппинг id → регион: все 18 id из списка выше имеют регион;
- неизвестный id (например, 999) — не ломает, в таблице есть, на схеме нет;
- empty state: все регионы серые;
- уровень цвета по coefficient (уже есть — не дублировать, если есть);
- VoiceOver label схемы.
Существующие тесты Heatmap должны остаться зелёными.

Чего не делать:
- Не менять Core/Models (MuscleGroupLoad и др.).
- Не менять HeatmapService, APIClient.
- Не менять AppConfig (пороги Heatmap).
- Не менять сортировку таблицы.
- Не добавлять кнопку «Свернуть/развернуть».
- Не добавлять подписи групп на схеме (текстом) — только таблица внизу.
- Не добавлять сторонние зависимости (SVG-рендер и т.п. — только SwiftUI Path/Canvas).
- Не трогать pbxproj.
- Не трогать другие Features, App, Shell.

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog по §8 AGENTS.md: файлы, тесты, как подобраны координаты (кратко), скриншот схемы в симуляторе (front+back) — приложи или опиши, как выглядит, чтобы человек мог проверить. Отдельной строкой: подтверждение, что Core/Models, HeatmapService, AppConfig, pbxproj не тронуты.
```

## Final-4.1 — plain text, новая сессия

**Промпт:**
```
Прочитай AGENTS.md, frontend/DECISIONS.md. Не читай backend.

Мини-задача Final-4.1: сглаживание силуэта и регионов на карте тела (Final-4) + VoiceOver-строки в Localizable.xcstrings. Разрешено менять:
- frontend/Slog/Slog/Features/Heatmap/ (BodyMapGeometry.swift, BodyMapView.swift, при необходимости BodyMapSummary.swift)
- frontend/Slog/Slog/Resources/Localizable.xcstrings (добавить 2 ключа)
- frontend/Slog/SlogTests/BodyMapTests.swift (если тесты геометрии нужно поправить)

Не трогать Core/Models, HeatmapService, AppConfig, pbxproj, Core/Networking, Core/Storage, App/SlogApp.swift, другие Features.

1. Сглаживание регионов (rounded polygon).
Сейчас регионы — многоугольники с прямыми углами. Скругли углы у каждого региона: в каждой вершине отступить по двум рёбрам на радиус r (например, 4–6 единиц холста, ~7–10 pt на экране), соединить квадратичной кривой через вершину (addQuadCurve). Форма региона не меняется, углы становятся мягкими. Применить ко всем 18 регионам на обеих фигурах (front/back). Радиус подбери так, чтобы на SE 3 и на iPhone 13 Pro углы читались как скруглённые, но регион не «съедался» до исчезновения.

2. Сглаживание силуэта.
Базовый силуэт (торс, плечи, руки, бёдра, голени) сейчас тоже из прямых. Замени прямые на кривые: торс — скруглённый прямоугольник/овал, плечи — дуги, руки и ноги — вытянутые скруглённые формы (addRoundedRect или кривые Безье). Голова уже овал. Цель — силуэт читается как человек, без резких углов. Не меняй расположение регионов и их относительные позиции — только форму контуров.

3. Проверка геометрии.
Тесты BodyMapTests (регионы внутри силуэта, зазор между регионами не меньше 0.9 единицы холста) должны остаться зелёными. Скругление уменьшает регион, поэтому зазор не должен уменьшиться. Если тест на зазор стал падать — поправь порог осознанно (не ломай инвариант «регионы не перекрываются»), опиши в changelog.

4. VoiceOver-строки — финализировать ключи в Localizable.xcstrings.
Xcode при сборке Final-4 уже авто-экстрактил два ключа:
- heatmap.body_map.a11y.label (ru: "Схема нагрузки по мышцам за 7 дней", state: new)
- heatmap.body_map.a11y.value (ru: "Затронуто групп: %1$lld из %2$lld", state: new)
En-значений нет. Заверши:
- для обоих ключей добавь en-значения:
  - label: "Muscle load map for the last 7 days"
  - value: "Groups engaged: %1$lld of %2$lld"
- state: "new" → "translated" (для ru и en);
- extractionState: "extracted_with_value" оставь — это нормально;
- если в коде BodyMapView строки VoiceOver ещё не используют эти ключи (захардкожены) — замени на String(localized: "heatmap.body_map.a11y.label") и String(localized: "heatmap.body_map.a11y.value", defaultValue: ...) с двумя аргументами. Если уже используют — не трогай, просто проверь соответствие плейсхолдеров;
- дубликатов ключей не оставляй, если есть — удали лишние.
Имена ключей heatmap.body_map.a11y.* (с подчёркиванием body_map, не bodymap) — оставь как есть, менять не нужно.

5. Рендер для проверки.
Как в Final-4, отрендери схему в PNG (по коду, не скриншотом) с тестовыми уровнями: /tmp/slog_bodymap/bodymap_light.png, bodymap_dark.png, bodymap_se.png. Приложи пути в changelog, чтобы человек мог посмотреть до сборки в симуляторе.

6. Тесты.
Добавь/поправь тесты: скругление не ломает инварианты (регионы внутри силуэта, зазор), VoiceOver-строки используют ключи (если есть тест на label/value — поправь на String(localized:)). Существующие тесты BodyMapTests и HeatmapTests должны остаться зелёными.

Чего не делать:
- Не менять расположение регионов (какая группа где) — только форму контуров.
- Не менять цвета, пороги, сортировку таблицы.
- Не добавлять кнопку «Свернуть/развернуть», подписи на схеме.
- Не добавлять зависимости.
- Не трогать pbxproj, Core/Models, HeatmapService, AppConfig.

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog: файлы, радиус скругления, что изменилось в силуэте, пути к PNG-рендерам, результат тестов. Подтверди, что Localizable.xcstrings обновлён (2 ключа), pbxproj/Core/Models/HeatmapService/AppConfig не тронуты.
```

## Final-4.2 — plain text, новая сессия

**Промпт:**
```
Прочитай AGENTS.md, frontend/DECISIONS.md. Не читай backend.

Мини-задача Final-4.2: на карте тела (Features/Heatmap/BodyMapView.swift, BodyMapGeometry.swift) front и back сейчас различаются только формой мышц — с первого взгляда не понять, где перед, где зад. Добавь два визуальных маркера: глаза на front, форма стоп разная на front и back. Разрешено менять:
- frontend/Slog/Slog/Features/Heatmap/BodyMapGeometry.swift
- frontend/Slog/Slog/Features/Heatmap/BodyMapView.swift
- frontend/Slog/SlogTests/BodyMapTests.swift (если тесты геометрии нужно дополнить)
Не трогать: Localizable.xcstrings (новых текстов нет), Core/Models, HeatmapService, AppConfig, pbxproj, Core/Networking, Core/Storage, App/SlogApp.swift, другие Features.

1. Глаза на front (только front, на back — ничего).
Не две точки. Реалистичная форма в масштабе силуэта (голова — овал, примерно 10–14 единиц ширины холста, уточни по BodyMapGeometry). Предлагаемый состав:
- веко: верхняя дуга и нижняя дуга (две квадратичные/кубические кривые), смыкающиеся в уголках → миндалевидный контур;
- радужка/зрачок: маленький заполненный круг внутри века, чуть темнее силуэта (systemGray3 или systemGray4 на светлом фоне, соответственно светлее на тёмном — используй системный цвет, который читается в обеих темах);
- опционально: бровь — короткая дуга над веком, та же толщина/цвет, что у века. Если на рендере выглядит лишним — убери, оставь только глаз.
Не делай нос, рот, ресницы, блики — это силуэт, не портрет. Глаза должны читаться как глаза, но не выглядеть мультяшно или жутко. Не делай их большими относительно головы — пропорция как у человека (глаз ≈ 1/5 ширины головы).

2. Стопы (разные на front и back).
Сейчас стопы — овалы/скруглённые формы, одинаковые на обеих фигурах. Сделай:
- front: стопа с зоной пальцев — передний край шире, слегка скруглён, можно добавить 1–2 деликатные дуги/насечки, намекающие на пальцы (не 5 отдельных точек — читаемость на масштабе важнее). Направление — носки вперёд (видны).
- back: пятка — более узкая, округлая (полукруг/скруглённый прямоугольник), без пальцев.
Стопы в масштабе силуэта маленькие (проверь по BodyMapGeometry), поэтому детали — минимальные, только чтобы силуэт читался. Если пальцы на front не читаются на рендере — оставь только более широкий скруглённый передний край (разница в ширине front vs back), это уже даст сигнал.

3. Палитра.
Глаза и стопы рисуются системными цветами (не цветами уровня нагрузки — они не регионы). Например, веко/бровь — systemGray3 (или systemGray4), зрачок — темнее на светлом / светлее на тёмном через Color(.systemGray) или Color(.label) с opacity. Стопы — те же цвета, что силуэт (systemGray5), либо чуть темнее, чтобы читались на фоне силуэта. Проверь в dark и light.

4. Геометрия и тесты.
- Глаза и стопы не должны выходить за пределы головы/силуэта (стопы — часть силуэта, глаза — внутри овала головы).
- Регионы, цвета, пороги, сортировка, VoiceOver — не меняй.
- Тесты BodyMapTests: если добавляешь новые пути (глаза, стопы) — проверь инварианты (внутри силуэта, не перекрывают регионы). Если тесты геометрии не ломаются — не трогай. Существующие тесты должны остаться зелёными.

5. Рендер для проверки.
Отрендери PNG по коду (как в Final-4.1): /tmp/slog_bodymap/bodymap_light.png, bodymap_dark.png, bodymap_se.png (ширина 375 pt). Приложи пути в changelog. Если на первом рендере глаза/стопы выглядят плохо (мультяшно, жутко, не читаются) — сделай вторую итерацию (упростить/уменьшить/сменить форму), опиши в changelog, что менял. Финальный рендер — тот, что считаешь удачным.

Чего не делать:
- Не добавлять подписи «Спереди»/«Сзади» — только глаза и стопы.
- Не менять расположение регионов, цвета уровня, пороги, сортировку, VoiceOver.
- Не трогать Localizable.xcstrings (новых текстов нет).
- Не добавлять зависимости.
- Не трогать pbxproj, Core/Models, HeatmapService, AppConfig.

Проверка: cd frontend/Slog && xcodebuild -project Slog.xcodeproj -scheme Slog -destination 'platform=iOS Simulator,name=iPhone 17' -quiet build exit 0, затем xcodebuild test exit 0. Никаких новых warnings.

Changelog: файлы, как нарисованы глаза (форма, цвет, пропорция) и стопы (front/back), пути к PNG-рендерам, была ли вторая итерация, результат тестов. Подтверди, что Localizable.xcstrings, pbxproj, Core/Models, HeatmapService, AppConfig не тронуты.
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