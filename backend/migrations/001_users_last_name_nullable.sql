-- create_all не меняет существующие таблицы — для уже развёрнутой БД применить вручную
ALTER TABLE users ALTER COLUMN last_name DROP NOT NULL;
