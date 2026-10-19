from fastapi import HTTPException, status, Depends
from sqlalchemy import select, result_tuple
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from datetime import datetime, timedelta, timezone, date

from backend import models, schemas, secure
from backend.log_config import logging
from backend.decorators import *
from backend.config import settings
import jwt
from jwt.exceptions import InvalidTokenError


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

@access_control_admin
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

@access_control_admin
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

@access_control_admin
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

@access_control_admin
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
        result = await db.execute(select(models.Exercises).where(models.Exercises.created_by == user_id, models.Exercises.id == exercise_id))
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


#=======================================================================================================================
#                           Добавление, получение, изменение и удаление шаблонов тренировок.
#=======================================================================================================================


async def post_training_template(db: AsyncSession, user_id: int, training_template: schemas.TrainingTemplateInSchema) -> models.TrainingTemplate | Exception:
    """
    Добавление шаблона тренировки
    """
    try:
        # Проверка на наличие типа упражнения в бд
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
        for exercise in training_data.training_details.details:
            for approach in exercise.sets:

                training_data.total_weight += approach.weight * approach.repetitions
                training_data.total_reps += approach.repetitions

                if training_data.max_weight < approach.weight:
                    training_data.max_weight = approach.weight
                training_data.sets_count += 1


        db_training = models.Calendar(date=date, user_id=user_id, **training_data.model_dump())
        db.add(db_training)
        await db.commit()
        await db.refresh(db_training)
        return db_training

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

async def put_training(date: date,
                       id: int,
                       user_id: int,
                       training_data: schemas.CalendarInSchema,
                       db: AsyncSession) -> models.Calendar | Exception:
    """
    Добавление тренировки
    """
    try:
        print(f"{training_data=}")

        current_calendar_training = await db.execute(select(models.Calendar).where(
            (models.Calendar.date == date) & (models.Calendar.id == id) & (models.Calendar.user_id == user_id)))
        current_calendar_training = current_calendar_training.scalars().first()

        print(f"1{current_calendar_training.to_dict()}")

        current_calendar_training = training_data.model_dump(exclude_unset=True)

        current_calendar_training["total_weight"] = 0
        current_calendar_training["total_reps"] = 0
        current_calendar_training["max_weight"] = 0
        current_calendar_training["sets_count"] = 0

        for exercise in current_calendar_training["training_details"]["details"]:
            for approach in exercise["sets"]:

                current_calendar_training["total_weight"] += approach["weight"] * approach["repetitions"]
                current_calendar_training["total_reps"] += approach["repetitions"]

                if current_calendar_training["max_weight"] < approach["weight"]:
                    current_calendar_training["max_weight"] = approach["weight"]
                current_calendar_training["sets_count"] += 1

        print(f"2{current_calendar_training}")

        await db.commit()
        await db.refresh(current_calendar_training)
        return current_calendar_training

    except SQLAlchemyError as e:
        await db.rollback()
        error_msg = str(e)

        print(f"SQLAlchemyError в put_training: {error_msg}")
        print(f"Параметры запроса: {date=}, {id=}, {user_id=}, {training_data.model_dump()}")

        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Внутренняя ошибка сервера"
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
        print(result)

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
            detail="Внутренняя ошибка сервера"
        )

