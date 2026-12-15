# API_CONTRACT.md — Slog API (для iOS-клиента)

Источник: `openapi.json` (SLog API 1.0.0, OpenAPI от FastAPI) + точечная сверка с
`backend/main.py`, `backend/schemas.py`, `backend/crud.py`, `backend/secure.py`,
`backend/config.py`, `backend/models.py`.

Это **единственный источник правды по API** для фронта. Если поведение бэкенда
расходится с OpenAPI — ниже указано фактическое поведение с пометкой ⚠️.

---

## 1. База URL и конфигурация

- Префикса версии (`/api/v1`) **нет**. Все пути — от корня сервера.
- Блок `servers` в OpenAPI отсутствует; хост и порт задаются только способом запуска:
  ```bash
  uvicorn backend.main:app --reload            # по умолчанию http://127.0.0.1:8000
  uvicorn backend.main:app --host 0.0.0.0 --port 8000   # доступ с устройства в локальной сети
  ```
- Схема: `http` (TLS на бэкенде не настроен). Для iOS-симулятора/устройства
  нужен ATS-exception для dev-хоста (решается в задаче настройки конфигурации).
- Рекомендуемая конфигурация на фронте: `baseURL` в `Core/Config/` по build-конфигурации
  (Debug: `http://127.0.0.1:8000`; для физического устройства — IP машины в LAN).
- CORS не настроен (для нативного клиента не важно).
- Swagger UI: `GET /docs`, схема: `GET /openapi.json`.
- **Слэши в конце пути значимы.** Почти все пути заканчиваются на `/`; исключения —
  `PUT/DELETE /calendar/{date}/{id}` (без слэша). При несовпадении FastAPI отвечает
  `307 Temporary Redirect`. Фронт должен формировать пути строго как в таблице ниже.
- Формат тел: `application/json` (UTF-8), кроме `POST /signin/` — `application/x-www-form-urlencoded`.

---

## 2. Авторизация

### 2.1. Схема

- OAuth2 Password Flow (`OAuth2PasswordBearer`, `tokenUrl = "signin"`), JWT.
- Заголовок: `Authorization: Bearer <access_token>`.
- Payload access-токена: `{"sub": "<email>", "exp": <unix-time>}`; refresh-токена —
  `{"sub": "<email>", "type": "refresh", "exp": <unix-time>}`. Алгоритм и секрет — из `.env`
  бэкенда (`ALGORITHM`, `SECRET_KEY`). Клиент токены не декодирует — хранит как строки.
- **Время жизни access-токена**: `ACCESS_TOKEN_EXPIRE_MINUTES` из `.env` бэкенда
  (dev: 90 минут; `expires_in` в ответе **не возвращается**).
- **Время жизни refresh-токена**: `REFRESH_TOKEN_EXPIRE_DAYS` (по умолчанию 30 дней).
- Refresh-токен не принимается защищёнными ручками (`401`), access — ручкой `/refresh/` (`401`).
- **Ручки logout нет** (токены stateless, отзыва нет) — logout чисто клиентский.

### 2.2. Регистрация — 2 шага

1. `POST /signup/user_credentials/` — создать учётку (без авторизации).
2. `POST /signin/` — получить токен.
3. `POST /signup/profile/` (с токеном) — создать профиль (имя, вес, рост, дата рождения, пол).

`last_name` в профиле необязателен. Без шага 3 большинство функций недоступны: `GET /user/` вернёт `404`, а создание
тренировки упадёт с `500` (FK `calendar.user_id → users.id`).
Признак «профиль не заполнен» для роутинга онбординга: `GET /user/` → `404`.

#### `POST /signup/user_credentials/`
Запрос (`UserCredentialsInSchema`):
```json
{ "login": "user@example.com", "password": "secret" }
```
Ответ `200` (`UserCredentialsOutSchema`):
```json
{ "login": "user@example.com", "created_at": "2025-01-31T12:34:56.123456" }
```
Ошибки: `400` — почта уже используется; `422` — невалидный email / пароль > 255 символов.
⚠️ `created_at` — без таймзоны (naive datetime сервера).
⚠️ В БД `login` ограничен 50 символами — более длинный email даст `500`.

### 2.3. Вход

#### `POST /signin/`
`Content-Type: application/x-www-form-urlencoded` (`Body_login_signin__post`):

| Поле | Тип | Обяз. | Примечание |
|---|---|---|---|
| `username` | string | да | **email** пользователя |
| `password` | string | да | |
| `grant_type` | string \| null | нет | если передан — строго `password` |
| `scope` | string | нет | default `""` |
| `client_id` | string \| null | нет | не используется |
| `client_secret` | string \| null | нет | не используется |

Пример тела: `username=user%40example.com&password=secret` (значения percent-encoded).

Ответ `200` (`Token`):
```json
{ "access_token": "<jwt>", "refresh_token": "<jwt>", "token_type": "bearer" }
```
Ошибки: `401` `{"detail":"Incorrect username or password"}` + заголовок `WWW-Authenticate: Bearer`; `422` — не переданы поля.

#### `POST /refresh/`
`Content-Type: application/json`, без `Authorization`. Тело (`RefreshTokenInSchema`):
```json
{ "refresh_token": "<jwt>" }
```
Ответ `200` (`Token`) — **новая пара** токенов (сохранить оба, старый refresh при этом
остаётся валидным до своего `exp`).
Ошибки: `401` `{"detail":"Invalid refresh token"}` — битый/истёкший refresh, передан access-токен,
пользователь удалён; `422` — нет поля `refresh_token`.

