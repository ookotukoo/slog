from pydantic import BaseModel, ConfigDict, EmailStr, Field
import datetime
from typing import Dict, Any, List

from .models import GenderEnum, UserRoleEnum


class Token(BaseModel):
    access_token: str
    token_type: str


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
    weight: int
    height: int
    age: datetime.date
    gender: GenderEnum


class UserCredentialsInSchema(BaseModel):
    model_config = ConfigDict(use_enum_values=True)

    login: EmailStr
    password: str = Field(max_length=255)
    role: UserRoleEnum = Field(default=UserRoleEnum.user)


class UserCredentialsOutSchema(BaseModel):
    model_config = ConfigDict(use_enum_values=True)

    login: EmailStr
    role: UserRoleEnum
    created_at: datetime.datetime


class UserCredentialsSchema(UserCredentialsOutSchema):
    id: int
    password: str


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
    coefficient: float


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
    approach_number: int
    weight: int
    repetitions: int
    rest: int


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


class CalendarInSchema(BaseModel):
    total_weight: int = Field(default=0)
    max_weight: int = Field(default=0)
    total_reps: int = Field(default=0)
    sets_count: int = Field(default=0)
    training_details: TrainingTemplateOutSchema
    comment: str

class CalendarOutSchema(CalendarInSchema):
    id: int
    date: datetime.date
    user_id: int