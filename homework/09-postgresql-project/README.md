# ДЗ 09. Проект PostgreSQL: платформа объявлений

Тема №7. База данных по этапам 1 и 2 ([Этапы 1 и 2.docx](<Этапы 1 и 2.docx>)).

| Файл | Содержание |
|---|---|
| [schema.sql](schema.sql) | 8 таблиц, первичные и внешние ключи, CHECK/UNIQUE, индексы, триггеры бизнес-правил Б1–Б19 |
| [data.sql](data.sql) | Тестовые данные для проверки связей и запросов |
| [queries.sql](queries.sql) | 15 запросов: фильтрация, JOIN, группировка, агрегаты, рекурсивные CTE |

## Запуск

В пустой базе (PostgreSQL 15+):

```
psql -d ads_project -f schema.sql
psql -d ads_project -f data.sql
psql -d ads_project -f queries.sql
```

Проверено на PostgreSQL 16: все три файла выполняются без ошибок, запросы данные не меняют.
