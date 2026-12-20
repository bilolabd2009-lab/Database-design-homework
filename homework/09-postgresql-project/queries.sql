-- Основы проектирования баз данных · Проект PostgreSQL
-- Тема №7. Платформа объявлений — запросы
-- Выполнил: Абдуллаев Билол
-- Все запросы только читают данные.

-- 1. Дерево категорий: путь от корня и уровень (рекурсивный CTE)
WITH RECURSIVE tree AS (
    SELECT category_id, name, parent_id, level, name::text AS path
    FROM categories
    WHERE parent_id IS NULL
    UNION ALL
    SELECT c.category_id, c.name, c.parent_id, c.level, t.path || ' → ' || c.name
    FROM categories AS c
    JOIN tree AS t ON c.parent_id = t.category_id
)
SELECT category_id, level, path
FROM tree
ORDER BY path;

-- 2. Поиск (П1): активные объявления в «Транспорт» со всеми подкатегориями,
--    цена до 2 000 000, свежие сверху, с рейтингом продавца
WITH RECURSIVE subtree AS (
    SELECT category_id FROM categories WHERE name = 'Транспорт' AND parent_id IS NULL
    UNION ALL
    SELECT c.category_id
    FROM categories AS c
    JOIN subtree AS s ON c.parent_id = s.category_id
)
SELECT a.ad_id,
       a.title,
       c.name        AS category,
       a.price,
       a.published_at,
       u.full_name   AS seller,
       u.rating      AS seller_rating
FROM ads AS a
JOIN subtree    AS s ON s.category_id = a.category_id
JOIN categories AS c ON c.category_id = a.category_id
JOIN users      AS u ON u.user_id = a.user_id
WHERE a.status = 'активно'
  AND a.price <= 2000000
ORDER BY a.published_at DESC
LIMIT 20;

-- 3. Карточка объявления (П2): продавец, рейтинг, число фото и откликов
SELECT a.ad_id,
       a.title,
       a.description,
       COALESCE(a.price::text, 'договорная') AS price,
       u.full_name                            AS seller,
       u.rating                               AS seller_rating,
       (SELECT count(*) FROM photos    p WHERE p.ad_id = a.ad_id) AS photos,
       (SELECT count(*) FROM responses r WHERE r.ad_id = a.ad_id) AS responses
FROM ads AS a
JOIN users AS u ON u.user_id = a.user_id
WHERE a.ad_id = 1;

-- 4. Фото объявления в порядке показа
SELECT photo_no, file_path
FROM photos
WHERE ad_id = 9
ORDER BY photo_no;

-- 5. Отчёт по корневым категориям: объявления по статусам, отклики, средняя цена
WITH RECURSIVE roots AS (
    SELECT category_id, category_id AS root_id FROM categories WHERE parent_id IS NULL
    UNION ALL
    SELECT c.category_id, r.root_id
    FROM categories AS c
    JOIN roots AS r ON c.parent_id = r.category_id
)
SELECT root.name                                          AS root_category,
       count(a.ad_id)                                     AS ads_total,
       count(a.ad_id) FILTER (WHERE a.status = 'активно') AS ads_active,
       COALESCE(sum(rs.cnt), 0)                           AS responses,
       round(avg(a.price), 2)                             AS avg_price
FROM roots AS ro
JOIN categories AS root ON root.category_id = ro.root_id
LEFT JOIN ads AS a      ON a.category_id = ro.category_id
LEFT JOIN (SELECT ad_id, count(*) AS cnt
           FROM responses
           GROUP BY ad_id) AS rs ON rs.ad_id = a.ad_id
GROUP BY root.name
ORDER BY ads_total DESC, root.name;

-- 6. Активность пользователей: объявления, отправленные отклики, полученные отзывы
SELECT u.user_id,
       u.full_name,
       u.status,
       u.rating,
       (SELECT count(*) FROM ads       a  WHERE a.user_id = u.user_id)       AS ads,
       (SELECT count(*) FROM responses r  WHERE r.user_id = u.user_id)       AS responses_sent,
       (SELECT count(*) FROM reviews   rv WHERE rv.recipient_id = u.user_id) AS reviews_received
FROM users AS u
WHERE u.role = 'пользователь'
ORDER BY ads DESC, responses_sent DESC, u.user_id;