### 2.4. Истечение / невалидность токена

Любая защищённая ручка при отсутствии, истечении или невалидности токена, а также если
пользователь удалён, отвечает:
```
401 Unauthorized
WWW-Authenticate: Bearer
{"detail": "Not authenticated"}                 // нет заголовка Authorization
{"detail": "Could not validate credentials"}    // истёк / битый токен
```

**Что делать фронту** (схема `AuthRefresher` из AGENTS.md):
1. На `401` от защищённой ручки — single-flight `POST /refresh/` с сохранённым refresh-токеном.
2. Успех → сохранить новую пару в Keychain, повторить исходный запрос один раз.
3. `401` от `/refresh/` (или нет refresh-токена) → удалить токены из Keychain,
   `AuthSession` → `.unauthenticated`.
4. `401` от `/signin/` — это неверный логин/пароль, refresh не делать.

Logout — чисто клиентский: удалить оба токена из Keychain.

---

## 3. Эндпоинты

Обозначения: 🔒 — нужен `Authorization: Bearer`; 👑 — только роль `admin`
(иначе `403 {"detail":"У Вас недостаточно прав для выполнения данного действия"}`).
Все ответы `200 OK` (других success-кодов, например `201/204`, API не использует).
У каждой 🔒-ручки дополнительно возможен `401` (п. 2.4); у ручек с параметрами/телом — `422`
(ошибка валидации, п. 6); у любой — `500`.

### 3.1. Сводная таблица

| # | Метод | Путь | Auth | Тело | Ответ 200 |
|---|---|---|---|---|---|
| 1 | POST | `/signup/user_credentials/` | — | `UserCredentialsInSchema` | `UserCredentialsOutSchema` |
| 2 | POST | `/signup/profile/` | 🔒 | `UsersInSchema` | `UsersSchema` |
| 3 | POST | `/signin/` | — | form `Body_login_signin__post` | `Token` |
| 3a | POST | `/refresh/` | — | `RefreshTokenInSchema` | `Token` |
| 4 | GET | `/user/` | 🔒 | — | `UsersSchema` |
| 4a | PUT | `/user/` | 🔒 | `UsersInSchema` | `UsersSchema` |
| 5 | GET | `/user/trainingtemplates/` | 🔒 | — | `[TrainingTemplateAllNameSchema]` |
| 6 | POST | `/typeofexercise/add/` | 🔒👑 | `TypeOfExercisesInSchema` | `TypeOfExercisesOutSchema` |
| 7 | GET | `/typeofexercise/all/` | 🔒 | — | `[TypeOfExercisesOutSchema]` |
| 8 | GET | `/typeofexercise/{id}/` | 🔒 | — | `TypeOfExercisesOutSchema` |
| 9 | DELETE | `/typeofexercise/{id}/` | 🔒👑 | — | `TypeOfExercisesOutSchema` |
| 10 | POST | `/musclegroup/add/` | 🔒👑 | `MuscleGroupInSchema` | `MuscleGroupOutSchema` |
| 11 | GET | `/musclegroup/all/` | 🔒 | — | `[MuscleGroupOutSchema]` |
| 12 | GET | `/musclegroup/{id}/` | 🔒 | — | `MuscleGroupOutSchema` |
| 13 | DELETE | `/musclegroup/{id}/` | 🔒👑 | — | `MuscleGroupOutSchema` |
| 14 | POST | `/exercise/add/` | 🔒 | `ExercisesInSchema` | `ExercisesSchema` |
| 15 | GET | `/exercise/all/` | 🔒 | — | `[ExercisesSchema]` |
| 16 | GET | `/exercise/{id}/` | 🔒 | — | `ExercisesSchema` |
| 16a | PUT | `/exercise/{id}/` | 🔒 | `ExercisesSchema` | `ExercisesSchema` |
| 16b | DELETE | `/exercise/{id}/` | 🔒 | — | `ExercisesSchema` |
| 17 | POST | `/trainingtemplate/add/` | 🔒 | `TrainingTemplateInSchema` | `TrainingTemplateOutSchema` |
| 18 | GET | `/trainingtemplate/all/` | 🔒 | — | `[TrainingTemplateOutSchema]` |
| 19 | PUT | `/trainingtemplate/{id}/` | 🔒 | `TrainingTemplateInSchema` | `TrainingTemplateOutSchema` |
| 20 | DELETE | `/trainingtemplate/{id}/` | 🔒 | — | `TrainingTemplateOutSchema` |
| 20a | GET | `/calendar/?date_from=&date_to=` | 🔒 | — | `[CalendarOutSchema]` |
| 21 | POST | `/calendar/{date}/` | 🔒 | `CalendarInSchema` | `CalendarOutWithProgressSchema` |
| 22 | GET | `/calendar/{date}/` | 🔒 | — | `[CalendarOutSchema]` |
| 23 | PUT | `/calendar/{date}/{id}` | 🔒 | `CalendarOutSchema` | `CalendarOutWithProgressSchema` |
| 24 | DELETE | `/calendar/{date}/{id}` | 🔒 | — | `CalendarOutSchema` |
| 25 | GET | `/analytics/musclemap/` | 🔒 | — | `[MuscleGroupCoefSchemaForMuscleMap]` |
| 25a | GET | `/analytics/e1rm/?exercise_id=&date_from=&date_to=` | 🔒 | — | `[E1RMSchema]` |
| 26 | GET | `/analytics/acwr/` | 🔒 | — | `number` |
| 26a | GET | `/analytics/session_load/?date_from=&date_to=` | 🔒 | — | `[CalendarSessionLoad]` |

