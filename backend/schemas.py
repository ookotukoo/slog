from pydantic import BaseModel, ConfigDict, EmailStr, Field
import datetime
from typing import Dict, Any, List

from .models import GenderEnum, UserRoleEnum


class Token(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str


class RefreshTokenInSchema(BaseModel):
    refresh_token: str


class TokenData(BaseModel):
    login: str | None = None


class UsersInSchema(BaseModel):
    model_config = ConfigDict(use_enum_values=True)

    name: str = Field(max_length=50)
    last_name: str | None = Field(default=None, max_length=70)
    weight: int = Field(gt=0, lt=700)
    height: int = Field(gt=30, lt=300)
    age: datetime.date
    gender: GenderEnum


class UsersSchema(BaseModel):
    model_config = ConfigDict(use_enum_values=True)

    id: int
    name: str
    last_name: str | None
    weight: int = Field(gt=0, lt=700)
    height: int = Field(gt=30, lt=300)
    age: datetime.date
    gender: GenderEnum


class UserCredentialsInSchema(BaseModel):
    login: EmailStr
    password: str = Field(max_length=255)


class UserCredentialsOutSchema(BaseModel):
    login: EmailStr
    created_at: datetime.datetime


class UserCredentialsSchema(UserCredentialsOutSchema):
    model_config = ConfigDict(use_enum_values=True)

    id: int
    password: str
    role: UserRoleEnum


class TypeOfExercisesInSchema(BaseModel):
    name: str = Field(max_length=50)


class TypeOfExercisesOutSchema(BaseModel):
    id: int
    name: str


class MuscleGroupInSchema(BaseModel):
    name: str = Field(max_length=50)


class MuscleGroupOutSchema(MuscleGroupInSchema):
    id: int


class MuscleGroupCoefSchema(MuscleGroupOutSchema):
    coefficient: float = Field(gt=0, le=1)

class MuscleGroupCoefSchemaForMuscleMap(MuscleGroupOutSchema):
    coefficient: float = Field(gt=0)


class ExercisesInSchema(BaseModel):
    name: str = Field(max_length=70)
    type_of_exercise_id: int
    muscle_group_in_exercise: list[MuscleGroupCoefSchema]


class ExercisesValidateSchema(ExercisesInSchema):
    created_by: int


class ExercisesSchema(BaseModel):
    id: int
    name: str
    created_by: int
    type_of_exercise_id: int
    muscle_group_in_exercise: list[MuscleGroupCoefSchema]
    is_global: bool


class ExerciseDetails(BaseModel):
    approach_number: int = Field(gt=0)
    # Дробные блины (2.5 кг) и упражнения с собственным весом (0)
    weight: float = Field(ge=0)
    repetitions: int = Field(gt=0)
    rest: int = Field(gt=0)


class ExerciseTemplateSchema(BaseModel):
    exercise_id: int
    sets: List[ExerciseDetails]


class TrainingTemplateInSchema(BaseModel):
    name: str = Field(max_length=50)
    details: List[ExerciseTemplateSchema]


class TrainingTemplateOutSchema(BaseModel):
    id: int
    name: str
    user_id: int
    details: List[ExerciseTemplateSchema]


class TrainingTemplateAllNameSchema(BaseModel):
    id: int
    name: str


class ExerciseTemplateSchemaForCalendar(ExerciseTemplateSchema):
    total_weight_exercise: float = Field(default=0, ge=0)
    max_weight_exercise: float = Field(default=0, ge=0)
    total_reps_exercise: int = Field(default=0, ge=0)
    sets_count_exercise: int = Field(default=0, ge=0)


class CalendarInSchema(BaseModel):
    sRPE: int = Field(default=0, ge=1, le=10)
    time: int = Field(gt=0)
    total_weight: float = Field(default=0, ge=0)
    max_weight: float = Field(default=0, ge=0)
    total_reps: int = Field(default=0, ge=0)
    sets_count: int = Field(default=0, ge=0)
    training_details: List[ExerciseTemplateSchemaForCalendar]
    comment: str


class CalendarOutSchema(CalendarInSchema):
    id: int
    user_id: int
    date: datetime.date
    session_load: int = Field(gt=0)


class E1RMSchema(BaseModel):
    id: int
    date: datetime.date
    user_id: int
    exercise_id: int
    e1rm_daily: float = Field(gt=0)


class CalendarOutWithProgressSchema(CalendarOutSchema):
    progress: List[E1RMSchema]

class CalendarSessionLoad(BaseModel):
    date: datetime.date
    session_load: int