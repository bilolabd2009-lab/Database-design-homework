DROP SCHEMA IF EXISTS exam17 CASCADE;
CREATE SCHEMA exam17;

CREATE TABLE exam17.students (
    student_id integer PRIMARY KEY,
    full_name text NOT NULL,
    email text UNIQUE
);

CREATE TABLE exam17.courses (
    course_id integer PRIMARY KEY,
    title text NOT NULL,
    price numeric(10,2) NOT NULL CHECK (price >= 0),
    is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE exam17.enrollments (
    enrollment_id integer PRIMARY KEY,
    student_id integer NOT NULL REFERENCES exam17.students(student_id),
    course_id integer NOT NULL REFERENCES exam17.courses(course_id),
    enrolled_at date NOT NULL,
    status text NOT NULL CHECK (status IN ('active','cancelled','completed')),
    fee numeric(10,2) NOT NULL CHECK (fee >= 0),
    UNIQUE (student_id, course_id)
);

INSERT INTO exam17.students VALUES
    (1,'Анна','anna@example.test'), (2,'Борис',NULL),
    (3,'Вера','vera@example.test'), (4,'Глеб',NULL),
    (5,'Дина','dina@example.test');

INSERT INTO exam17.courses VALUES
    (10,'SQL',3000,true), (20,'Python',4000,true),
    (30,'Web',2500,true), (40,'Архив',1000,false),
    (50,'Git',2000,true);

INSERT INTO exam17.enrollments VALUES
    (101,1,10,'2026-12-01','active',2800),
    (102,1,20,'2026-12-02','active',4000),
    (103,2,10,'2026-12-02','active',3000),
    (104,2,30,'2026-12-03','cancelled',2500),
    (105,3,20,'2026-12-03','active',3800),
    (106,3,30,'2026-12-04','active',2500),
    (107,4,40,'2026-12-04','completed',1000),
    (108,4,10,'2026-12-05','cancelled',2900);
-- задание 2--
CREATE TABLE exam17.payments (
    payment_id integer PRIMARY KEY,
    enrollment_id integer NOT NULL REFERENCES exam17.enrollments(enrollment_id),
    amount numeric(10,2) NOT NULL CHECK (amount > 0),
    method text NOT NULL DEFAULT 'card' CHECK (method IN ('card','cash'))
);

ALTER TABLE exam17.courses
    ADD COLUMN seats integer NOT NULL DEFAULT 20 CHECK (seats > 0);

SELECT course_id, title, seats FROM exam17.courses ORDER BY course_id;
-- задание 3--
INSERT INTO exam17.payments (payment_id, enrollment_id, amount, method) VALUES
    (1001, 101, 1000, 'card'),
    (1002, 105, 2000, 'cash'),
    (1003, 106, 500, 'card')
RETURNING payment_id, amount;

SELECT * FROM exam17.payments WHERE payment_id = 1001;
UPDATE exam17.payments SET amount = amount + 500 WHERE payment_id = 1001;

INSERT INTO exam17.payments (payment_id, enrollment_id, amount, method)
VALUES (1002, 105, 2300, 'cash')
ON CONFLICT (payment_id) DO UPDATE SET amount = EXCLUDED.amount;

SELECT * FROM exam17.payments WHERE payment_id = 1003;
DELETE FROM exam17.payments WHERE payment_id = 1003;

SELECT * FROM exam17.payments ORDER BY payment_id;
-- задание 4--
SELECT course_id, title, price,
       CASE WHEN price >= 3000 THEN 'high' ELSE 'standard' END AS price_band
FROM exam17.courses
WHERE is_active = true AND price BETWEEN 2000 AND 4000
ORDER BY price DESC, course_id ASC;

SELECT student_id, full_name, COALESCE(email, 'нет') AS contact
FROM exam17.students
WHERE email IS NULL OR full_name LIKE 'В%'
ORDER BY student_id;
-- задание 5--
SELECT s.student_id, s.full_name, e.enrollment_id,
       c.title AS course_title, e.status
FROM exam17.students s
LEFT JOIN exam17.enrollments e ON e.student_id = s.student_id
LEFT JOIN exam17.courses c ON c.course_id = e.course_id
ORDER BY s.student_id, e.enrollment_id NULLS LAST;
-- задание 6--
SELECT c.course_id, c.title,
       COUNT(e.enrollment_id) AS active_count,
       COALESCE(SUM(e.fee), 0) AS active_total
FROM exam17.courses c
LEFT JOIN exam17.enrollments e ON e.course_id = c.course_id AND e.status = 'active'
GROUP BY c.course_id, c.title
ORDER BY c.course_id;

SELECT c.course_id, c.title, COUNT(e.enrollment_id) AS active_count
FROM exam17.courses c
LEFT JOIN exam17.enrollments e ON e.course_id = c.course_id AND e.status = 'active'
GROUP BY c.course_id, c.title
HAVING COUNT(e.enrollment_id) >= 2
ORDER BY c.course_id;
-- задание 7--
CREATE OR REPLACE VIEW exam17.student_active_totals AS
WITH active_sum AS (
    SELECT student_id, SUM(fee) AS total_fee
    FROM exam17.enrollments
    WHERE status = 'active'
    GROUP BY student_id
)
SELECT s.student_id, s.full_name, a.total_fee
FROM exam17.students s 
INNER JOIN active_sum a ON a.student_id = s.student_id;

SELECT * FROM exam17.student_active_totals ORDER BY student_id;

SELECT student_id, full_name, total_fee
FROM exam17.student_active_totals
WHERE total_fee > (SELECT AVG(total_fee) FROM exam17.student_active_totals)
ORDER BY total_fee DESC, student_id ASC;
-- задание 8--
BEGIN;
SELECT enrollment_id, fee FROM exam17.enrollments WHERE enrollment_id = 101;
UPDATE exam17.enrollments SET fee = 1.00 WHERE enrollment_id = 101;
SELECT enrollment_id, fee FROM exam17.enrollments WHERE enrollment_id = 101;
ROLLBACK;
SELECT enrollment_id, fee FROM exam17.enrollments WHERE enrollment_id = 101;
-- задание 9--
DROP ROLE IF EXISTS exam17_reader;
BEGIN;
CREATE ROLE exam17_reader NOLOGIN;
GRANT USAGE ON SCHEMA exam17 TO exam17_reader;
GRANT SELECT ON exam17.courses TO exam17_reader;

SELECT has_schema_privilege('exam17_reader', 'exam17', 'USAGE') AS schema_usage,
       has_table_privilege('exam17_reader', 'exam17.courses', 'SELECT') AS sel_priv,
       has_table_privilege('exam17_reader', 'exam17.courses', 'UPDATE') AS upd_priv;

REVOKE SELECT ON exam17.courses FROM exam17_reader;

SELECT has_table_privilege('exam17_reader', 'exam17.courses', 'SELECT') AS sel_priv_after;
ROLLBACK;
SELECT count(*) AS students FROM exam17.students;
SELECT count(*) AS courses FROM exam17.courses;
SELECT count(*) AS enrollments FROM exam17.enrollments;
SELECT count(*) AS payments FROM exam17.payments;

SELECT SUM(fee) AS active_total FROM exam17.enrollments WHERE status = 'active';
SELECT fee FROM exam17.enrollments WHERE enrollment_id = 101;