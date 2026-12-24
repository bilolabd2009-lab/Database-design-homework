DROP SCHEMA IF EXISTS patch2027 CASCADE;
CREATE SCHEMA patch2027;
SET search_path TO patch2027;

CREATE TABLE sections (
    section_id integer PRIMARY KEY,
    title      text NOT NULL UNIQUE,
    plan       integer NOT NULL CHECK (plan > 0)
);

CREATE TABLE changes (
    change_id  integer PRIMARY KEY,
    section_id integer NOT NULL REFERENCES sections(section_id),
    body       text NOT NULL,
    priority   integer NOT NULL CHECK (priority BETWEEN 1 AND 5)
);

INSERT INTO sections VALUES
    (1, 'Исправленные ошибки',      3),
    (2, 'Новые функции',            3),
    (3, 'Оптимизация',              2),
    (4, 'Известные проблемы',       1),
    (5, 'Пасхалка',                 1),
    (6, 'Системные требования',     1),
    (7, 'Ачивка для преподавателя', 1);

INSERT INTO changes VALUES
    (1,  1, 'Функция «сделаю завтра» больше не возвращает NULL', 5),
    (2,  1, 'Устранена утечка памяти: выученное к зачёту не стирается сразу после зачёта', 5),
    (3,  1, 'Исправлен бесконечный цикл «ещё одна серия, и спать»', 4),
    (4,  2, 'ROLLBACK для неудачных ответов у доски', 5),
    (5,  2, 'Тёмная тема для утра: первая пара начинается, только когда рассвело', 3),
    (6,  2, 'Автосохранение гениальных мыслей, которые пришли в душе', 2),
    (7,  3, 'На носки добавлен индекс: второй находится за O(log n)', 2),
    (8,  3, 'Подготовка к экзамену распределена на весь семестр, а не на последнюю ночь', 4),
    (9,  4, 'Дедлайн по-прежнему наступает раньше, чем начинается работа', 5),
    (10, 5, 'Одногруппники, пусть SELECT счастье FROM year_2027 вернёт вам всё без LIMIT!', 5),
    (11, 6, 'Процессор: голова, выспавшаяся хотя бы 8 часов', 4),
    (12, 6, 'Память: 5 ГБ свободно под новые знания', 3),
    (13, 6, 'Питание: 2 кг мандаринов и чай', 5),
    (14, 6, 'Сеть: друг, который скинет конспект', 4),
    (15, 7, '«Повелитель JOIN-ов»: соединил группу 25/3 со знаниями и не потерял ни одной строки', 5);

CREATE VIEW patch_notes AS
SELECT s.section_id, s.title AS section, c.change_id, c.body, c.priority
FROM sections AS s
JOIN changes AS c ON c.section_id = s.section_id;

SELECT section, body
FROM patch_notes
ORDER BY section_id, change_id;

WITH fact AS (
    SELECT section_id, COUNT(*) AS cnt
    FROM changes
    GROUP BY section_id
)
SELECT s.title, s.plan, COALESCE(f.cnt, 0) AS fact,
       CASE WHEN COALESCE(f.cnt, 0) >= s.plan THEN 'готово' ELSE 'не хватает' END AS state
FROM sections AS s
LEFT JOIN fact AS f ON f.section_id = s.section_id
ORDER BY s.section_id;

SELECT p.section, p.body, p.priority
FROM patch_notes AS p
WHERE p.priority > (SELECT AVG(c.priority) FROM changes AS c WHERE c.section_id = p.section_id)
ORDER BY p.section_id, p.change_id;

SELECT s.title
FROM sections AS s
WHERE EXISTS (SELECT 1 FROM changes AS c WHERE c.section_id = s.section_id AND c.priority = 5)
ORDER BY s.section_id;

SELECT section, COUNT(*) AS items, ROUND(AVG(priority), 2) AS avg_priority
FROM patch_notes
GROUP BY section_id, section
HAVING AVG(priority) > (SELECT AVG(priority) FROM changes)
ORDER BY avg_priority DESC, section_id;

WITH missing AS (
    SELECT s.section_id
    FROM sections AS s
    LEFT JOIN changes AS c ON c.section_id = s.section_id
    GROUP BY s.section_id, s.plan
    HAVING COUNT(c.change_id) < s.plan
)
SELECT '2027.0' AS version,
       (SELECT COUNT(*) FROM changes) AS changes_total,
       CASE WHEN (SELECT COUNT(*) FROM missing) = 0
            THEN 'Можно устанавливать. С Новым годом!'
            ELSE 'Релиз отложен' END AS release_status;
