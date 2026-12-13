from fastapi import HTTPException, status, Depends
from sqlalchemy import select, result_tuple, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from datetime import datetime, timedelta, timezone, date

from sqlalchemy.sql.functions import session_user

from backend import models, schemas, secure
from backend.log_config import logging
from backend.decorators import *
from backend.config import settings
import jwt
from jwt.exceptions import InvalidTokenError

from backend.models import E1rmDaily


async def get_user(db: AsyncSession, login: str) -> schemas.UserCredentialsSchema | None:
    result = await db.execute(
        select(models.UserCredentials).where(models.UserCredentials.login == login))
    result = result.scalar()

    if result:
        return schemas.UserCredentialsSchema(**result.to_dict())
    return None


async def authenticate_user(db: AsyncSession, login: str, password: str):
    user = await get_user(db, login)
    if not user:
        secure.verify_password(password, secure.DUMMY_HASH)
        return False
    if not secure.verify_password(password, user.password):
        return False
    return user

def create_access_token(data: dict, expires_delta: timedelta | None = None):
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.now(timezone.utc) + expires_delta
    else:
        expire = datetime.now(timezone.utc) + timedelta(minutes=15)
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)
    return encoded_jwt

# async def get_current_user(db: AsyncSession, token: str = Depends(oauth2_scheme)):
#     credentials_exception = HTTPException(
#         status_code=status.HTTP_401_UNAUTHORIZED,
#         detail="Could not validate credentials",
#         headers={"WWW-Authenticate": "Bearer"},
#     )
#     try:
#         payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
#         login = payload.get("sub")
#         if login is None:
#             raise credentials_exception
#         token_data = schemas.TokenData(login=login)
#
#     except InvalidTokenError:
#         raise credentials_exception
#
#     user = get_user(db, login=token_data.login)
#     if user is None:
#         raise credentials_exception
#     return user


