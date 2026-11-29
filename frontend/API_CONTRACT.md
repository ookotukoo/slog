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
- Payload токена: `{"sub": "<email>", "exp": <unix-time>}`. Алгоритм и секрет — из `.env`
  бэкенда (`ALGORITHM`, `SECRET_KEY`).
- **Время жизни access-токена**: `ACCESS_TOKEN_EXPIRE_MINUTES` из `.env` бэкенда
  (значение на клиенте неизвестно; `expires_in` в ответе **не возвращается**).
- **Refresh-токена нет. Ручки refresh нет. Ручки logout нет.**

### 2.2. Регистрация — 2 шага

1. `POST /signup/user_credentials/` — создать учётку (без авторизации).
2. `POST /signin/` — получить токен.
3. `POST /signup/profile/` (с токеном) — создать профиль (имя, вес, рост, дата рождения, пол).

Без шага 3 большинство функций недоступны: `GET /user/` вернёт `404`, а создание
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
{ "access_token": "<jwt>", "token_type": "bearer" }
```
Ошибки: `401` `{"detail":"Incorrect username or password"}` + заголовок `WWW-Authenticate: Bearer`; `422` — не переданы поля.

### 2.4. Истечение / невалидность токена

Любая защищённая ручка при отсутствии, истечении или невалидности токена, а также если
пользователь удалён, отвечает:
```
401 Unauthorized
WWW-Authenticate: Bearer
{"detail": "Not authenticated"}                 // нет заголовка Authorization
{"detail": "Could not validate credentials"}    // истёк / битый токен
```

**Что делать фронту:** refresh невозможен → на любой `401` от защищённой ручки
удалить токен из Keychain и перевести `AuthSession` в `.unauthenticated` (экран логина).
`AuthRefresher` из AGENTS.md в текущем API реализовать нечем (см. «Открытые вопросы»).
Logout — чисто клиентский: удалить токен из Keychain.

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
| 4 | GET | `/user/` | 🔒 | — | `UsersSchema` |
| 5 | GET | `/user/trainingtemplates/` | 🔒 | — | `[TrainingTemplateAllNameSchema]` |
| 6 | POST | `/typeofexercise/add/` | 🔒👑 | `TypeOfExercisesInSchema` | `TypeOfExercisesOutSchema` |
| 7 | GET | `/typeofexercise/all/` | 🔒👑 | — | `[TypeOfExercisesOutSchema]` |
| 8 | GET | `/typeofexercise/{id}/` | 🔒👑 | — | `TypeOfExercisesOutSchema` |
| 9 | DELETE | `/typeofexercise/{id}/` | 🔒👑 | — | `TypeOfExercisesOutSchema` |
| 10 | POST | `/musclegroup/add/` | 🔒👑 | `MuscleGroupInSchema` | `MuscleGroupOutSchema` |
| 11 | GET | `/musclegroup/all/` | 🔒👑 | — | `[MuscleGroupOutSchema]` |
| 12 | GET | `/musclegroup/{id}/` | 🔒👑 | — | `MuscleGroupOutSchema` |
| 13 | DELETE | `/musclegroup/{id}/` | 🔒👑 | — | `MuscleGroupOutSchema` |
| 14 | POST | `/exercise/add/` | 🔒 | `ExercisesInSchema` | `ExercisesSchema` |
| 15 | GET | `/exercise/all/` | 🔒 | — | `[ExercisesSchema]` |
| 16 | GET | `/exercise/{id}/` | 🔒 | — | `ExercisesSchema` |
| 17 | POST | `/trainingtemplate/add/` | 🔒 | `TrainingTemplateInSchema` | `TrainingTemplateOutSchema` |
| 18 | GET | `/trainingtemplate/all/` | 🔒 | — | `[TrainingTemplateOutSchema]` |
| 19 | PUT | `/trainingtemplate/{id}/` | 🔒 | `TrainingTemplateInSchema` | `TrainingTemplateOutSchema` |
| 20 | DELETE | `/trainingtemplate/{id}/` | 🔒 | — | `TrainingTemplateOutSchema` |
| 21 | POST | `/calendar/{date}/` | 🔒 | `CalendarInSchema` | `CalendarOutWithProgressSchema` |
| 22 | GET | `/calendar/{date}/` | 🔒 | — | `[CalendarOutSchema]` |
| 23 | PUT | `/calendar/{date}/{id}` | 🔒 | `CalendarOutSchema` | `CalendarOutWithProgressSchema` |
| 24 | DELETE | `/calendar/{date}/{id}` | 🔒 | — | `CalendarOutSchema` |
| 25 | GET | `/analytics/musclemap/` | 🔒 | — | `[MuscleGroupCoefSchema]` |
| 26 | GET | `/analytics/acwr/` | 🔒 | — | `integer` (фактически число, см. ⚠️) |

Path-параметры: `id` — `integer`; `date` — `string`, формат `date` (`YYYY-MM-DD`, например `2025-01-31`).
Query-параметров нет ни у одной ручки.

### 3.2. Детали по ручкам

#### Auth / Profile

**1. `POST /signup/user_credentials/`** — см. п. 2.2.

**2. `POST /signup/profile/`** 🔒 — создание профиля текущего пользователя.
`id` профиля = `id` учётки из токена.
Тело `UsersInSchema`, ответ `UsersSchema`.
Коды: `200`, `401`, `422`, `500` (в т.ч. при повторном создании профиля — ⚠️ не `409`/`400`).

**3. `POST /signin/`** — см. п. 2.3.

**4. `GET /user/`** 🔒 — профиль текущего пользователя (`UsersSchema`).
Коды: `200`, `401`, `404` `"Пользователя с ID N не существует."` (профиль не создан), `500`.
⚠️ Ручки изменения профиля нет.

**5. `GET /user/trainingtemplates/`** 🔒 — краткий список шаблонов пользователя
(`[{id, name}]`) для пикера.
Коды: `200`, `401`, `404` (у пользователя нет шаблонов → трактовать как **empty state**), `500`.

#### Справочники (admin)

**6–9. `/typeofexercise/...`** — тип упражнения (`{id, name}`).
**10–13. `/musclegroup/...`** — группа мышц (`{id, name}`).
Все 👑 admin-only. Коды: `200`, `400` (дубликат имени при создании), `401`, `403`,
`404` (нет записи по `id`; для `/all/` — список пуст), `422`, `500`.
⚠️ Обычный пользователь **не может** получить список групп мышц и типов упражнений.
Для отображения названий групп мышц используйте `muscle_group_in_exercise[].name`
из `ExercisesSchema`.

#### Exercises

**14. `POST /exercise/add/`** 🔒 — создать пользовательское упражнение (`is_global = false`,
`created_by = id пользователя`).
Тело `ExercisesInSchema`. Коды: `200`, `401`,
`422` — валидация или `{"detail":"Указанного типа упражнения нет."}` /
`{"detail":"Указанной группы мышц не существует."}`, `500`.
⚠️ Требует знать `type_of_exercise_id` и `id` групп мышц, а получить их список может только admin.

**15. `GET /exercise/all/`** 🔒 — все упражнения пользователя **и** глобальные (`is_global = true`).
Коды: `200`, `401`, `404` `"Отсутствует список упражнений"` (→ empty state), `500`.

**16. `GET /exercise/{id}/`** 🔒 — упражнение по `id`.
Коды: `200`, `401`, `404` `"У вас нет такого упражнения"`, `422`, `500`.
⚠️ Ищет только среди `created_by == текущий пользователь`; **глобальные упражнения по id
не отдаёт (404)**. Для названий использовать кэш из `/exercise/all/`.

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
- нужен хотя бы один подход (иначе итоговые суммы `0` → `500`);
- ⚠️ при **первом в истории** использовании упражнения (нет e1RM за другие даты) сервер
  падает с `500` (`KeyError` в расчёте `progress`). См. «Открытые вопросы».
- профиль (`/signup/profile/`) должен быть создан, иначе `500`.

**22. `GET /calendar/{date}/`** 🔒 — все тренировки за дату.
Коды: `200`, `401`, `404` `"Тренировки отсутствуют в данный день."` (→ empty state), `422`, `500`.

**23. `PUT /calendar/{date}/{id}`** 🔒 — обновить тренировку.
Тело — `CalendarOutSchema` (в OpenAPI — `CalendarOutSchema-Input`): **обязательны**
`id`, `user_id`, `session_load` (> 0), `time`, `training_details`, `comment`.
Сервер игнорирует присланные `id`/`user_id`/`session_load` и расчётные поля и
пересчитывает их (обновляются `sRPE`, `time`, `training_details`, `comment`).
Удобно отправлять объект, полученный из GET, с изменёнными полями.
Ответ `CalendarOutWithProgressSchema`.
Коды: `200`, `401`, `422`, `500`. ⚠️ Несуществующий `id`/дата → `500` (а не `404`).
Те же ⚠️-ограничения, что у POST.

**24. `DELETE /calendar/{date}/{id}`** 🔒 — удалить тренировку, возвращает удалённую.
Коды: `200`, `401`, `404`, `422`, `500`.
⚠️ e1RM-записи за эту дату не удаляются.

⚠️ **Ни одна calendar-ручка не возвращает поле `date`** (схема его не содержит) —
дату фронт берёт из path-параметра запроса.
⚠️ **Ручки «тренировки за период / список дат с тренировками» нет** — для месячного
календаря придётся делать запрос на каждый день (см. «Открытые вопросы»).

#### Analytics / Heatmap

**25. `GET /analytics/musclemap/`** 🔒 — тепловая карта мышц за последние 8 дней
(от `сегодня − 7` до `сегодня` включительно, по дате сервера).
Ответ — `[MuscleGroupCoefSchema]`, где `coefficient` = Σ (коэффициент группы в упражнении × число подходов).
Цвета на группу мышц (из документации бэкенда): `0–5` — серый, `5–10` — синий,
`10–20` — зелёный, `> 20` — красный. Группы без нагрузки в ответе отсутствуют.
Коды: `200` (может быть `[]` → empty state), `401`, `500`.
⚠️ Если в тренировке есть упражнение, удалённое из БД, — `500`.

#### Analytics / Traffic Light (ACWR)

**26. `GET /analytics/acwr/`** 🔒 — Acute:Chronic Workload Ratio.
Считается как `Σ session_load за 7 дней / Σ session_load за 28 дней` (окна заканчиваются
вчера, сегодняшний день не учитывается), округление до 0.1.
Ответ — голое число JSON (не объект), в OpenAPI заявлен `integer`.
Коды: `200`, `401`, `404` `"У вас не было тренировок за последний месяц."`, `500`.
⚠️ Расчёт даёт дробное число, а схема ответа — `int`: для не целого значения
FastAPI вернёт `500`. Если тренировок за 28 дней нет совсем — тоже `500` (сумма `null`),
а не `404`. Фронт должен декодировать ответ как `Double` (терпимо к `1` и `0.8`).
⚠️ Знаменатель — сумма за 28 дней, а не среднее за неделю, поэтому типичное
значение ≈ 0.25, а не ≈ 1.0. Пороги «светофора» бэкенд не отдаёт.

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
| `token_type` | string (всегда `"bearer"`) | да |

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

**`UsersInSchema`** (запрос `POST /signup/profile/`)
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
и элемент ответа тепловой карты:
| Поле | Тип | Обяз. | Ограничения |
|---|---|---|---|
| `id` | int | да | id группы мышц |
| `name` | string | да | ≤ 50 |
| `coefficient` | number | да | `> 0` |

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
| `weight` | int (кг) | да | `> 0` |
| `repetitions` | int | да | `> 0` |
| `rest` | int | да | `> 0`, отдых после подхода (единица не задана в коде; принимаем **секунды**) |

⚠️ `weight` — **целое и строго > 0**: дробные веса (2.5 кг) и упражнения с собственным
весом (`0`) API не принимает. `rest = 0` тоже не принимается (→ `422`).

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
| `total_weight_exercise` | int | нет (default 0, ограничение `> 0`) | **бэкенд** |
| `max_weight_exercise` | int | нет (default 0, `> 0`) | **бэкенд** |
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
| `total_weight` | int | нет (default 0) | `> 0` | **нет** (расчётное) |
| `max_weight` | int | нет (default 0) | `> 0` | **нет** |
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
| `e1rm_daily` | number | да | `> 0`; в `progress` — **прирост** к прошлому максимуму, кг |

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
- **Фильтрации и сортировки через query нет.** Единственный «фильтр» — дата в path
  у `/calendar/{date}/`.
- Порядок элементов в списках не гарантирован (нет `ORDER BY`) — сортировать на клиенте
  (упражнения — по `name`, тренировки за день — по `id`, подходы — по `approach_number`).
- Пустые списки: большинство list-ручек отдают **`404`** вместо `[]`
  (`/exercise/all/`, `/trainingtemplate/all/`, `/user/trainingtemplates/`,
  `GET /calendar/{date}/`, `/typeofexercise/all/`, `/musclegroup/all/`).
  Фронт для этих ручек маппит `404` → `ViewState.empty`.
  `/analytics/musclemap/` отдаёт `[]` с `200`.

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
| **Auth** | `POST /signup/user_credentials/`, `POST /signin/` | Регистрация → автоматический вход. Logout — локально. Refresh нет. |
| **Profile** | `POST /signup/profile/`, `GET /user/` | Онбординг-профиль после регистрации (`GET /user/` → `404` ⇒ показать форму). Редактирования нет. |
| **Exercises** | `GET /exercise/all/`, `GET /exercise/{id}/`, `POST /exercise/add/` | Каталог (свои + глобальные), кэшировать для имён в календаре/прогрессе. Справочники `typeofexercise`/`musclegroup` — admin-only. |
| **Calendar** | `GET /calendar/{date}/`, `DELETE /calendar/{date}/{id}` | Просмотр истории по дню. Нет ручки «дни с тренировками за месяц». |
| **Training Session** | `POST /calendar/{date}/`, `PUT /calendar/{date}/{id}`, `GET /exercise/all/` | Свободная тренировка или по шаблону (подставить `details` шаблона в `training_details`). `time` = секунды между «Начать» и «Сохранить». Показывать `progress` (рекорды e1RM) после сохранения. |
| **Templates** | `GET /user/trainingtemplates/`, `GET /trainingtemplate/all/`, `POST /trainingtemplate/add/`, `PUT /trainingtemplate/{id}/`, `DELETE /trainingtemplate/{id}/` | Нет `GET /trainingtemplate/{id}/` — детали брать из `/trainingtemplate/all/`. |
| **Analytics** | (`progress` из ответов Training Session) | Отдельных ручек истории e1RM / тоннажа за период нет. |
| **Heatmap** | `GET /analytics/musclemap/` | Последние 8 дней, пороги цвета 5/10/20. |
| **Traffic Light** | `GET /analytics/acwr/` | Одно число; пороги светофора не определены бэкендом. |
| *(Admin, вне MVP)* | `/typeofexercise/*`, `/musclegroup/*` | Только для роли `admin`. |

---

## 9. Открытые вопросы / пробелы контракта (решение — за человеком)

1. **Refresh/logout отсутствуют.** Схема из AGENTS.md (`AuthRefresher`, single-flight refresh)
   неприменима: на `401` — сразу signOut. TTL access-токена клиенту неизвестен.
2. **Месячный календарь**: нужна ручка вида `GET /calendar/?from=YYYY-MM-DD&to=YYYY-MM-DD`
   (список дат/тренировок за период). Сейчас — только по одному дню.
3. **Справочники для пользователя**: `GET /musclegroup/all/` и `GET /typeofexercise/all/`
   admin-only, поэтому обычный пользователь не может собрать `ExercisesInSchema`.
4. **Первый e1RM по упражнению** ломает `POST/PUT /calendar` (`500`, `KeyError` в `progress`).
5. **ACWR**: тип ответа `int` vs дробный результат (`500`); `500` при отсутствии тренировок;
   знаменатель — сумма за 28 дней, а не недельное среднее; нет порогов светофора.
6. **Вес только целый и > 0** — нет дробных блинов и упражнений с собственным весом.
7. **Нет поля `date`** в ответах calendar-ручек.
8. **`GET /exercise/{id}/`** не отдаёт глобальные упражнения.
9. **Аналитика прогресса** (история e1RM, тоннаж по неделям) — ручек нет.
10. Нет `GET /trainingtemplate/{id}/` и ручки редактирования профиля.