Path-параметры: `id` — `integer`; `date` — `string`, формат `date` (`YYYY-MM-DD`, например `2025-01-31`).
Query-параметры — только у `GET /calendar/` (`date_from`, `date_to`: `date`, обяз.),
`GET /analytics/e1rm/` (`exercise_id`: `integer`, `date_from`, `date_to`: `date`, все обяз.) и
`GET /analytics/session_load/` (`date_from`, `date_to`: `date`, обяз.).

### 3.2. Детали по ручкам

#### Auth / Profile

**1. `POST /signup/user_credentials/`** — см. п. 2.2.

**2. `POST /signup/profile/`** 🔒 — создание профиля текущего пользователя.
`id` профиля = `id` учётки из токена.
Тело `UsersInSchema`, ответ `UsersSchema`.
Коды: `200`, `401`, `422`, `500` (в т.ч. при повторном создании профиля — ⚠️ не `409`/`400`).

**3. `POST /signin/`** — см. п. 2.3.

**3a. `POST /refresh/`** — см. п. 2.3.

**4. `GET /user/`** 🔒 — профиль текущего пользователя (`UsersSchema`).
Коды: `200`, `401`, `404` `"Пользователя с ID N не существует."` (профиль не создан), `500`.

**4a. `PUT /user/`** 🔒 — изменение профиля, **полная замена**: тело `UsersInSchema`
(не переданный `last_name` станет `null`), ответ `UsersSchema`.
Коды: `200`, `401`, `404` (профиль ещё не создан), `422`, `500`.

**5. `GET /user/trainingtemplates/`** 🔒 — краткий список шаблонов пользователя
(`[{id, name}]`) для пикера.
Коды: `200`, `401`, `404` (у пользователя нет шаблонов → трактовать как **empty state**), `500`.

#### Справочники

**6–9. `/typeofexercise/...`** — тип упражнения (`{id, name}`).
**10–13. `/musclegroup/...`** — группа мышц (`{id, name}`).
Чтение (`GET .../all/`, `GET .../{id}/`) — любому авторизованному пользователю.
Создание и удаление — 👑 только admin (иначе `403`).
Коды: `200`, `400` (дубликат имени при создании), `401`, `403`,
`404` (нет записи по `id`; для `/all/` — список пуст → empty state), `422`, `500`.

#### Exercises

**14. `POST /exercise/add/`** 🔒 — создать пользовательское упражнение (`is_global = false`,
`created_by = id пользователя`).
Тело `ExercisesInSchema`. Коды: `200`, `401`,
`422` — валидация или `{"detail":"Указанного типа упражнения нет."}` /
`{"detail":"Указанной группы мышц не существует."}`, `500`.
`type_of_exercise_id` и `id`/`name` групп мышц брать из `/typeofexercise/all/` и `/musclegroup/all/`.

**15. `GET /exercise/all/`** 🔒 — все упражнения пользователя **и** глобальные (`is_global = true`).
Коды: `200`, `401`, `404` `"Отсутствует список упражнений"` (→ empty state), `500`.

**16. `GET /exercise/{id}/`** 🔒 — своё или глобальное упражнение по `id`.
Коды: `200`, `401`, `404` `"У вас нет такого упражнения"` (нет или чужое приватное), `422`, `500`.

**16a. `PUT /exercise/{id}/`** 🔒 — изменить упражнение.
Тело — **`ExercisesSchema`** (полный объект: `id`, `name`, `created_by`, `type_of_exercise_id`,
`muscle_group_in_exercise`, `is_global`), не `ExercisesInSchema`. Удобно отправлять объект из GET
с изменёнными `name`, `type_of_exercise_id`, `muscle_group_in_exercise`.
Ответ `ExercisesSchema` (обновлённое упражнение).
Коды (openapi.json): `200`, `422`; плюс общие `401`, `500`.
⚠️ Коды отказа для глобального/чужого упражнения в openapi.json не описаны (по словам человека —
`403`). Фронт глобальные упражнения не редактирует.

**16b. `DELETE /exercise/{id}/`** 🔒 — удалить упражнение, возвращает удалённое (`ExercisesSchema`).
Коды (openapi.json): `200`, `422`; плюс общие `401`, `500`.
⚠️ Как для PUT: отказ для глобального/чужого в openapi.json не описан (по словам человека — `403`).

#### Templates

**17. `POST /trainingtemplate/add/`** 🔒 — создать шаблон. Тело `TrainingTemplateInSchema`.
Коды: `200`, `401`, `422` (в т.ч. `"Указанного упражнения не существует."`), `500`.
⚠️ Существование проверяется только для последнего упражнения в `details`.

**18. `GET /trainingtemplate/all/`** 🔒 — все шаблоны пользователя с `details`.
Коды: `200`, `401`, `404` `"У пользователя нет шаблонов тренировок."` (→ empty state), `500`.

**19. `PUT /trainingtemplate/{id}/`** 🔒 — полная замена `name` и `details`.
Коды: `200`, `401`, `404` (шаблон не найден), `422`, `500`.
⚠️ Владелец шаблона не проверяется.