async def sign_up(user_credentials: schemas.UserCredentialsInSchema, db: AsyncSession) -> models.UserCredentials | Exception:
    """
    В функции sign_up осуществляется проверка на почту.
    В случае удачной проверки пользователь будет добавлен в таблицу "user_credentials"
    """
    try:
        # Хэширование пароля
        user_credentials.password = secure.get_password_hash(user_credentials.password)

        result = await db.execute(
            select(models.UserCredentials).where(models.UserCredentials.login == user_credentials.login))
        result = result.scalars().all()

        if result:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST,
                                detail=f"Почта {user_credentials.login} уже используется.")

        db_user_credentials = models.UserCredentials(**user_credentials.model_dump())
        db.add(db_user_credentials)
        await db.commit()
        await db.refresh(db_user_credentials)

        return db_user_credentials

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в sign_up: {error_msg}")
        print(f"Параметры запроса: {user_credentials.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_user_credentials(db: AsyncSession, token: schemas.Token) -> models.UserCredentials | Exception:
    try:
        payload = jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
        login = payload.get("sub")

        result = await db.execute(
            select(models.UserCredentials).where(models.UserCredentials.login == login))
        result = result.scalar()

        if not result:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED,
                                detail=f"Логин {login} некорректный")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_type_of_exercise: {error_msg}")
        print(f"Параметры запроса: {token=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )


#=======================================================================================================================
#                                Добавление, просмотр и удаление типов упражнений
#=======================================================================================================================

@access_control_admin
async def create_type_of_exercise(current_user: schemas.UserCredentialsSchema, typeofexercise: schemas.TypeOfExercisesInSchema, db: AsyncSession) -> models.TypeOfExercise | Exception:
    """
    Добавление типа упражнения в базу данных
    """
    try:
        db_typeofexercise = models.TypeOfExercise(**typeofexercise.model_dump())
        db.add(db_typeofexercise)
        await db.commit()
        await db.refresh(db_typeofexercise)
        return db_typeofexercise

    except IntegrityError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"IntegrityError в create_type_of_exercise: {error_msg}")
        print(f"Параметры запроса: {typeofexercise.model_dump()}")

        if "UniqueViolationError" in error_msg:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Тип упражнений с названием '{typeofexercise.name}' уже существует"
            )
        else:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Внутренняя ошибка сервера"
            )

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в create_type_of_exercise: {error_msg}")
        print(f"Параметры запроса: {typeofexercise.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_type_of_exercise(current_user: schemas.UserCredentialsSchema, db: AsyncSession, typeofexercise_id: int) -> models.TypeOfExercise | Exception:
    """
    Функция, которая получает id типа упражнения и возвращает все данные по id типа упражнения
    """
    try:
        result =  await db.get(models.TypeOfExercise, typeofexercise_id)

        if result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Типа упражнений с ID {str(typeofexercise_id)} не существует.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_type_of_exercise: {error_msg}")
        print(f"Параметры запроса: {typeofexercise_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_all_type_of_exercises(current_user: schemas.UserCredentialsSchema, db: AsyncSession) -> list[models.TypeOfExercise]:
    """
    Функция, которая возвращает все типы упражнений
    """
    try:
        db_result = await db.execute(select(models.TypeOfExercise))
        result = db_result.scalars().all()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"Отсутствуют типы упражнений.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_all_type_of_exercises: {error_msg}")
        print(f"Параметры запроса: None")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

@access_control_admin
async def delete_type_of_exercise(current_user: schemas.UserCredentialsSchema, db: AsyncSession, typeofexercise_id: int) -> models.TypeOfExercise | Exception:
    """
    Функция, которая получает id типа упражнения и удалят его
    """
    try:
        result =  await db.get(models.TypeOfExercise, typeofexercise_id)

        if result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Типа упражнений с ID {str(typeofexercise_id)} не существует.")

        await db.delete(result)
        await db.commit()

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в delete_type_of_exercise: {error_msg}")
        print(f"Параметры запроса: {typeofexercise_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )


#=======================================================================================================================
#                                Добавление, просмотр и удаление мышечных групп
#=======================================================================================================================


@access_control_admin
async def create_muscle_group(current_user: schemas.UserCredentialsSchema, db: AsyncSession, muscle_group: schemas.MuscleGroupInSchema) -> models.MuscleGroup | Exception:
    """
    Добавление мышечной группы в базу данных
    """
    try:
        db_muscle_group = models.MuscleGroup(**muscle_group.model_dump())
        db.add(db_muscle_group)
        await db.commit()
        await db.refresh(db_muscle_group)
        return db_muscle_group

    except IntegrityError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"IntegrityError в create_muscle_group: {error_msg}")
        print(f"Параметры запроса: {muscle_group.model_dump()}")

        if "UniqueViolationError" in error_msg:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Тип упражнений с названием '{muscle_group.name}' уже существует"
            )

        else:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Внутренняя ошибка сервера"
            )

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в create_muscle_group: {error_msg}")
        print(f"Параметры запроса: {muscle_group.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_muscle_group(current_user: schemas.UserCredentialsSchema, db: AsyncSession, muscle_group_id: int) -> models.MuscleGroup | Exception:
    """
    Функция, которая получает id мышечной группы и возвращает все данные по id мышечной группы
    """
    try:
        result =  await db.get(models.MuscleGroup, muscle_group_id)

        if result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Типа упражнений с ID {str(muscle_group_id)} не существует.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_muscle_group: {error_msg}")
        print(f"Параметры запроса: {muscle_group_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_all_muscle_group(current_user: schemas.UserCredentialsSchema, db: AsyncSession) -> list[models.MuscleGroup]:
    """
    Функция, которая возвращает все типы упражнений
    """
    try:
        db_result = await db.execute(select(models.MuscleGroup))
        result = db_result.scalars().all()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"Отсутствуют мышечные группы.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_all_muscle_group: {error_msg}")
        print(f"Параметры запроса: None")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

@access_control_admin
async def delete_muscle_group(current_user: schemas.UserCredentialsSchema, db: AsyncSession, muscle_group_id: int) -> models.MuscleGroup | Exception:
    """
    Функция, которая получает id мышечной группы и удалят его
    """
    try:
        result = await db.get(models.MuscleGroup, muscle_group_id)

        if result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"Типа упражнений с ID {muscle_group_id} не существует.")

        await db.delete(result)
        await db.commit()

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в delete_muscle_group: {error_msg}")
        print(f"Параметры запроса: {muscle_group_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )


#=======================================================================================================================
#                                      Добавление и просмотр пользователей
#=======================================================================================================================


async def add_user(db: AsyncSession, user: schemas.UsersSchema) -> models.Users | Exception:
    try:
        db_user = models.Users(**user.model_dump())
        db.add(db_user)
        await db.commit()
        await db.refresh(db_user)

        return db_user

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в create_user: {error_msg}")
        print(f"Параметры запроса: {user.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_user_data(db: AsyncSession, user_id: int) -> models.Users | Exception:
    """
    Функция, которая получает id пользователя и возвращается все данные пользователя из таблицы "Users"
    """
    try:
        result = await db.get(models.Users, user_id)

        if result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"Пользователя с ID {str(user_id)} не существует.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_user_data: {error_msg}")
        print(f"Параметры запроса: {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def put_user_data(db: AsyncSession, user_id: int, user: schemas.UsersInSchema) -> models.Users | Exception:
    """
    Полная замена данных профиля пользователя
    """
    current_user = await get_user_data(db=db, user_id=user_id)

    try:
        for field, value in user.model_dump().items():
            setattr(current_user, field, value)

        await db.commit()
        await db.refresh(current_user)
        return current_user

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в put_user_data: {error_msg}")
        print(f"Параметры запроса: {user_id=}, {user.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )


#=======================================================================================================================
#                                      Добавление, просмотр и удаление упражнений
#=======================================================================================================================

async def get_exercise_all(user_id: int, db: AsyncSession) -> list[models.Exercises] | Exception:
    """
    Функция для получения всех упражнений пользователя
    """
    try:
        result = await db.execute(select(models.Exercises).where((models.Exercises.created_by == user_id) | (models.Exercises.is_global == True)))
        result = result.scalars().all()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"Отсутствует список упражнений")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_exercise: {error_msg}")
        print(f"Параметры запроса: {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def post_exercises(user_id: int, db: AsyncSession, exercise: schemas.ExercisesInSchema) -> models.Exercises | Exception:
    """
    Функция для создания упражнения. От пользователя (администратора) требует задать имя и указать тип упражнения
    и мышечной группы, к которой относится упражнение
    """
    try:
        # Проверка на наличие типа упражнения в бд
        result = await db.execute(select(models.TypeOfExercise).where(models.TypeOfExercise.id == exercise.type_of_exercise_id))
        result = result.scalar()

        if result is None:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                                detail=f"Указанного типа упражнения нет.")

        # Проверка на наличие группы мышц
        for musclegroupcoefschema in exercise.muscle_group_in_exercise:

            result = await db.execute(select(models.MuscleGroup).where(models.MuscleGroup.id == musclegroupcoefschema.id))
            result = result.scalar()

            if result is None:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_CONTENT, detail=f"Указанной группы мышц не существует.")

        # Добавление данных
        exercise = schemas.ExercisesValidateSchema(created_by=user_id, **exercise.model_dump())
        db_exercises = models.Exercises(**exercise.model_dump())
        db.add(db_exercises)
        await db.commit()
        await db.refresh(db_exercises)
        return db_exercises

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в post_exercises: {error_msg}")
        print(f"Параметры запроса: {exercise.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_exercise(user_id: int, db: AsyncSession, exercise_id: int) -> models.Exercises | Exception:
    """
    Функция, которая получает id и возвращает упражнение
    """
    try:
        result = await db.execute(select(models.Exercises).where(
            ((models.Exercises.created_by == user_id) | (models.Exercises.is_global == True)) & (models.Exercises.id == exercise_id)))
        result = result.scalar()

        if result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"У вас нет такого упражнения")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_exercise: {error_msg}")
        print(f"Параметры запроса: {exercise_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def put_exercise(
        db: AsyncSession,
        exercise_id: int,
        exercise: schemas.ExercisesSchema,
        user_id: int) -> models.Exercises | Exception:
    """
    Изменение упражнения
    """
    exercise = exercise.model_dump(exclude_unset=True)
    try:
        # Есть ли у данного пользователя такое упражнение и не имеет ли оно флага "is_global"
        current_exercise = await db.execute(select(models.Exercises).where(
            (models.Exercises.id == exercise_id) &
            (models.Exercises.created_by == user_id)
        ))
        exercise_db = current_exercise.scalar_one_or_none()
        if not exercise_db:
            raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="У вас нет такого упражнения"
            )
        exercise_db.name = exercise["name"]
        exercise_db.type_of_exercise_id = exercise["type_of_exercise_id"]
        exercise_db.muscle_group_in_exercise = exercise["muscle_group_in_exercise"]

        await db.commit()
        await db.refresh(exercise_db)
        return exercise_db

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в put_exercise: {error_msg}")
        print(f"Параметры запроса: {user_id=}, {exercise_id=}, {exercise.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def delete_exercise(
        user_id: int,
        db: AsyncSession,
        exercise_id: int) -> models.Exercises | Exception:
    """
    Функция, которая получает id типа упражнения и удалят его
    """
    try:
        result = await db.execute(select(models.Exercises).where(
            (models.Exercises.id == exercise_id) & (models.Exercises.created_by == user_id)))
        result = result.scalars().first()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Упражнения с ID {exercise_id} не существует.")

        await db.delete(result)
        await db.commit()

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в delete_training_template: {error_msg}")
        print(f"Параметры запроса: {exercise_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )


#=======================================================================================================================
#                           Добавление, получение, изменение и удаление шаблонов тренировок.
#=======================================================================================================================


async def post_training_template(db: AsyncSession, user_id: int, training_template: schemas.TrainingTemplateInSchema) -> models.TrainingTemplate | Exception:
    """
    Добавление шаблона тренировки
    """
    try:
        # Проверка на наличие упражнения в бд
        for exercise in training_template.details:
            result = await db.execute(
                select(models.Exercises).where(models.Exercises.id == exercise.exercise_id))
            result = result.scalar()

        if result is None:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                                detail=f"Указанного упражнения не существует.")

        db_training_template = models.TrainingTemplate(user_id=user_id, **training_template.model_dump())
        db.add(db_training_template)
        await db.commit()
        await db.refresh(db_training_template)
        return db_training_template

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в post_training_template: {error_msg}")
        print(f"Параметры запроса: {user_id=}, {training_template.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_training_template(training_template_id: int, db: AsyncSession) -> models.TrainingTemplate | Exception:
    """
    Функция, которая получает id шаблона тренировки и возвращает все данные из таблицы
    """
    try:
        result = await db.get(models.TrainingTemplate, training_template_id)

        if result is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Шаблона тренировки с ID {training_template_id=} не найдено.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_training_template: {error_msg}")
        print(f"Параметры запроса: {training_template_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_training_template_all(user_id: int, db: AsyncSession) -> list[models.TrainingTemplate] | Exception:
    """
    Функция, которая получает user_id и возвращает все шаблоны
    """
    try:
        result = await db.execute(select(models.TrainingTemplate).where(models.TrainingTemplate.user_id == user_id))
        result = result.scalars().all()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"У пользователя нет шаблонов тренировок.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_training_template_all: {error_msg}")
        print(f"Параметры запроса: {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_all_user_training_templates(db: AsyncSession, user_id: int) -> list[models.TrainingTemplate] | Exception:
    """
    Функция, которая возвращает список всех шаблонов тренировок пользователя
    """
    try:
        db_result = await db.execute(select(models.TrainingTemplate).where(models.TrainingTemplate.user_id == user_id))
        result = db_result.scalars().all()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"Отсутствуют типы упражнений.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_all_type_of_exercises: {error_msg}")
        print(f"Параметры запроса: None")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def put_training_template(
        db: AsyncSession,
        training_template_id: int,
        training_template: schemas.TrainingTemplateInSchema) -> models.TrainingTemplate | Exception:
    """
    Изменение шаблона тренировки
    """

    current_training_template = await get_training_template(db=db, training_template_id=training_template_id)

    try:
        convert_training_template = training_template.model_dump(exclude_unset=True)
        current_training_template.name = convert_training_template["name"]
        current_training_template.details = convert_training_template["details"]

        await db.commit()
        await db.refresh(current_training_template)
        return current_training_template

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в put_training_template: {error_msg}")
        print(f"Параметры запроса: {training_template_id=}, {training_template.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def delete_training_template(
        user_id: int,
        db: AsyncSession,
        training_template_id: int) -> models.TrainingTemplate | Exception:
    """
    Функция, которая получает id типа упражнения и удалят его
    """
    try:
        result = await db.execute(select(models.TrainingTemplate).where(
            (models.TrainingTemplate.id == training_template_id) & (models.TrainingTemplate.user_id == user_id)))
        result = result.scalars().first()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Типа упражнений с ID {training_template_id} не существует.")

        await db.delete(result)
        await db.commit()

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в delete_training_template: {error_msg}")
        print(f"Параметры запроса: {training_template_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )



#=======================================================================================================================
#                           Добавление, получение, изменение и удаление тренировок.
#=======================================================================================================================


async def post_create_training(date: date, user_id: int, db: AsyncSession, training_data: schemas.CalendarInSchema) -> models.Calendar | Exception:
    """
    Добавление тренировки
    """
    try:
        # Переменная для хранения всех ID упражнения из тренировки
        exercise_in_training = set()

        # Переменная, в которую будут записаны все изменения прогресса.
        # Нужна только для уведомления, были бы прогрессы в данной тренировке
        progress_e1rm = []

        # Подучать, как реалимзовать проверку, существует ли упраднения из тренировки в базе (в идеале всего за 1 запрос)
        # # Проверка на наличие упражнения в бд
        # for exercise in training_data.training_details:
        #     result = await db.execute(
        #         select(models.Exercises).where(models.Exercises.id == exercise.exercise_id))
        #     result = result.scalar()
        #
        # if result is None:
        #     raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
        #                         detail=f"Указанного упражнения не существует.")


        for exercise in training_data.training_details:
            exercise_in_training.add(exercise.exercise_id)

            e1rm_exercise = 0
            exercise.total_weight_exercise = 0
            exercise.max_weight_exercise = 0
            exercise.total_reps_exercise = 0
            exercise.sets_count_exercise = 0

            # Можно будет удалить, если с фронта будут приходить корректные посчитанные данные
            for approach in exercise.sets:
                exercise.total_weight_exercise += approach.weight * approach.repetitions
                exercise.total_reps_exercise += approach.repetitions

                if exercise.max_weight_exercise < approach.weight:
                    exercise.max_weight_exercise = approach.weight
                exercise.sets_count_exercise += 1

                if approach.repetitions <= 12:
                    if e1rm_exercise < approach.weight*(1+approach.repetitions/30):
                        e1rm_exercise = approach.weight*(1+approach.repetitions/30)

            training_data.total_weight += exercise.total_weight_exercise
            training_data.total_reps += exercise.total_reps_exercise
            if training_data.max_weight < exercise.max_weight_exercise:
                training_data.max_weight = exercise.max_weight_exercise
            training_data.sets_count += exercise.sets_count_exercise

            # Проверяем, есть ли на эту дату уже записанные e1rm в таблице в бд, если да,
            # то нужно менять эти данные, если нет, то просто добавим
            # Очень плохо в цикле обращаться к БД. Подумать, как обыграть всего за один запрос для всех упражнений
            db_current_e1rm = await db.execute(select(models.E1rmDaily).where(
                (models.E1rmDaily.date == date) & (models.E1rmDaily.user_id == user_id) & (
                        models.E1rmDaily.exercise_id == exercise.exercise_id)))
            current_e1rm = db_current_e1rm.scalars().first()

            # Если ещё нет с таким упражнением строчки - создаем новую, если есть, то просто меняем e1rm.
            if not current_e1rm:
                db_e1rm = models.E1rmDaily(
                    user_id=user_id,
                    date=date,
                    exercise_id=exercise.exercise_id,
                    e1rm_daily=round(e1rm_exercise, 2)
                )
                db.add(db_e1rm)
            else:
                if current_e1rm.e1rm_daily < e1rm_exercise:
                    current_e1rm.e1rm_daily = round(e1rm_exercise, 2)

        # Получаем список всех максимумов по всем упражнениям из тренировки
        db_max_exercises_e1rm = await db.execute(
            select(models.E1rmDaily.exercise_id, func.max(models.E1rmDaily.e1rm_daily).label("max_e1rm_daily"))
            .where(
                (models.E1rmDaily.exercise_id.in_(exercise_in_training)) &
                (models.E1rmDaily.user_id == user_id) &
                (models.E1rmDaily.date != date))
            .group_by(models.E1rmDaily.exercise_id))
        db_max_exercises_e1rm = db_max_exercises_e1rm.mappings().all()

        # Создание отдельного словаря, где ключ - exercise_id, а e1rm_max = значение
        max_exercises_e1rm = {}
        for i in db_max_exercises_e1rm:
            max_exercises_e1rm[i["exercise_id"]] = i["max_e1rm_daily"]

        # Получаем список всех упражнений из тренировки за указанную дату
        db_date_exercises_e1rm = await db.execute(select(models.E1rmDaily)
        .where(
            (models.E1rmDaily.exercise_id.in_(exercise_in_training)) &
            (models.E1rmDaily.user_id == user_id) &
            (models.E1rmDaily.date == date)))
        db_date_exercises_e1rm = db_date_exercises_e1rm.scalars().all()

        # На user_id, date и exercise_id - вместе они все уникальны, поэтому на 1 date и 1 user_id будет уникальный список exercise_id
        for exercise in db_date_exercises_e1rm:
            # Первое выполнение упражнения — сравнивать не с чем, это не прогресс
            if exercise.exercise_id in max_exercises_e1rm and exercise.e1rm_daily > max_exercises_e1rm[exercise.exercise_id]:
                progress_e1rm.append({
                    "id": exercise.id,
                    "user_id": exercise.user_id,
                    "date": exercise.date,
                    "exercise_id": exercise.exercise_id,
                    "e1rm_daily": round(exercise.e1rm_daily - max_exercises_e1rm[exercise.exercise_id], 2)
                })

        db_training = models.Calendar(
            date=date,
            user_id=user_id,
            session_load=training_data.sRPE*(training_data.time//60),
            **training_data.model_dump()
        )
        db.add(db_training)
        await db.commit()
        await db.refresh(db_training)
        result = db_training.to_dict()
        result["progress"] = progress_e1rm
        return result

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в post_create_training: {error_msg}")
        print(f"Параметры запроса: {date=}, {user_id=}, {training_data.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_training(date: date, user_id: int, db: AsyncSession) -> list[models.Calendar] | Exception:
    """
    Добавление тренировки
    """
    try:
        db_result = await db.execute(select(models.Calendar).where(
            (models.Calendar.date == date) & (models.Calendar.user_id == user_id)))
        result = db_result.scalars().all()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"Тренировки отсутствуют в данный день.")

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_training: {error_msg}")
        print(f"Параметры запроса: None")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_trainings_in_range(date_from: date, date_to: date, user_id: int, db: AsyncSession) -> list[models.Calendar] | Exception:
    """
    Получение тренировок за период (границы включительные)
    """
    try:
        db_result = await db.execute(select(models.Calendar).where(
            (models.Calendar.date >= date_from) &
            (models.Calendar.date <= date_to) &
            (models.Calendar.user_id == user_id))
            .order_by(models.Calendar.date, models.Calendar.id))
        return db_result.scalars().all()

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_trainings_in_range: {error_msg}")
        print(f"Параметры запроса: {date_from=}, {date_to=}, {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def put_training(date: date,
                       id: int,
                       user_id: int,
                       training_data: schemas.CalendarInSchema,
                       db: AsyncSession) -> schemas.CalendarOutWithProgressSchema | Exception:
    """
    Изменение тренировки в конкретный день
    """
    try:
        # Переменная для хранения всех ID упражнения из тренировки
        exercise_in_training = set()

        # Переменная, в которую будут записаны все изменения прогресса.
        # Нужна только для уведомления, были бы прогрессы в данной тренировке
        progress_e1rm = []

        # Это нужно делать после всей работы с данными пользователя, т.к. может быть такие, что что-то введено
        # некорректно и требуется правка. Если нужна правка, то зачем вообще запрашивать данныеиз БД
        current_calendar_training = await db.execute(select(models.Calendar).where(
            (models.Calendar.date == date) & (models.Calendar.id == id) & (models.Calendar.user_id == user_id)))
        current_calendar_training = current_calendar_training.scalars().first()


        # Переделать вообще всю работу с convert_training_template. Нет необходимости использовать model_dump и другую
        # переменную, нужно работать с тем, что дает пользователь, как в методе "post_create_training"
        convert_training_template = training_data.model_dump(exclude_unset=True)

        convert_training_template["total_weight"] = 0
        convert_training_template["total_reps"] = 0
        convert_training_template["max_weight"] = 0
        convert_training_template["sets_count"] = 0

        for exercise in convert_training_template["training_details"]:
            exercise_in_training.add(exercise["exercise_id"])

            e1rm_exercise = 0
            exercise["total_weight_exercise"] = 0
            exercise["max_weight_exercise"] = 0
            exercise["total_reps_exercise"] = 0
            exercise["sets_count_exercise"] = 0

            # Можно будет удалить, если с фронта будут приходить корректные посчитанные данные
            for approach in exercise["sets"]:
                exercise["total_weight_exercise"] += approach["weight"] * approach["repetitions"]
                exercise["total_reps_exercise"] += approach["repetitions"]

                if exercise["max_weight_exercise"] < approach["weight"]:
                    exercise["max_weight_exercise"] = approach["weight"]
                exercise["sets_count_exercise"] += 1

                if approach["repetitions"] <= 12:
                    if e1rm_exercise < approach["weight"]*(1+approach["repetitions"]/30):
                        e1rm_exercise = approach["weight"]*(1+approach["repetitions"]/30)

            convert_training_template["total_weight"] += exercise["total_weight_exercise"]
            convert_training_template["total_reps"] += exercise["total_reps_exercise"]
            if convert_training_template["max_weight"] < exercise["max_weight_exercise"]:
                convert_training_template["max_weight"] = exercise["max_weight_exercise"]
            convert_training_template["sets_count"] += exercise["sets_count_exercise"]

            # Проверяем, есть ли на эту дату уже записанные e1rm в таблице в бд, если да,
            # то нужно менять эти данные, если нет, то просто добавим
            db_current_e1rm = await db.execute(select(models.E1rmDaily).where(
                (models.E1rmDaily.date == date) & (models.E1rmDaily.user_id == user_id) & (
                            models.E1rmDaily.exercise_id == exercise["exercise_id"])))
            current_e1rm = db_current_e1rm.scalars().first()

            # Если ещё нет с таким упражнением строчки - создаем новую, если есть, то просто меняем e1rm.
            if not current_e1rm:
                db_e1rm = models.E1rmDaily(
                    user_id=user_id,
                    date=date,
                    exercise_id=exercise["exercise_id"],
                    e1rm_daily=round(e1rm_exercise, 2)
                )
                db.add(db_e1rm)
            else:
                if current_e1rm.e1rm_daily < e1rm_exercise:
                    current_e1rm.e1rm_daily = round(e1rm_exercise, 2)

        # Получаем список всех максимумов по всем упражнениям из тренировки
        db_max_exercises_e1rm = await db.execute(
            select(models.E1rmDaily.exercise_id, func.max(models.E1rmDaily.e1rm_daily).label("max_e1rm_daily"))
            .where(
                (models.E1rmDaily.exercise_id.in_(exercise_in_training)) &
                (models.E1rmDaily.user_id == user_id) &
                (models.E1rmDaily.date != date))
            .group_by(models.E1rmDaily.exercise_id))
        db_max_exercises_e1rm = db_max_exercises_e1rm.mappings().all()

        # Создание отдельного словаря, где ключ - exercise_id, а e1rm_max = значение
        max_exercises_e1rm = {}
        for i in db_max_exercises_e1rm:
            max_exercises_e1rm[i["exercise_id"]] = i["max_e1rm_daily"]

        # Получаем список всех упражнений из тренировки за указанную дату
        db_date_exercises_e1rm = await db.execute(select(models.E1rmDaily)
            .where(
                (models.E1rmDaily.exercise_id.in_(exercise_in_training)) &
                (models.E1rmDaily.user_id == user_id) &
                (models.E1rmDaily.date == date)))
        db_date_exercises_e1rm = db_date_exercises_e1rm.scalars().all()

        # На user_id, date и exercise_id - вместе они все уникальны, поэтому на 1 date и 1 user_id будет уникальный список exercise_id
        for exercise in db_date_exercises_e1rm:
            # Первое выполнение упражнения — сравнивать не с чем, это не прогресс
            if exercise.exercise_id in max_exercises_e1rm and exercise.e1rm_daily > max_exercises_e1rm[exercise.exercise_id]:
                progress_e1rm.append({
                    "id": exercise.id,
                    "user_id": exercise.user_id,
                    "date": exercise.date,
                    "exercise_id": exercise.exercise_id,
                    "e1rm_daily": round(exercise.e1rm_daily - max_exercises_e1rm[exercise.exercise_id], 2)
                })

        current_calendar_training.sRPE = convert_training_template["sRPE"]
        current_calendar_training.time = convert_training_template["time"]
        current_calendar_training.total_weight = convert_training_template["total_weight"]
        current_calendar_training.total_reps = convert_training_template["total_reps"]
        current_calendar_training.max_weight = convert_training_template["max_weight"]
        current_calendar_training.sets_count = convert_training_template["sets_count"]
        current_calendar_training.training_details = convert_training_template["training_details"]
        current_calendar_training.comment = convert_training_template["comment"]
        current_calendar_training.session_load = current_calendar_training.sRPE * (current_calendar_training.time // 60)

        await db.commit()
        await db.refresh(current_calendar_training)
        result = current_calendar_training.to_dict()
        result["progress"] = progress_e1rm
        return result

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в put_training: {error_msg}")
        print(f"Параметры запроса: {date=}, {id=}, {user_id=}, {training_data.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера."
        )

async def delete_training(date: date,
                          training_id: int,
                          user_id: int,
                          db: AsyncSession) -> models.TrainingTemplate | Exception:
    """
    Функция, которая получает id типа упражнения и удалят его
    """
    try:
        result = await db.execute(select(models.Calendar).where(
            (models.Calendar.id == training_id) & (models.Calendar.user_id == user_id) & (models.Calendar.date == date)))
        result = result.scalars().first()

        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Типа упражнений с ID {training_id} не существует.")

        await db.delete(result)
        await db.commit()

        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в delete_training: {error_msg}")
        print(f"Параметры запроса: {date=}, {id=}, {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Внутренняя ошибка сервера."
        )


#=======================================================================================================================
#                                                Различные аналитики.
#=======================================================================================================================


async def get_muscle_map(
        start_date: date,
        end_date: date,
        user_id: int,
        db: AsyncSession
) -> list[schemas.MuscleGroupCoefSchema] | Exception:
    """
    Получение тепловой карты на основе тренировок за последние 7 дней (вкл. сегодня)
    """
    try:
        result = {}

        # Все тренировки за период
        db_result = await db.execute(select(models.Calendar).where(
            (models.Calendar.date <= start_date) &
            (models.Calendar.date >= end_date) &
            (models.Calendar.user_id == user_id)))
        result_training_days = db_result.scalars().all()

        if not db_result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail=f"У вас нет данных для анализа")

        # Достаем все упражнения, которые были в эти дни
        exercises_set = set()

        for day in result_training_days:
            for exercise in day.training_details:
                exercises_set.add(exercise["exercise_id"])

        # Получаем из БД все упражнения с доп инфой (интересует мышечные группы и их коэффициенты)
        db_exercises = await db.execute(select(models.Exercises).where(models.Exercises.id.in_(list(exercises_set))))
        db_exercises = db_exercises.scalars().all()

        # Далее создаем словарь, который хранит в себе информацию об id упражнений и задействованных мышечных группах
        dict_exercises = {}

        for i in db_exercises:
            if i.id not in dict_exercises:
                dict_exercises[i.id] = i.to_dict()

        # Собираем итоговый словарь, в котором будут id мышечной группы и словарь из доп данных (id (не нужно), name
        # (не нужно), coefficient (нужно. мы его будем суммировать в зависимости от количества подходов))
        # Тут мы берем в цикл каждый день тренировочный
        for day in result_training_days:
            # тут мы в цикл берем каждое упражнение + подходы
            for exercise in day.training_details:
                # Тут мы берем каждую группу мышц из упражнения и начинаем считать и добавлять в итоговый словарь
                for muscle_group in dict_exercises[exercise["exercise_id"]]["muscle_group_in_exercise"]:
                    if muscle_group["id"] not in result:
                        muscle_group["coefficient"] = muscle_group["coefficient"] * len(exercise["sets"])
                        result[muscle_group["id"]] = muscle_group
                    else:
                        temp_muscle_group = result[muscle_group["id"]]
                        temp_muscle_group["coefficient"] += muscle_group["coefficient"] * len(exercise["sets"])
                        result[muscle_group["id"]] = temp_muscle_group

        return list(result.values())

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_muscle_map: {error_msg}")
        print(f"Параметры запроса: {start_date=}, {end_date=}, {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Внутренняя ошибка сервера."
        )

async def get_e1rm_history(
        user_id: int,
        exercise_id: int,
        date_from: date,
        date_to: date,
        db: AsyncSession
) -> list[models.E1rmDaily] | Exception:
    """
    История дневного e1RM по упражнению за период (границы включительные)
    """
    try:
        db_result = await db.execute(select(models.E1rmDaily).where(
            (models.E1rmDaily.user_id == user_id) &
            (models.E1rmDaily.exercise_id == exercise_id) &
            (models.E1rmDaily.date >= date_from) &
            (models.E1rmDaily.date <= date_to) &
            # Дни только с подходами > 12 повторений или со своим весом дают e1RM = 0 — это не точка графика
            (models.E1rmDaily.e1rm_daily > 0))
            .order_by(models.E1rmDaily.date))
        return db_result.scalars().all()

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_e1rm_history: {error_msg}")
        print(f"Параметры запроса: {user_id=}, {exercise_id=}, {date_from=}, {date_to=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
        )

async def get_acwr(
        user_id: int,
        db: AsyncSession
) -> float | Exception:
    """
    Получение Acute:Chronic Workload Ratio, соотношение острой и хронической нагрузки (сравнение средней нагрузки за 7 дней и 28 дней)
    """
    try:
        end_date = date.today() - timedelta(days=1)
        # Границы включительные: ровно 7 и 28 дней, заканчивая вчерашним
        middle_date = end_date - timedelta(days=6)
        start_date = end_date - timedelta(days=27)

        # Сумма по полю session_load за 28 дней (хроническая нагрузка)
        chronic_workload_db_result = await db.execute(select(func.sum(models.Calendar.session_load)).where(
            (models.Calendar.date <= end_date) &
            (models.Calendar.date >= start_date) &
            (models.Calendar.user_id == user_id)))
        chronic_workload_db_result = chronic_workload_db_result.scalar_one()

        # SUM по пустой выборке возвращает NULL
        if not chronic_workload_db_result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail="У вас не было тренировок за последний месяц.")

        # Сумма по полю session_load за 7 дней (острая нагрузка)
        acute_workload_db_result = await db.execute(select(func.sum(models.Calendar.session_load)).where(
            (models.Calendar.date <= end_date) &
            (models.Calendar.date >= middle_date) &
            (models.Calendar.user_id == user_id)))
        acute_workload_db_result = acute_workload_db_result.scalar_one() or 0

        # Хроническая нагрузка — средняя за неделю из 28 дней, иначе норма была бы ≈ 0.25 вместо ≈ 1.0
        return round(acute_workload_db_result / (chronic_workload_db_result / 4), 1)

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_acwr: {error_msg}")
        print(f"Параметры запроса: {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Внутренняя ошибка сервера."
        )


async def get_session_load(
        user_id: int,
        db: AsyncSession
) -> list[schemas.CalendarSessionLoad] | Exception:
    """
    Получение Acute:Chronic Workload Ratio, соотношение острой и хронической нагрузки (сравнение средней нагрузки за 7 дней и 28 дней)
    """
    try:
        date_to = date.today()
        date_from = date_to - timedelta(days=27)

        # Сумма по полю session_load за 28 дней (хроническая нагрузка)
        session_load_user_db_result = await db.execute(select(models.Calendar.date, models.Calendar.session_load).where(
            (models.Calendar.date <= date_to) &
            (models.Calendar.date >= date_from) &
            (models.Calendar.user_id == user_id)))
        result = [i for i in session_load_user_db_result.mappings().all()]

        # Проверка результата
        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND,
                                detail="У вас не было тренировок за последний месяц.")

        # Хроническая нагрузка — средняя за неделю из 28 дней, иначе норма была бы ≈ 0.25 вместо ≈ 1.0
        return result

    except SQLAlchemyError as e:
        error_msg = str(e)

        print(f"SQLAlchemyError в get_srpe: {error_msg}")
        print(f"Параметры запроса: {user_id=}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Внутренняя ошибка сервера."
        )


