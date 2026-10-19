import datetime
import enum
from typing import List

from sqlalchemy import String, func, ForeignKey
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from .database import Base


class GenderEnum(str, enum.Enum):
    M = "M"
    F = "F"


class UserRoleEnum(enum.Enum):
    admin = "admin"
    user = "user"


class UserCredentials(Base):
    __tablename__ = "user_credentials"

    id: Mapped[int] = mapped_column(primary_key=True)
    login: Mapped[str] = mapped_column(String(50), unique=True)
    password: Mapped[str] = mapped_column(String(255))
    role: Mapped[UserRoleEnum]
    created_at: Mapped[datetime.datetime] = mapped_column(default=func.now())

    def to_dict(self):
        return {
            "id": self.id,
            "login": self.login,
            "password": self.password,
            "role": self.role,
            "created_at": self.created_at
        }

class Users(Base):
    __tablename__ = "users"

    id: Mapped[int] = mapped_column(ForeignKey("user_credentials.id", ondelete="CASCADE"), primary_key=True)
    name: Mapped[str] = mapped_column(String(50))
    last_name: Mapped[str] = mapped_column(String(70))
    weight: Mapped[int]
    height: Mapped[int]
    age: Mapped[datetime.date]
    gender: Mapped[GenderEnum]

    def to_dict(self):
        return {
            "id": self.id,
            "name": self.name,
            "last_name": self.last_name,
            "weight": self.weight,
            "height": self.height,
            "age": self.age,
            "gender": self.gender
        }


class TypeOfExercise(Base):
    __tablename__ = "type_of_exercise"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(50), unique=True)

    def to_dict(self):
        return {
            "id": self.id,
            "name": self.name
        }


class MuscleGroup(Base):
    __tablename__ = "muscle_group"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(50), unique=True)

    def to_dict(self):
        return {
            "id": self.id,
            "name": self.name
        }


class Exercises(Base):
    __tablename__ = "exercises"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(70))
    created_by: Mapped[int] = mapped_column(ForeignKey("user_credentials.id", ondelete="CASCADE"))
    type_of_exercise_id: Mapped[int] = mapped_column(ForeignKey("type_of_exercise.id", ondelete="CASCADE"))
    muscle_group_in_exercise: Mapped[dict] = mapped_column(JSONB)
    is_global: Mapped[bool] = mapped_column(default=False)

    def to_dict(self):
        return {
            "id": self.id,
            "name": self.name,
            "created_by": self.created_by,
            "type_of_exercise_id": self.type_of_exercise_id,
            "muscle_group_in_exercise": self.muscle_group_in_exercise,
            "is_global": self.is_global
        }


class TrainingTemplate(Base):
    __tablename__ = "training_template"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(70))
    user_id: Mapped[int] = mapped_column(ForeignKey("user_credentials.id", ondelete="CASCADE"))
    details: Mapped[dict] = mapped_column(JSONB)

    def to_dict(self):
        result = {"id": self.id, "name": self.name}
        if self.user_id is not None:
            result["user_id"] = self.user_id
        if self.details is not None:
            result["details"] = self.details

        return result


class Calendar(Base):
    __tablename__ = "calendar"

    id: Mapped[int] = mapped_column(primary_key=True)
    date: Mapped[datetime.datetime]
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"))
    total_weight: Mapped[int] = mapped_column(default=0)  # суммарный вес за упражнение
    max_weight: Mapped[int] = mapped_column(default=0)    # максимальный вес в подходе
    total_reps: Mapped[int] = mapped_column(default=0)    # общее количество повторений
    sets_count: Mapped[int] = mapped_column(default=0)    # количество подходов
    training_details: Mapped[dict] = mapped_column(JSONB)
    comment: Mapped[str] = mapped_column(default="")

    def to_dict(self):
        return {
            "id": self.id,
            "date": self.date,
            "user_id": self.user_id,
            "total_weight": self.total_weight,
            "max_weight": self.max_weight,
            "total_reps": self.total_reps,
            "sets_count": self.sets_count,
            "training_details": self.training_details,
            "comment": self.comment
        }