**20. `DELETE /trainingtemplate/{id}/`** 🔒 — удалить, возвращает удалённый шаблон.
Коды: `200`, `401`, `404`, `422`, `500`.

#### Calendar / Training Session

**21. `POST /calendar/{date}/`** 🔒 — сохранить тренировку за дату.
Тело `CalendarInSchema`. Фронт отправляет **только**: `sRPE`, `time`, `training_details`
(в каждом элементе — только `exercise_id` и `sets`), `comment`.
Расчётные поля (`total_weight`, `max_weight`, `total_reps`, `sets_count`,
`*_exercise`, `session_load`) **не отправлять** — бэкенд считает их сам и возвращает.
Расчёт на бэкенде:
- `total_weight_exercise = Σ weight × repetitions`, `total_reps_exercise = Σ repetitions`,
  `max_weight_exercise = max(weight)`, `sets_count_exercise = count(sets)`;
- итоговые `total_weight/total_reps/sets_count` — суммы по упражнениям, `max_weight` — максимум;
- `session_load = sRPE × (time // 60)` — `time` в **секундах**, делится на минуты нацело;
- e1RM упражнения (формула Эпли, только подходы с `repetitions ≤ 12`):
  `weight × (1 + repetitions / 30)`, хранится как максимум за день.

Ответ `CalendarOutWithProgressSchema`: тренировка + `progress` — список упражнений,
у которых e1RM за эту дату превысил исторический максимум; в `progress[].e1rm_daily`
лежит **прирост** (дельта, округлённая до 0.01), а не абсолютное значение.
Названия упражнений в `progress` нет — брать из кэша `/exercise/all/` по `exercise_id`.

Коды: `200`, `401`, `422`, `500`.
⚠️ Фактические ограничения (нарушение → `500` из-за валидации ответа, а не `422`):
- `sRPE` фактически обязателен (1…10): при отсутствии default `0` → `session_load = 0` → `500`;
- `time ≥ 60` секунд (иначе `session_load = 0` → `500`);
- нужен хотя бы один подход (иначе `sets_count`/`total_reps` = `0` → `500`);
- профиль (`/signup/profile/`) должен быть создан, иначе `500`.
Фронт валидирует эти условия до отправки.
Первое в истории выполнение упражнения — не прогресс (в `progress` не попадает).

**22. `GET /calendar/{date}/`** 🔒 — все тренировки за дату.
Коды: `200`, `401`, `404` `"Тренировки отсутствуют в данный день."` (→ empty state), `422`, `500`.

**23. `PUT /calendar/{date}/{id}`** 🔒 — обновить тренировку.
Тело — `CalendarOutSchema` (в OpenAPI — `CalendarOutSchema-Input`): **обязательны**
`id`, `user_id`, `date`, `session_load` (> 0), `time`, `training_details`, `comment`.
Сервер игнорирует присланные `id`/`user_id`/`date`/`session_load` и расчётные поля и
(дата берётся из path; переноса тренировки на другую дату нет),
пересчитывает их (обновляются `sRPE`, `time`, `training_details`, `comment`).
Удобно отправлять объект, полученный из GET, с изменёнными полями.
Ответ `CalendarOutWithProgressSchema`.
Коды: `200`, `401`, `422`, `500`. ⚠️ Несуществующий `id`/дата → `500` (а не `404`).
Те же ⚠️-ограничения, что у POST.

**24. `DELETE /calendar/{date}/{id}`** 🔒 — удалить тренировку, возвращает удалённую.
Коды: `200`, `401`, `404`, `422`, `500`.
⚠️ e1RM-записи за эту дату не удаляются.

**20a. `GET /calendar/?date_from=YYYY-MM-DD&date_to=YYYY-MM-DD`** 🔒 — все тренировки
пользователя за период, границы **включительные** (для месячного календаря).
Отсортированы по `date`, затем по `id`. Нет тренировок → `200 []` (не `404`).
Коды: `200`, `401`, `422` (нет параметра, неверный формат или `date_from > date_to`), `500`.

Все calendar-ручки возвращают поле `date` (`YYYY-MM-DD`).

#### Analytics / Heatmap

**25. `GET /analytics/musclemap/`** 🔒 — тепловая карта мышц за последние 8 дней
(от `сегодня − 7` до `сегодня` включительно, по дате сервера).
Ответ — `[MuscleGroupCoefSchemaForMuscleMap]` (п. 4.2), где `coefficient` = Σ (коэффициент группы в упражнении × число подходов).
Цвета на группу мышц (из документации бэкенда): `0–5` — серый, `5–10` — синий,
`10–20` — зелёный, `> 20` — красный. Группы без нагрузки в ответе отсутствуют.
Коды: `200` (может быть `[]` → empty state), `401`, `500`.
⚠️ Если в тренировке есть упражнение, удалённое из БД, — `500`.

#### Analytics / Traffic Light (ACWR)

**26. `GET /analytics/acwr/`** 🔒 — Acute:Chronic Workload Ratio.
Считается как `Σ session_load за 7 дней / (Σ session_load за 28 дней / 4)` — острая нагрузка
к среднему недельному за 4 недели. Окна заканчиваются вчера (сегодня не учитывается),
ровно 7 и 28 дней включительно. Округление до 0.1. Равномерная нагрузка → `1.0`.
Ответ — голое JSON-число (`number`, не объект), например `1.0`, `0.0`, `1.3`.
Декодировать как `Double`.
Коды: `200`, `401`, `404` `"У вас не было тренировок за последний месяц."` (→ empty state), `500`.
Пороги «светофора» бэкенд не отдаёт (решение — на фронте, см. п. 9).

