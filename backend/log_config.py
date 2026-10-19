import logging
from logging.handlers import RotatingFileHandler


#Хранение под файл нет необходимости, поэтому уберу логирование в файл и оставлю только логирование в консоль
# + буду регулировать уровень логирования
handler = RotatingFileHandler(
    "app.log",
    maxBytes=10 * 1024 * 1024,  # 10 MB
    backupCount=5,              # хранить app.log.1 ... app.log.5
    encoding="utf-8",
    delay=True,                 # открыть файл только при первой записи
)

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    # handlers=[handler],
)