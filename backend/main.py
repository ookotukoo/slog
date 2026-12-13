from contextlib import asynccontextmanager
from typing import List
import jwt
import fastapi
from fastapi import FastAPI
from fastapi.params import Depends
from sqlalchemy.ext.asyncio import AsyncSession
from datetime import datetime, timedelta, date
from jwt.exceptions import InvalidTokenError

from fastapi import HTTPException, status
from pydantic import BaseModel
from fastapi.security import OAuth2PasswordBearer, OAuth2PasswordRequestForm

from .database import get_db, async_engine, Base
from . import schemas, models, crud
from .config import settings
from .log_config import logging

from . import secure


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Код ПРИ СТАРТЕ приложения
    print("🚀 Запуск приложения...")

    # Создаем таблицы асинхронно
    async with async_engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    print("✅ Таблицы созданы/проверены")

    yield

    # Код ПРИ ОСТАНОВКЕ приложения
    print("🛑 Остановка приложения...")
    await async_engine.dispose()
    print("👋 Ресурсы освобождены")

oauth2_scheme = OAuth2PasswordBearer(tokenUrl="signin")

app = fastapi.FastAPI(
    title="SLog API",
    version="1.0.0",
    lifespan=lifespan
)


#=======================================================================================================================
#                                                  Аутентификация
#=======================================================================================================================

async def get_current_user(
        token: str = Depends(oauth2_scheme),
        db: AsyncSession = Depends(get_db)
) -> schemas.UserCredentialsSchema | Exception:
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        login = payload.get("sub")
        # Refresh-токен живёт дольше — нельзя давать им ходить в защищённые ручки
        if login is None or payload.get("type") == "refresh":
            raise credentials_exception
        token_data = schemas.TokenData(login=login)

    except InvalidTokenError:
        raise credentials_exception

    user = await crud.get_user(db, login=token_data.login)
    if user is None:
        raise credentials_exception
    return user


@app.post("/signup/user_credentials/", tags=["Sign Up"], summary="Регистрация пользователя")
async def app_sign_up(
        user_credentials: schemas.UserCredentialsInSchema,
        db: AsyncSession = Depends(get_db)
) -> schemas.UserCredentialsOutSchema:
    """
    Регистрация пользователя

    Тело запроса:
    - **login**: электронная почта;
    - **password**: пароль.

    Возвращает:
    - **login**: электронная почта;
    - **created_at**: дата и время создания юзера.
    """
    # Добавление данных в БД
    logging.debug(f"{user_credentials.login}")
    result = await crud.sign_up(user_credentials=user_credentials, db=db)
    logging.debug(result)
    return schemas.UserCredentialsOutSchema.model_validate(result.to_dict())


@app.post("/signup/profile/", tags=["Sign Up"], summary="Создание пользователя")
async def app_create_user(
        user: schemas.UsersInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.UsersSchema:
    """
    Добавление пользователя

    Тело запроса:
    - **name**: имя пользователя;
    - **last_name**: фамилия пользователя;
    - **weight**: вес;
    - **height**: рост;
    - **age**: дата рождения;
    - **gender**: пол;

    Возвращает:
    - **id**: уникальный идентификатор пользователя из базы данных;
    - **name**: имя пользователя;
    - **last_name**: фамилия пользователя;
    - **weight**: вес;
    - **height**: рост;
    - **age**: дата рождения;
    - **gender**: пол;
    """
    logging.debug(f"{user=}\n{current_credentials_user.login}")
    # Формирование объекта с данными пользователя для регистрации
    user_data = schemas.UsersSchema(id=current_credentials_user.id, **user.model_dump())

    result = await crud.add_user(user=user_data, db=db)
    logging.debug(result)
    return schemas.UsersSchema.model_validate(result.to_dict())


@app.post("/signin/", tags=["Sign In"], summary="Авторизация пользователя")
async def login(
        form_data: OAuth2PasswordRequestForm = Depends(),
        db: AsyncSession = Depends(get_db)
) -> schemas.Token:
    """
    Авторизация пользователя

    Тело запроса:
    - **username**: эл. почта.
    - **password**: пароль пользователя.

    Возвращает:
    - **access_token**: электронная почта.
    - **token_type**: тип токена.
    """
    user = await crud.authenticate_user(db, form_data.username, form_data.password)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Incorrect username or password",
            headers={"WWW-Authenticate": "Bearer"},
        )

    return create_token_pair(user.login)