**25a. `GET /analytics/e1rm/?exercise_id=N&date_from=YYYY-MM-DD&date_to=YYYY-MM-DD`** 🔒 —
история дневного e1RM по упражнению для графика. Ответ `[E1RMSchema]`, отсортирован по `date`;
здесь `e1rm_daily` — **абсолютное** значение (кг), в отличие от `progress`.
Дни с `e1rm_daily = 0` (только свой вес или все подходы > 12 повторений) не возвращаются.
Нет данных → `200 []`.
Коды: `200`, `401`, `422` (нет параметра, неверный формат или `date_from > date_to`), `500`.

#### Analytics / Session Load

**26a. `GET /analytics/session_load/?date_from=YYYY-MM-DD&date_to=YYYY-MM-DD`** 🔒 —
сессионная нагрузка пользователя за период. Пользователь — из токена.
Query-параметры (оба **обязательны**, `string`, формат `date`):
`date_from` — начало периода, `date_to` — конец периода, границы **включительные**
(как у `GET /calendar/` и `/analytics/e1rm/`; подтверждено человеком). Path-параметров нет.
Ответ — `[CalendarSessionLoad]` (п. 4.5): `date` + `session_load`.
**Одна запись на день, `session_load` — сумма за день (AU)** (бэкенд суммирует
`sRPE × (time // 60)` всех тренировок этого дня). **`[]` если тренировок нет (не `404`).**
Отсортировано по `date` ASC (подтверждено человеком) — клиент не сортирует.
Дней без тренировок в ответе нет; клиент не дополняет нулями (`session_load = 0` — это
«тренировался без нагрузки», а не «не тренировался»; график и регрессия — только по
фактическим точкам).
Коды (openapi.json): `200`, `422` (нет параметра / неверный формат даты); плюс общие `401`, `500`.
⚠️ В openapi.json не указано (бэкенд не читаем):
- что при `date_from > date_to` — фронт передаёт только корректный период.
⚠️ `description` ручки в openapi.json устарел и с ошибкой копипасты: упоминает «последние
28 дней» (период теперь задаётся параметрами), поля описаны неверно (`date` —
«идентификатор упражнения», `session_load` — «начало периода»); верны `parameters` и схема
`CalendarSessionLoad`.

---

## 4. DTO

Типы: `int` = JSON integer, `number` = JSON number (Double), `date` = `"YYYY-MM-DD"`,
`date-time` = ISO-8601 без таймзоны (`"2025-01-31T12:34:56.123456"`).
Ограничения: `> x` — exclusive, `≥ x` — inclusive.

### 4.1. Auth / Profile

**`Token`**
| Поле | Тип | Обяз. |
|---|---|---|
| `access_token` | string | да |
| `refresh_token` | string | да |
| `token_type` | string (всегда `"bearer"`) | да |

**`RefreshTokenInSchema`** — `refresh_token: string` (обяз.).

**`UserCredentialsInSchema`**
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `login` | string (email) | да | валидный email; в БД ≤ 50 символов |
| `password` | string | да | ≤ 255 |

**`UserCredentialsOutSchema`**
| Поле | Тип | Обяз. |
|---|---|---|
| `login` | string (email) | да |
| `created_at` | date-time | да |

**`UsersInSchema`** (запрос `POST /signup/profile/` и `PUT /user/`)
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `name` | string | да | ≤ 50 |
| `last_name` | string \| null | нет | ≤ 70, default `null` |
| `weight` | int (кг) | да | `0 < weight < 700` |
| `height` | int (см) | да | `30 < height < 300` |
| `age` | date | да | **дата рождения**, не возраст |
| `gender` | `GenderEnum` | да | |

**`UsersSchema`** (ответ) — `id: int` + все поля `UsersInSchema`; `last_name` обязателен, но nullable.

**`GenderEnum`** (string): `"M"` — мужской, `"F"` — женский. На клиенте — с `unknown(String)`.

Роль пользователя (`admin` / `user`) в API **не отдаётся** ни одной ручкой.

### 4.2. Справочники

**`TypeOfExercisesInSchema`** — `name: string` (обяз., ≤ 50).
**`TypeOfExercisesOutSchema`** — `id: int`, `name: string` (оба обяз.).
**`MuscleGroupInSchema`** — `name: string` (обяз., ≤ 50).
**`MuscleGroupOutSchema`** — `id: int`, `name: string` (оба обяз.).

**`MuscleGroupCoefSchema`** — элемент JSONB `muscle_group_in_exercise`
(доля участия группы в упражнении):
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `id` | int | да | id группы мышц |
| `name` | string | да | ≤ 50 |
| `coefficient` | number | да | `0 < coefficient ≤ 1` (`exclusiveMinimum: 0`, `maximum: 1`) |

⚠️ Не путать со схемой heatmap (`MuscleGroupCoefSchemaForMuscleMap`) — там другая семантика,
ограничение `≤ 1` не применяется.

**`MuscleGroupCoefSchemaForMuscleMap`** — элемент ответа `GET /analytics/musclemap/`:
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `id` | int | да | id группы мышц |
| `name` | string | да | ≤ 50 |
| `coefficient` | number | да | `> 0` (`exclusiveMinimum: 0`), верхней границы нет |