-- 7. Проверка Б5: сохранённый рейтинг совпадает со средней оценкой отзывов
SELECT u.user_id,
       u.full_name,
       u.rating                       AS stored_rating,
       round(avg(rv.score), 2)        AS calculated_rating,
       count(rv.review_id)            AS reviews,
       u.rating IS NOT DISTINCT FROM round(avg(rv.score), 2) AS is_consistent
FROM users AS u
LEFT JOIN reviews AS rv ON rv.recipient_id = u.user_id
GROUP BY u.user_id, u.full_name, u.rating
ORDER BY u.user_id;

-- 8. Лучшие продавцы: рейтинг не ниже 4 и минимум 2 отзыва
SELECT u.full_name,
       u.rating,
       count(rv.review_id) AS reviews
FROM users AS u
JOIN reviews AS rv ON rv.recipient_id = u.user_id
GROUP BY u.user_id, u.full_name, u.rating
HAVING count(rv.review_id) >= 2 AND u.rating >= 4
ORDER BY u.rating DESC, reviews DESC;

-- 9. Очередь модерации: новые жалобы, старые сверху
SELECT c.complaint_id,
       c.filed_at,
       c.reason,
       c.comment,
       a.ad_id,
       a.title,
       seller.full_name AS seller,
       author.full_name AS complained_by
FROM complaints AS c
JOIN ads   AS a      ON a.ad_id = c.ad_id
JOIN users AS seller ON seller.user_id = a.user_id
JOIN users AS author ON author.user_id = c.user_id
WHERE c.status = 'новая'
ORDER BY c.filed_at;

-- 10. Статистика жалоб по причинам и решениям
SELECT reason,
       count(*)                                     AS total,
       count(*) FILTER (WHERE status = 'новая')     AS new,
       count(*) FILTER (WHERE status = 'принята')   AS accepted,
       count(*) FILTER (WHERE status = 'отклонена') AS rejected
FROM complaints
GROUP BY reason
ORDER BY total DESC, reason;

-- 11. Нагрузка администраторов: рассмотренные жалобы и наложенные блокировки
SELECT u.full_name AS admin,
       (SELECT count(*) FROM complaints c WHERE c.moderator_id = u.user_id) AS complaints_reviewed,
       (SELECT count(*) FROM bans b       WHERE b.admin_id = u.user_id)     AS bans_issued
FROM users AS u
WHERE u.role = 'администратор'
ORDER BY u.user_id;

-- 12. История блокировок: кто, кем, за что и действует ли сейчас
SELECT b.ban_id,
       violator.full_name AS violator,
       admin.full_name    AS admin,
       b.reason,
       b.started_at,
       COALESCE(b.ended_at::text, 'бессрочно') AS ended_at,
       (b.ended_at IS NULL OR b.ended_at > now()) AS is_active
FROM bans AS b
JOIN users AS violator ON violator.user_id = b.user_id
JOIN users AS admin    ON admin.user_id = b.admin_id
ORDER BY b.started_at;

-- 13. Активные объявления без откликов (LEFT JOIN … IS NULL)
SELECT a.ad_id, a.title, a.published_at, u.full_name AS seller
FROM ads AS a
JOIN users AS u ON u.user_id = a.user_id
LEFT JOIN responses AS r ON r.ad_id = a.ad_id
WHERE a.status = 'активно'
  AND r.response_id IS NULL
ORDER BY a.published_at;

-- 14. Мои объявления и полученные отклики (пользователь 3)
SELECT a.ad_id,
       a.title,
       a.status,
       r.responded_at,
       responder.full_name AS responder,
       r.body
FROM ads AS a
LEFT JOIN responses AS r     ON r.ad_id = a.ad_id
LEFT JOIN users AS responder ON responder.user_id = r.user_id
WHERE a.user_id = 3
ORDER BY a.ad_id, r.responded_at;

-- 15. Динамика публикаций по месяцам
SELECT to_char(date_trunc('month', published_at), 'YYYY-MM') AS month,
       count(*)                                               AS ads_published,
       count(*) FILTER (WHERE price IS NULL)                  AS price_negotiable
FROM ads
GROUP BY date_trunc('month', published_at)
ORDER BY month;