def create_token_pair(login: str) -> schemas.Token:
    access_token = secure.create_access_token(
        data={"sub": login}, expires_delta=timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    )
    refresh_token = secure.create_access_token(
        data={"sub": login, "type": "refresh"}, expires_delta=timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    )
    return schemas.Token(access_token=access_token, refresh_token=refresh_token, token_type="bearer")


@app.post("/refresh/", tags=["Sign In"], summary="Обновление токенов")
async def refresh(
        body: schemas.RefreshTokenInSchema,
        db: AsyncSession = Depends(get_db)
) -> schemas.Token:
    """
    Обмен refresh-токена на новую пару токенов.

    Тело запроса:
    - **refresh_token**: refresh-токен, полученный при авторизации или предыдущем обновлении.

    Возвращает новые **access_token**, **refresh_token** и **token_type**.
    При невалидном или истёкшем refresh-токене — 401.
    """
    invalid_refresh = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid refresh token",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(body.refresh_token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except InvalidTokenError:
        raise invalid_refresh

    login = payload.get("sub")
    if payload.get("type") != "refresh" or login is None or await crud.get_user(db, login=login) is None:
        raise invalid_refresh

    return create_token_pair(login)


#=======================================================================================================================
#                                Ручки для добавления и удаления типа упражнения
#=======================================================================================================================