`coefficient` здесь — сумма Σ (доля группы в упражнении × число подходов), обычно больше 1.

### 4.3. Exercises

**`ExercisesInSchema`**
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `name` | string | да | ≤ 70 |
| `type_of_exercise_id` | int | да | должен существовать |
| `muscle_group_in_exercise` | `[MuscleGroupCoefSchema]` | да | все `id` должны существовать |

**`ExercisesSchema`**
| Поле | Тип | Обяз. |
|---|---|---|
| `id` | int | да |
| `name` | string | да |
| `created_by` | int | да |
| `type_of_exercise_id` | int | да |
| `muscle_group_in_exercise` | `[MuscleGroupCoefSchema]` | да |
| `is_global` | bool | да |

**JSONB `muscle_group_in_exercise`** — массив объектов:
```json
[
  { "id": 1, "name": "Грудь",   "coefficient": 1.0 },
  { "id": 5, "name": "Трицепс", "coefficient": 0.5 }
]
```
`coefficient` — доля участия группы в упражнении (вес при расчёте тепловой карты).
Имя хранится денормализованно (как прислал клиент при создании).

### 4.4. Подходы и шаблоны

**`ExerciseDetails`** — один подход (элемент `sets`):
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `approach_number` | int | да | `> 0`, номер подхода (1, 2, …) |
| `weight` | number (кг) | да | `≥ 0`; дробный (`2.5`), `0` — собственный вес |
| `repetitions` | int | да | `> 0` |
| `rest` | int | да | `> 0`, отдых после подхода (единица не задана в коде; принимаем **секунды**) |

⚠️ `rest = 0` не принимается (→ `422`).
На клиенте `weight` — `Double`; JSON может прийти и как `60`, и как `60.0`.

**`ExerciseTemplateSchema`** — упражнение в шаблоне:
| Поле | Тип | Обяз. |
|---|---|---|
| `exercise_id` | int | да |
| `sets` | `[ExerciseDetails]` | да |

**`TrainingTemplateInSchema`**
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `name` | string | да | ≤ 50 |
| `details` | `[ExerciseTemplateSchema]` | да | |

**`TrainingTemplateOutSchema`** — `id: int`, `name: string`, `user_id: int`,
`details: [ExerciseTemplateSchema]` (все обяз.).

**`TrainingTemplateAllNameSchema`** — `id: int`, `name: string` (оба обяз.).

**JSONB `TrainingTemplate.details`**:
```json
[
  {
    "exercise_id": 12,
    "sets": [
      { "approach_number": 1, "weight": 60, "repetitions": 10, "rest": 90 },
      { "approach_number": 2, "weight": 70, "repetitions": 8,  "rest": 120 }
    ]
  }
]
```

### 4.5. Calendar

**`ExerciseTemplateSchemaForCalendar`** — элемент JSONB `training_details`:
| Поле | Тип | Обяз. | Кто заполняет |
|---|---|---|---|
| `exercise_id` | int | да | фронт |
| `sets` | `[ExerciseDetails]` | да | фронт |
| `total_weight_exercise` | number | нет (default 0, `≥ 0`) | **бэкенд** |
| `max_weight_exercise` | number | нет (default 0, `≥ 0`) | **бэкенд** |
| `total_reps_exercise` | int | нет (default 0, `> 0`) | **бэкенд** |
| `sets_count_exercise` | int | нет (default 0, `> 0`) | **бэкенд** |

**JSONB `training_details`** — в запросе POST:
```json
[
  { "exercise_id": 12,
    "sets": [ { "approach_number": 1, "weight": 60, "repetitions": 10, "rest": 90 } ] }
]
```
в ответе:
```json
[
  { "exercise_id": 12,
    "sets": [ { "approach_number": 1, "weight": 60, "repetitions": 10, "rest": 90 } ],
    "total_weight_exercise": 600, "max_weight_exercise": 60,
    "total_reps_exercise": 10, "sets_count_exercise": 1 }
]
```

**`CalendarInSchema`** (тело `POST /calendar/{date}/`)
| Поле | Тип | Обяз. по схеме | Ограничения | Отправляет фронт |
|---|---|---|---|---|
| `sRPE` | int | нет (default 0) | `1…10` | **да** (фактически обязателен) |
| `time` | int (сек) | да | `> 0`; фактически `≥ 60` | да |
| `total_weight` | number | нет (default 0) | `≥ 0` | **нет** (расчётное) |
| `max_weight` | number | нет (default 0) | `≥ 0` | **нет** |
| `total_reps` | int | нет (default 0) | `> 0` | **нет** |
| `sets_count` | int | нет (default 0) | `> 0` | **нет** |
| `training_details` | `[ExerciseTemplateSchemaForCalendar]` | да | ≥ 1 подход фактически | да |
| `comment` | string | да | можно `""` | да |

Пример запроса:
```json
{
  "sRPE": 7,
  "time": 3600,
  "training_details": [
    { "exercise_id": 12,
      "sets": [ { "approach_number": 1, "weight": 60, "repetitions": 10, "rest": 90 } ] }
  ],
  "comment": ""
}
```

**`CalendarOutSchema`** (в OpenAPI два имени: `CalendarOutSchema-Input` — тело PUT,
`CalendarOutSchema-Output` — ответ; структура идентична) = все поля `CalendarInSchema` +
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `id` | int | да | id записи календаря |
| `user_id` | int | да | |
| `date` | date | да | дата тренировки |
| `session_load` | int | да | `> 0`, `= sRPE × (time // 60)` |

