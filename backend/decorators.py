from functools import wraps
from typing import Callable

from fastapi import HTTPException, status
from . import crud, schemas

def access_control_admin(func: Callable):
    @wraps(func)
    async def wrapper(*args, **kwargs):

        try:
            if kwargs['current_user'].role == 'admin':
                res = await func(*args, **kwargs)
                return res
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="У Вас недостаточно прав для выполнения данного действия"
            )
        except KeyError as e:
            error_msg = str(e)

            print(f"KeyError в access_control_admin: {error_msg}")
            print(f"func {func.__name__} args {args=} kwargs {kwargs=}")

            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Внутренняя ошибка сервера"
            )
    return wrapper