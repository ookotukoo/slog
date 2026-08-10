from sqlalchemy.ext.asyncio import AsyncSession, create_async_engine, async_sessionmaker
from sqlalchemy.orm import DeclarativeBase
from typing import AsyncGenerator

from .config import settings

async_engine = create_async_engine(settings.DATABASE_URL_ASY)

async_session = async_sessionmaker(async_engine, class_=AsyncSession, expire_on_commit=False)

# Зависимость для получения сессии БД
async def get_db() -> AsyncGenerator[AsyncSession, None]:
    async with async_session() as session:
        yield session

class Base(DeclarativeBase):
    pass