**`CalendarOutWithProgressSchema`** = `CalendarOutSchema` +
| Поле | Тип | Обяз. |
|---|---|---|
| `progress` | `[E1RMSchema]` | да (может быть `[]`) |

**`E1RMSchema`**
| Поле | Тип | Обяз. | Примечание |
|---|---|---|---|
| `id` | int | да | id записи e1RM |
| `date` | date | да | |
| `user_id` | int | да | |
| `exercise_id` | int | да | |
| `e1rm_daily` | number | да | `> 0`; в `progress` — **прирост** к прошлому максимуму, в `/analytics/e1rm/` — абсолютное значение, кг |

**`CalendarSessionLoad`** — элемент ответа `GET /analytics/session_load/`:
| Поле | Тип | Обяз. | Примечание |
|---|---|---|---|
| `date` | date | да | дата тренировки |
| `session_load` | int | да | `sRPE × (time // 60)`; ограничений в схеме нет |

### 4.6. Ошибки

**`HTTPValidationError`** — `detail: [ValidationError]`.

**`ValidationError`**
| Поле | Тип | Обяз. |
|---|---|---|
| `loc` | `[string \| int]` | да |
| `msg` | string | да |
| `type` | string | да |
| `input` | any | нет |
| `ctx` | object | нет |

---

## 5. Пагинация, фильтрация, сортировка

- **Пагинации нет.** Все списки отдаются целиком.
- Фильтры: дата в path у `/calendar/{date}/`; период (`date_from`, `date_to`, включительно)
  у `GET /calendar/`, `GET /analytics/e1rm/` (+ `exercise_id`) и `GET /analytics/session_load/`.
- Сортировку гарантируют только `GET /calendar/` (по `date`, `id`) и `GET /analytics/e1rm/`
  (по `date`), `GET /analytics/session_load/` (по `date` ASC). В остальных списках порядок не гарантирован — сортировать на клиенте
  (упражнения — по `name`, тренировки за день — по `id`, подходы — по `approach_number`).
- Пустые списки: большинство list-ручек отдают **`404`** вместо `[]`
  (`/exercise/all/`, `/trainingtemplate/all/`, `/user/trainingtemplates/`,
  `GET /calendar/{date}/`, `/typeofexercise/all/`, `/musclegroup/all/`).
  Фронт для этих ручек маппит `404` → `ViewState.empty`.
  `/analytics/musclemap/`, `GET /calendar/` (период), `/analytics/e1rm/` и
  `/analytics/session_load/` отдают `[]` с `200`.

---

## 6. Формат ошибок

Envelope стандартный FastAPI, без кастомных обработчиков:

1. **Бизнес-ошибки и авторизация** (`400`, `401`, `403`, `404`, `422` из crud, `500` из crud):
   ```json
   { "detail": "Человекочитаемое сообщение (обычно на русском)" }
   ```
2. **Ошибки валидации запроса** (`422`):
   ```json
   { "detail": [ { "loc": ["body", "time"], "msg": "Input should be greater than 0",
                   "type": "greater_than", "input": 0, "ctx": { "gt": 0 } } ] }
   ```
   ⚠️ `detail` бывает и строкой (бизнес-`422` в `/exercise/add/`, `/trainingtemplate/add/`),
   и массивом — декодер должен поддерживать оба варианта.
3. **Необработанные исключения** (`500`): тело — **plain text** `Internal Server Error`,
   не JSON.

| Код | Когда | Маппинг на `AppError` (ориентир) |
|---|---|---|
| 400 | дубликат (email, имя справочника) | `.conflict(message)` / `.server(message)` |
| 401 | нет/истёк/битый токен; неверный логин/пароль на `/signin/` | `.unauthorized` (на `/signin/` — `.invalidCredentials`) |
| 403 | не admin | `.forbidden` |
| 404 | нет записи / пустой список | `.notFound` или empty state (см. п. 5) |
| 307 | путь без завершающего `/` | не должно случаться — ошибка клиента |
| 422 | валидация / несуществующая связанная сущность | `.validation(message)` |
| 500 | ошибка БД / баг сервера | `.server` |

Сообщения в `detail` нестабильны (часть — с опечатками/неверным текстом), **не парсить
их для логики**; можно показывать пользователю как текст ошибки.

---

## 7. Загрузка файлов

Не поддерживается. Ни одной ручки с `multipart/form-data` нет; аватаров/медиа в API нет.

---

## 8. Группировка фич для iOS

