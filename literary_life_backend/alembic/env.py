from logging.config import fileConfig

from sqlalchemy import create_engine, pool

from alembic import context
from app import models  # noqa: F401  註冊所有資料表到 Base.metadata
from app.core.config import get_settings
from app.core.database import Base

config = context.config
# 測試會透過 attributes 指定另一個資料庫；一般情況使用 DATABASE_URL。
# 不經過 set_main_option，密碼含有 % 時才不會被 ini 的內插語法誤判。
database_url: str = config.attributes.get("database_url") or get_settings().DATABASE_URL

if config.config_file_name is not None and not config.attributes.get("skip_logging"):
    fileConfig(config.config_file_name, disable_existing_loggers=False)


def run_migrations_offline() -> None:
    context.configure(url=database_url, target_metadata=Base.metadata, literal_binds=True)
    with context.begin_transaction():
        context.run_migrations()


def run_migrations_online() -> None:
    engine = create_engine(database_url, poolclass=pool.NullPool)
    with engine.connect() as connection:
        context.configure(connection=connection, target_metadata=Base.metadata)
        # 所有遷移在同一個交易內完成，中途失敗時資料庫會回到升級前的狀態。
        with context.begin_transaction():
            context.run_migrations()


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