@app.post("/typeofexercise/add/", tags=["Type of exercise"], summary="Создание нового типа упражнений")
async def app_post_type_of_exercise(
        typeofexercise: schemas.TypeOfExercisesInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.TypeOfExercisesOutSchema:
    """
    Метод для создания нового типа упражнений.
    Только для пользователей с ролью "admin".

    Тело запроса:
    - **name**: наименование типа упражнения.

    Возвращает:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование типа упражнения, которое было передано во входном параметре.
    """
    logging.debug(f"{typeofexercise=}\n{current_credentials_user.login}")
    result = await crud.create_type_of_exercise(current_user=current_credentials_user, typeofexercise=typeofexercise, db=db)
    logging.debug(f"{result=}")
    return schemas.TypeOfExercisesOutSchema.model_validate(result.to_dict())


@app.get("/typeofexercise/all/", tags=["Type of exercise"], summary="Получение всех типов упражнений")
async def app_get_all_type_of_exercises(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> List[schemas.TypeOfExercisesOutSchema]:
    """
    Метод для получения всех типов упражнений.
    Доступен всем авторизованным пользователям.

    Возвращает список из:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование типа упражнения.
    """
    logging.debug(f"{current_credentials_user.login}")
    result = await crud.get_all_type_of_exercises(current_user=current_credentials_user, db=db)
    logging.debug(f"{result=}")
    return [schemas.TypeOfExercisesOutSchema.model_validate(i.to_dict()) for i in result]


@app.get("/typeofexercise/{id}/", tags=["Type of exercise"], summary="Получение типа упражнений по ID")
async def app_get_type_of_exercise(
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.TypeOfExercisesOutSchema:
    """
    Метод для получения типа упражнений по id.
    Доступен всем авторизованным пользователям.

    Path параметры:
    - **id**: уникальный идентификатор типа упражнений.

    Возвращает:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование типа упражнения, которое было передано в path параметре.
    """
    logging.debug(f"{id=}\n{current_credentials_user.login}")
    result = await crud.get_type_of_exercise(current_user=current_credentials_user, typeofexercise_id=id, db=db)
    logging.debug(f"{result=}")
    return schemas.TypeOfExercisesOutSchema.model_validate(result.to_dict())


@app.delete("/typeofexercise/{id}/", tags=["Type of exercise"], summary="Удаление типа упражнений по ID")
async def app_delete_type_of_exercise(
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.TypeOfExercisesOutSchema:
    """
    Метод для удаления типа упражнений по id.
    Только для пользователей с ролью "admin".

    Path параметры:
    - **id**: уникальный идентификатор типа упражнений.

    Возвращает:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование типа упражнения, которое было передано в path параметре.
    """
    logging.debug(f"{id=}\n{current_credentials_user.login}")
    result = await crud.delete_type_of_exercise(current_user=current_credentials_user, typeofexercise_id=id, db=db)
    logging.debug(f"{result=}")
    return schemas.TypeOfExercisesOutSchema.model_validate(result.to_dict())

#=======================================================================================================================
#                                Ручки для добавления и удаления группы мышц
#=======================================================================================================================

@app.post("/musclegroup/add/", tags=["Muscle group"], summary="Создание новой группы мышц")
async def app_post_muscle_group(
        muscle_group: schemas.MuscleGroupInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.MuscleGroupOutSchema:
    """
    Метод для создания новой группы мышц.
    Только для пользователей с ролью "admin".

    Тело запроса:
    - **name**: наименование группы мышц.

    Возвращает:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование группы мышц, которое было передано во входном параметре.
    """
    logging.debug(f"{muscle_group=}\n{current_credentials_user.login}")
    result = await crud.create_muscle_group(current_user=current_credentials_user, muscle_group=muscle_group, db=db)
    logging.debug(f"{result=}")
    return schemas.MuscleGroupOutSchema.model_validate(result.to_dict())


@app.get("/musclegroup/all/", tags=["Muscle group"], summary="Получение всех мышечных групп")
async def app_get_all_muscle_group(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> List[schemas.MuscleGroupOutSchema]:
    """
    Метод для получения всех мышечных групп.
    Доступен всем авторизованным пользователям.

    Возвращает список из:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование группы мышц.
    """
    logging.debug(f"{current_credentials_user.login}")
    result = await crud.get_all_muscle_group(current_user=current_credentials_user, db=db)
    logging.debug(f"{result=}")
    return [schemas.MuscleGroupOutSchema.model_validate(i.to_dict()) for i in result]


@app.get("/musclegroup/{id}/", tags=["Muscle group"], summary="Получение группы мышц по ID")
async def app_get_muscle_group(
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.MuscleGroupOutSchema:
    """
    Метод для получения группы мышц по id.
    Доступен всем авторизованным пользователям.

    Path параметры:
    - **id**: уникальный идентификатор группы мышц.

    Возвращает:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование группы мышц, которое было передано в path параметре.
    """
    logging.debug(f"{id=}\n{current_credentials_user.login}")
    result = await crud.get_muscle_group(current_user=current_credentials_user, muscle_group_id=id, db=db)
    logging.debug(f"{result=}")
    return schemas.MuscleGroupOutSchema.model_validate(result.to_dict())


@app.delete("/musclegroup/{id}/", tags=["Muscle group"], summary="Удаление группы мышц по ID")
async def app_delete_muscle_group(
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.MuscleGroupOutSchema:
    """
    Метод для удаления группы мышц по id.
    Только для пользователей с ролью "admin".

    Path параметры:
    - **id**: уникальный идентификатор группы мышц.

    Возвращает:
    - **id**: уникальный идентификатор из базы данных;
    - **name**: наименование группы мышц, которое было передано в path параметре.
    """
    logging.debug(f"{id=}\n{current_credentials_user.login}")
    result = await crud.delete_muscle_group(current_user=current_credentials_user, muscle_group_id=id, db=db)
    logging.debug(f"{result=}")
    return schemas.MuscleGroupOutSchema.model_validate(result.to_dict())

#=======================================================================================================================
#                                             Ручки пользователя
#=======================================================================================================================

@app.get("/user/", tags=["User"], summary="Получение данных пользователя")
async def app_get_user_data(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.UsersSchema:
    """
    Метод для получения данных пользователя.

    Возвращает:
    - **id**: уникальный идентификатор пользователя из базы данных;
    - **name**: имя пользователя;
    - **last_name**: фамилия пользователя;
    - **weight**: вес;
    - **height**: рост;
    - **age**: дата рождения;
    - **gender**: пол;
    """
    logging.debug(f"{current_credentials_user.login}")
    result = await crud.get_user_data(user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return schemas.UsersSchema.model_validate(result.to_dict())


@app.put("/user/", tags=["User"], summary="Изменение данных пользователя")
async def app_put_user_data(
        user: schemas.UsersInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.UsersSchema:
    """
    Метод для изменения данных пользователя (полная замена профиля).

    Тело запроса и ответ — как у POST /signup/profile/. Если профиль ещё не создан — 404.
    """
    logging.debug(f"{user=}\n{current_credentials_user.login}")
    result = await crud.put_user_data(db=db, user_id=current_credentials_user.id, user=user)
    logging.debug(f"{result=}")
    return schemas.UsersSchema.model_validate(result.to_dict())


@app.get("/user/trainingtemplates/", tags=["User"], summary="Получение всех шаблонов тренировок у пользователя")
async def app_get_all_user_training_template(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> list[schemas.TrainingTemplateAllNameSchema]:
    """
    Метод для получения всех шаблонов тренировки по уникальному идентификатору пользователя.

    Возвращает список из:
    - **id**: уникальный идентификатор шаблона;
    - **name**: наименование шаблона.
    """
    logging.debug(f"{current_credentials_user.login}")
    result = await crud.get_all_user_training_templates(user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return [schemas.TrainingTemplateAllNameSchema.model_validate(i.to_dict()) for i in result]

#=======================================================================================================================
#                                       Ручки для создания упражнений
#=======================================================================================================================

@app.post("/exercise/add/", tags=["Exercise"], summary="Добавление упражнения")
async def app_post_exercise(
        exercise: schemas.ExercisesInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.ExercisesSchema:
    """
    Метод для создания нового упражнения.

    Тело запроса:
    - **name**: наименование упражнения
    - **type_of_exercise_id**: id типа упражнения
    - **muscle_group_in_exercise**: список из
        - **id**: уникальный идентификатор мышечной группы
        - **name**: наименование мышечной группы
        - **coefficient**: коэффициент использования в упражнении.

    Возвращает:
    - **id**: уникальный идентификатор упражнения
    - **name**: наименование упражнения
    - **created_by**: id пользователя, который создал упражнение
    - **type_of_exercise_id**: id типа упражнения
    - **muscle_group_in_exercise**: список из
        - **id**: уникальный идентификатор мышечной группы
        - **name**: наименование мышечной группы
        - **coefficient**: коэффициент использования в упражнении.
    - **is_global**: упражнение видят все или нет
    """
    logging.debug(f"{exercise=}\n{current_credentials_user.login}")
    result = await crud.post_exercises(user_id=current_credentials_user.id, db=db, exercise=exercise)
    logging.debug(f"{result=}")
    return schemas.ExercisesSchema.model_validate(result.to_dict())


@app.get("/exercise/all/", tags=["Exercise"], summary="Получение всех упражнений пользователя")
async def app_get_exercise_all(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> List[schemas.ExercisesSchema]:
    """
    Метод для получения упражнения пользователя из базы данных.

    Возвращает список из:
    - **id**: уникальный идентификатор упражнения
    - **name**: наименование упражнения
    - **created_by**: id пользователя, который создал упражнение
    - **type_of_exercise_id**: id типа упражнения
    - **muscle_group_in_exercise**: список из
        - **id**: уникальный идентификатор мышечной группы
        - **name**: наименование мышечной группы
        - **coefficient**: коэффициент использования в упражнении.
    - **is_global**: упражнение видят все или нет
    """
    logging.debug(f"{current_credentials_user.login}")
    result = await crud.get_exercise_all(user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return [schemas.ExercisesSchema.model_validate(i.to_dict()) for i in result]


@app.get("/exercise/{id}/", tags=["Exercise"], summary="Получение упражнения по ID")
async def app_get_exercise(
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.ExercisesSchema:
    """
    Метод для получения упражнения из базы данных.

    Path параметры:
    - **id**: уникальный идентификатор упражнения.

    Возвращает:
    - **id**: уникальный идентификатор упражнения
    - **name**: наименование упражнения
    - **created_by**: id пользователя, который создал упражнение
    - **type_of_exercise_id**: id типа упражнения
    - **muscle_group_in_exercise**: список из
        - **id**: уникальный идентификатор мышечной группы
        - **name**: наименование мышечной группы
        - **coefficient**: коэффициент использования в упражнении.
    - **is_global**: упражнение видят все или нет
    """
    logging.debug(f"{id=}\n{current_credentials_user.login}")
    result = await crud.get_exercise(user_id=current_credentials_user.id, exercise_id=id, db=db)
    logging.debug(f"{result=}")
    return schemas.ExercisesSchema.model_validate(result.to_dict())


@app.put("/exercise/{id}/", tags=["Exercise"], summary="Изменение упражнения")
async def app_put_exercise(
        id: int,
        exercise: schemas.ExercisesSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.ExercisesSchema:
    """
    Метод для изменения упражнения по id.

    Path параметры:
    - **id**: уникальный идентификатор упражнения.

    Тело запроса:
    - **id**: уникальный идентификатор упражнения
    - **name**: наименование упражнения
    - **created_by**: id пользователя, который создал упражнение
    - **type_of_exercise_id**: id типа упражнения
    - **muscle_group_in_exercise**: список из
        - **id**: уникальный идентификатор мышечной группы
        - **name**: наименование мышечной группы
        - **coefficient**: коэффициент использования в упражнении.
    - **is_global**: упражнение видят все или нет

    Возвращает:
    - **id**: уникальный идентификатор упражнения
    - **name**: наименование упражнения
    - **created_by**: id пользователя, который создал упражнение
    - **type_of_exercise_id**: id типа упражнения
    - **muscle_group_in_exercise**: список из
        - **id**: уникальный идентификатор мышечной группы
        - **name**: наименование мышечной группы
        - **coefficient**: коэффициент использования в упражнении.
    - **is_global**: упражнение видят все или нет
    """
    logging.debug(f"{id=}\n{exercise=}\n{current_credentials_user.login}")
    result = await crud.put_exercise(exercise_id=id, exercise=exercise, user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return schemas.ExercisesSchema.model_validate(result.to_dict())


@app.delete("/exercise/{id}/", tags=["Exercise"], summary="Удаление упражнения")
async def app_delete_exercise(
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.ExercisesSchema:
    """
    Метод для удаления упражнения по id

    Path параметры:
    - **id**: уникальный идентификатор упражнения.

    Возвращает:
    - **id**: уникальный идентификатор упражнения
    - **name**: наименование упражнения
    - **created_by**: id пользователя, который создал упражнение
    - **type_of_exercise_id**: id типа упражнения
    - **muscle_group_in_exercise**: список из
        - **id**: уникальный идентификатор мышечной группы
        - **name**: наименование мышечной группы
        - **coefficient**: коэффициент использования в упражнении.
    - **is_global**: упражнение видят все или нет
    """
    logging.debug(f"{id=}\n{current_credentials_user.login}")
    result = await crud.delete_exercise(user_id=current_credentials_user.id, exercise_id=id, db=db)
    logging.debug(f"{result=}")
    return schemas.ExercisesSchema.model_validate(result.to_dict())

#=======================================================================================================================
#                                       Ручки с шаблонами тренировок
#=======================================================================================================================

@app.post("/trainingtemplate/add/", tags=["Training Template"], summary="Создание нового шаблона тренировки")
async def app_post_training_template(
        training_template: schemas.TrainingTemplateInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.TrainingTemplateOutSchema:
    """
    Метод для создания нового шаблона тренировки.

    Тело запроса:
    - **name**: наименование шаблона;
    - **details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.

    Возвращает:
    - **id**: уникальный идентификатор шаблона;
    - **name**: наименование шаблона;
    - **user_id**: уникальный идентификатор владельца шаблона тренировки;
    - **details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    """
    logging.debug(f"{training_template=}\n{current_credentials_user.login}")
    result = await crud.post_training_template(db=db, user_id=current_credentials_user.id, training_template=training_template)
    logging.debug(f"{result=}")
    return schemas.TrainingTemplateOutSchema.model_validate(result.to_dict())


@app.get("/trainingtemplate/all/", tags=["Training Template"], summary="Получение шаблона тренировки")
async def app_get_training_template_all(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> List[schemas.TrainingTemplateOutSchema]:
    """
    Метод для получения всех шаблонов тренировки пользователя.

    Возвращает:
    - **id**: уникальный идентификатор шаблона;
    - **name**: наименование шаблона;
    - **user_id**: уникальный идентификатор владельца шаблона тренировки;
    - **details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    """
    logging.debug(f"{current_credentials_user.login}")
    result = await crud.get_training_template_all(user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return [schemas.TrainingTemplateOutSchema.model_validate(i.to_dict()) for i in result]


@app.put("/trainingtemplate/{id}/", tags=["Training Template"], summary="Изменение шаблона тренировки")
async def app_patch_training_template(
        id: int,
        training_template: schemas.TrainingTemplateInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.TrainingTemplateOutSchema:
    """
    Метод для изменения шаблона тренировки по id.

    Path параметры:
    - **id**: уникальный идентификатор шаблона тренировки.

    Тело запроса:
    - **name**: наименование шаблона;
    - **details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.

    Возвращает:
    - **id**: уникальный идентификатор шаблона;
    - **name**: наименование шаблона;
    - **user_id**: уникальный идентификатор владельца шаблона тренировки;
    - **details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    """
    logging.debug(f"{id=}\n{training_template=}\n{current_credentials_user.login}")
    result = await crud.put_training_template(training_template_id=id, training_template=training_template, db=db)
    logging.debug(f"{result=}")
    return schemas.TrainingTemplateOutSchema.model_validate(result.to_dict())


@app.delete("/trainingtemplate/{id}/", tags=["Training Template"], summary="Удаление шаблона тренировки")
async def app_delete_training_template(
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.TrainingTemplateOutSchema:
    """
    Метод для удаления шаблона тренировки по id

    Path параметры:
    - **id**: уникальный идентификатор шаблона тренировки.

    Возвращает:
    - **id**: уникальный идентификатор шаблона;
    - **name**: наименование шаблона;
    - **user_id**: уникальный идентификатор владельца шаблона тренировки;
    - **details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    """
    logging.debug(f"{id=}\n{current_credentials_user.login}")
    result = await crud.delete_training_template(user_id=current_credentials_user.id, training_template_id=id, db=db)
    logging.debug(f"{result=}")
    return schemas.TrainingTemplateOutSchema.model_validate(result.to_dict())

#=======================================================================================================================
#                                  Ручки с тренировками пользователя
#=======================================================================================================================

@app.post("/calendar/{date}/", tags=["Calendar"], summary="Создание тренировки в конкретный день")
async def app_post_calendar_date(
        date: date,
        training_data: schemas.CalendarInSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.CalendarOutWithProgressSchema:
    """
    Метод для создания тренировки в календаре

    Path параметры:
    - **data**: дата тренировки из календаря.

    Тело запроса:
    - **date**: дата тренировки;
    - **user_id**: уникальный идентификатор владельца записи;
    - **total_weight**: суммарный вес за упражнение;
    - **max_weight**: максимальный вес в подходе;
    - **total_reps**: общее количество повторений;
    - **sets_count**: количество подходов;
    - **training_details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **total_weight_exercise**: суммарный вес за упражнение;
        - **max_weight_exercise**: максимальный вес в подходе за упражнение;
        - **total_reps_exercise**: общее количество повторений за упражнение;
        - **sets_count_exercise**: количество подходов за упражнение;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    - **comment**: комментарий тренирующегося.

    Возвращает:
    - **id**: уникальный идентификатор записи в календаре;
    - **date**: дата тренировки;
    - **user_id**: уникальный идентификатор владельца записи;
    - **total_weight**: суммарный вес за упражнения;
    - **max_weight**: максимальный вес в подходе;
    - **total_reps**: общее количество повторений;
    - **sets_count**: количество подходов;
    - **training_details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **total_weight_exercise**: суммарный вес за упражнение за упражнение;
        - **max_weight_exercise**: максимальный вес в подходе за упражнение;
        - **total_reps_exercise**: общее количество повторений за упражнение;
        - **sets_count_exercise**: количество подходов за упражнение;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    - **comment**: комментарий тренирующегося;
    - **progress**: содержит в себе список из словарей с упражнениями, в которых был увеличен максимальный тоннаж на подход.

    в progress не подтягивается наименование упражнения. слишком дорого по id потом получать наименование, лучше сразу отдавать
    """
    logging.debug(f"{date=}\n{training_data}\n{current_credentials_user.login}")
    result = await crud.post_create_training(date=date, user_id=current_credentials_user.id, db=db, training_data=training_data)
    logging.debug(f"{result=}")
    return result


@app.get("/calendar/", tags=["Calendar"], summary="Получение тренировок за период")
async def app_get_calendar_range(
        date_from: date,
        date_to: date,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> list[schemas.CalendarOutSchema]:
    """
    Метод для получения всех тренировок за период (например, для месячного календаря).

    Query параметры:
    - **date_from**: начало периода (включительно);
    - **date_to**: конец периода (включительно).

    Возвращает список тренировок, отсортированный по date и id. Если тренировок нет — пустой список.
    """
    if date_from > date_to:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                            detail="date_from должна быть не позже date_to.")
    logging.debug(f"{date_from=}\n{date_to=}\n{current_credentials_user.login}")
    result = await crud.get_trainings_in_range(date_from=date_from, date_to=date_to, user_id=current_credentials_user.id, db=db)
    return [schemas.CalendarOutSchema.model_validate(i.to_dict()) for i in result]


@app.get("/calendar/{date}/", tags=["Calendar"], summary="Получение всех тренировок в конкретный день")
async def app_get_calendar_date(
        date: date,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> list[schemas.CalendarOutSchema]:
    """
    Метод для получения всех тренировок в конкретный день

    Path параметры:
    - **data**: дата тренировки из календаря.

    Возвращает список из:
    - **id**: уникальный идентификатор записи в календаре;
    - **date**: дата тренировки;
    - **user_id**: уникальный идентификатор владельца записи;
    - **total_weight**: суммарный вес за упражнения;
    - **max_weight**: максимальный вес в подходе;
    - **total_reps**: общее количество повторений;
    - **sets_count**: количество подходов;
    - **training_details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **total_weight_exercise**: суммарный вес за упражнение за упражнение;
        - **max_weight_exercise**: максимальный вес в подходе за упражнение;
        - **total_reps_exercise**: общее количество повторений за упражнение;
        - **sets_count_exercise**: количество подходов за упражнение;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    - **comment**: комментарий тренирующегося.
    """
    logging.debug(f"{date=}\n{current_credentials_user.login}")
    result = await crud.get_training(date=date, user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return [schemas.CalendarOutSchema.model_validate(i.to_dict()) for i in result]


@app.put("/calendar/{date}/{id}", tags=["Calendar"], summary="Обновление данных тренировки")
async def app_put_training_template(
        date: date,
        id: int,
        calendar_template: schemas.CalendarOutSchema,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.CalendarOutWithProgressSchema:
    """
    Метод для изменения тренировки по id.

    Path параметры:
    - **date**: дата
    - **id**: уникальный идентификатор шаблона тренировки.

    Тело запроса:
    - **id**: уникальный идентификатор записи в календаре;
    - **date**: дата тренировки;
    - **user_id**: уникальный идентификатор владельца записи;
    - **total_weight**: суммарный вес за упражнения;
    - **max_weight**: максимальный вес в подходе;
    - **total_reps**: общее количество повторений;
    - **sets_count**: количество подходов;
    - **training_details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **total_weight_exercise**: суммарный вес за упражнение за упражнение;
        - **max_weight_exercise**: максимальный вес в подходе за упражнение;
        - **total_reps_exercise**: общее количество повторений за упражнение;
        - **sets_count_exercise**: количество подходов за упражнение;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    - **comment**: комментарий тренирующегося.

    Возвращает:
    - **id**: уникальный идентификатор записи в календаре;
    - **date**: дата тренировки;
    - **user_id**: уникальный идентификатор владельца записи;
    - **total_weight**: суммарный вес за упражнения;
    - **max_weight**: максимальный вес в подходе;
    - **total_reps**: общее количество повторений;
    - **sets_count**: количество подходов;
    - **training_details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **total_weight_exercise**: суммарный вес за упражнение за упражнение;
        - **max_weight_exercise**: максимальный вес в подходе за упражнение;
        - **total_reps_exercise**: общее количество повторений за упражнение;
        - **sets_count_exercise**: количество подходов за упражнение;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    - **comment**: комментарий тренирующегося;
    - **progress**: содержит в себе список из словарей с упражнениями, в которых был увеличен максимальный тоннаж на подход.

    в progress не подтягивается наименование упражнения. слишком дорого по id потом получать наименование, лучше сразу отдавать
    """
    logging.debug(f"{date=}\n{id=}\n{calendar_template=}\n{current_credentials_user.login}")
    result = await crud.put_training(date=date, id=id, user_id=current_credentials_user.id, training_data=calendar_template, db=db)
    logging.debug(f"{result=}")
    return result


@app.delete("/calendar/{date}/{id}", tags=["Calendar"], summary="Удаление тренировки")
async def app_delete_training_template(
        date: date,
        id: int,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> schemas.CalendarOutSchema:
    """
    Метод для удаления тренировки по id.

    Path параметры:
    - **date**: дата
    - **id**: уникальный идентификатор шаблона тренировки.

    Возвращает:
    - **id**: уникальный идентификатор записи в календаре;
    - **date**: дата тренировки;
    - **user_id**: уникальный идентификатор владельца записи;
    - **total_weight**: суммарный вес за упражнения;
    - **max_weight**: максимальный вес в подходе;
    - **total_reps**: общее количество повторений;
    - **sets_count**: количество подходов;
    - **training_details**: содержит в себе список упражнений из шаблона тренировки:
        - **exercise_id**: уникальный идентификатор упражнения;
        - **total_weight_exercise**: суммарный вес за упражнение за упражнение;
        - **max_weight_exercise**: максимальный вес в подходе за упражнение;
        - **total_reps_exercise**: общее количество повторений за упражнение;
        - **sets_count_exercise**: количество подходов за упражнение;
        - **sets**: содержит в себе список подходов, рабочих весов, повторений и отдыха:
            - **approach_number**: номер подхода;
            - **weight**: вес, который использовался в подходе;
            - **repetitions**: количество повторений в подходе;
            - **rest**: отдых после подхода.
    - **comment**: комментарий тренирующегося.
    """
    logging.debug(f"{date=}\n{id=}\n{current_credentials_user.login}")
    result = await crud.delete_training(date=date, training_id=id, user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return schemas.CalendarOutSchema.model_validate(result.to_dict())

#=======================================================================================================================
#                                                  Аналитика
#=======================================================================================================================


@app.get("/analytics/musclemap/", tags=["Analytics"], summary="Метод для составления тепловой карты тела")
async def app_get_analytics_musclemap(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> list[schemas.MuscleGroupCoefSchemaForMuscleMap]:
    """
    Метод для получения тепловой карты спортсмена на странице "Аналитика". Возвращает список из мышечных групп,
    которые были задействованы в течение недели.

    Path параметры:
    -

    Возвращает список из:
    - **id**: уникальный идентификатор мышечной группы;
    - **name**: наименование мышечной группы;
    - **coefficient**: коэффициент использования мышечной группы в течение недели;

    Цвета на 1 группу мышц: 0–5 подходов — серый, 5–10 — синий, 10–20 — зелёный, >20 — красный
    """
    logging.debug(f"{current_credentials_user.login=}")
    result = await crud.get_muscle_map(start_date=date.today(), end_date=date.today() - timedelta(days=6), user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return result


@app.get("/analytics/e1rm/", tags=["Analytics"], summary="История e1RM по упражнению")
async def app_get_analytics_e1rm(
        exercise_id: int,
        date_from: date,
        date_to: date,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> list[schemas.E1RMSchema]:
    """
    Метод для получения истории дневного e1RM (лучший расчётный максимум за день) по упражнению.

    Query параметры:
    - **exercise_id**: уникальный идентификатор упражнения;
    - **date_from**: начало периода (включительно);
    - **date_to**: конец периода (включительно).

    Возвращает список точек, отсортированный по date (абсолютные значения e1RM, кг).
    Если данных нет — пустой список.
    """
    if date_from > date_to:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                            detail="date_from должна быть не позже date_to.")
    logging.debug(f"{exercise_id=}\n{date_from=}\n{date_to=}\n{current_credentials_user.login}")
    result = await crud.get_e1rm_history(user_id=current_credentials_user.id, exercise_id=exercise_id,
                                         date_from=date_from, date_to=date_to, db=db)
    return [schemas.E1RMSchema.model_validate(i.to_dict()) for i in result]


@app.get("/analytics/acwr/", tags=["Analytics"], summary="Получение всех тренировок в конкретный день")
async def app_get_acwr(
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> float:
    """
    Метод для получения отношение острой (последние 7 дней) к хронической (последние 28 дней) нагрузки (ACWR светофор).

    Path параметры:
    -

    Возвращает int (float).

    Вообще нужно подумать, как доработать данный параметр,
    т.к. если были перерывы - то он не правильно считает. Доработка под вопросом.
    """
    logging.debug(f"{current_credentials_user.login=}")
    result = await crud.get_acwr(user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return result


@app.get("/analytics/session_load/", tags=["Analytics"], summary="Получение session load за период")
async def app_session_load(
        date_from: date,
        date_to: date,
        db: AsyncSession = Depends(get_db),
        current_credentials_user: schemas.UserCredentialsSchema = Depends(get_current_user)
) -> list[schemas.CalendarSessionLoad]:
    """
    Метод для получения сессионной нагрузки за последние 28 дней (включая сегодня).

    Path параметры:
    -

    Query параметры:
    - **date_from**: дата начала расчета;
    - **date_to**: дата окончания расчета;

    Возвращает список:
    - **date**: уникальный идентификатор упражнения;
    - **session_load**: начало периода (включительно);
    """
    logging.debug(f"{current_credentials_user.login=}")
    result = await crud.get_session_load(date_from=date_from, date_to=date_to, user_id=current_credentials_user.id, db=db)
    logging.debug(f"{result=}")
    return result


#=======================================================================================================================
#                                                  Страницы
#=======================================================================================================================

#
# @app.get("/calendar/")
# async def app_get_calendar():
#     return {"message": "Main page (calendar)"}