| Фича (`Features/…`) | Ручки | Примечания |
|---|---|---|
| **Auth** | `POST /signup/user_credentials/`, `POST /signin/`, `POST /refresh/` | Регистрация → автоматический вход. Single-flight refresh на `401`. Logout — локально. |
| **Profile** | `POST /signup/profile/`, `GET /user/`, `PUT /user/` | Онбординг-профиль после регистрации (`GET /user/` → `404` ⇒ показать форму), редактирование. |
| **Exercises** | `GET /exercise/all/`, `GET /exercise/{id}/`, `POST /exercise/add/`, `PUT /exercise/{id}/`, `DELETE /exercise/{id}/`, `GET /typeofexercise/all/`, `GET /musclegroup/all/` | Каталог (свои + глобальные), кэшировать для имён в календаре/прогрессе. Редактировать/удалять — только свои (`is_global = false`). |
| **Calendar** | `GET /calendar/?date_from=&date_to=`, `GET /calendar/{date}/`, `DELETE /calendar/{date}/{id}` | Месячная сетка — одним запросом за месяц; день — по дате. |
| **Training Session** | `POST /calendar/{date}/`, `PUT /calendar/{date}/{id}`, `GET /exercise/all/` | Свободная тренировка или по шаблону (подставить `details` шаблона в `training_details`). `time` = секунды между «Начать» и «Сохранить». Показывать `progress` (рекорды e1RM) после сохранения. |
| **Templates** | `GET /user/trainingtemplates/`, `GET /trainingtemplate/all/`, `POST /trainingtemplate/add/`, `PUT /trainingtemplate/{id}/`, `DELETE /trainingtemplate/{id}/` | Нет `GET /trainingtemplate/{id}/` — детали брать из `/trainingtemplate/all/`. |
| **Analytics** | `GET /analytics/e1rm/`, `GET /analytics/session_load/`, `progress` из ответов Training Session | График e1RM по упражнению за период; график session_load — за период `date_from`/`date_to` (по пользователю, не по упражнению; одна точка на день, сумма за день). Признака плато бэкенд не отдаёт. |
| **Heatmap** | `GET /analytics/musclemap/` | Последние 8 дней, пороги цвета 5/10/20. |
| **Traffic Light** | `GET /analytics/acwr/` | Одно число; пороги светофора не определены бэкендом. |
| *(Admin, вне MVP)* | `POST/DELETE /typeofexercise/*`, `POST/DELETE /musclegroup/*` | Только для роли `admin`. |

---

## 9. Открытые вопросы / известные ограничения

Устранено на бэкенде (ветка `feature/ios-mvp`): refresh-токен, ручка периода календаря,
чтение справочников обычным пользователем, `500` при первом e1RM, ACWR, дробный/нулевой вес,
`date` в ответах календаря, глобальные упражнения по id, история e1RM, редактирование профиля.
Для уже развёрнутой БД применить вручную `backend/migrations/*.sql` (по порядку номеров).

Остаётся (на фронт сейчас не влияет, решение — за человеком):
1. ~~**Пороги светофора ACWR** бэкенд не отдаёт~~ — решено (Task 14): пороги на клиенте,
   стандартные ACWR (0.8 / 1.3 / 1.5), `AppConfig // MARK: - TrafficLight`.
2. **Признака плато** нет — уточнить к Task 10 (правило 5.7).
3. Нет `GET /trainingtemplate/{id}/` — детали берутся из `/trainingtemplate/all/`.
4. ~~Нет редактирования/удаления пользовательских упражнений~~ — добавлены `PUT/DELETE /exercise/{id}/` (16a, 16b).
5. Пустые списки в старых ручках отдают `404` вместо `[]` (обрабатывается как empty state).
6. Ограничения `POST/PUT /calendar` (`sRPE` 1…10, `time ≥ 60`, ≥ 1 подход) нарушаются → `500`,
   а не `422`; фронт валидирует сам.
7. `PUT /trainingtemplate/{id}/` не проверяет владельца шаблона.
8. `GET /analytics/session_load/`: отсортировано по `date` ASC (подтверждено человеком), дней
   без тренировок в ответе нет; клиент не дополняет нулями (см. 26a). Период (границы
   включительные), суммирование по дню и `[]` на пустой период — подтверждены (2026-12-13).

---

## 10. Changelog контракта

- 2026-12-09 (Task 8): добавлены `PUT /exercise/{id}/` (тело и ответ `ExercisesSchema`) и `DELETE /exercise/{id}/` (ответ `ExercisesSchema`) из `openapi.json`.
- 2026-12-09: `coefficient`: добавлено ограничение сверху `≤ 1` (из `openapi.json`); нижняя граница по-прежнему строгая `> 0`.
- 2026-12-09: heatmap получил отдельную схему `MuscleGroupCoefSchemaForMuscleMap`, `coefficient` без верхней границы (из `openapi.json`).
- 2026-12-13: обновлён из openapi.json: добавлены `GET /analytics/session_load/` (26a, без параметров, последние 28 дней) и схема `CalendarSessionLoad` (`date`, `session_load`); `/analytics/e1rm/` и остальные ручки/DTO не изменились.
- 2026-12-13 — session_load: добавлены date_from/date_to, бэкенд суммирует session_load по дню. `GET /analytics/session_load/` принимает обязательные query `date_from`, `date_to` (`date`), появился код `422`; ответ `[CalendarSessionLoad]` — одна запись на день, `[]` если тренировок нет. Схема `CalendarSessionLoad` не изменилась. Обновлены §3.1, §3.2 (26a), §5, §8, §9.
- 2026-12-13 — session_load: границы `date_from`/`date_to` включительные (подтверждено человеком), пометка ⚠️ в 26a и §9 п. 8 снята.
- 2026-12-14 (Task 14): §9 п. 1 закрыт — пороги ACWR заданы на клиенте (стандартные 0.8 / 1.3 / 1.5, подтверждены человеком). Ручка 26 не менялась.
- 2026-12-13 — session_load: ответ отсортирован по `date` ASC (подтверждено человеком, клиент не сортирует); дней без тренировок в ответе нет, клиент не дополняет нулями. Пометки ⚠️ по сортировке и пропускам в 26a сняты; обновлены §3.2, §5, §9 п. 8.
