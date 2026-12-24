# ДЗ 09. Проект PostgreSQL: платформа объявлений

Тема №7. База данных по этапам 1 и 2 ([Этапы 1 и 2.docx](<Этапы 1 и 2.docx>)).

| Файл | Содержание |
|---|---|
| [schema.sql](schema.sql) | Схема ads: 8 таблиц, PK/FK, CHECK, UNIQUE, DEFAULT, индексы, роли и права |
| [data.sql](data.sql) | Тестовые данные для проверки связей и запросов |
| [queries.sql](queries.sql) | 17 запросов: фильтрация, сортировка, JOIN, GROUP BY, HAVING, UNION ALL |

## Запуск

В пустой базе (PostgreSQL):

```
psql -d ads_project -f schema.sql
psql -d ads_project -f data.sql
psql -d ads_project -f queries.sql
```

Проверено на PostgreSQL 16: все три файла выполняются без ошибок, запросы данные не меняют.
