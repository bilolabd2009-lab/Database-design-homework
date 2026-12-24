-- Платформа объявлений: запросы (Абдуллаев Билол)

SET search_path TO ads;

-- 1. Дерево категорий (SELF JOIN)
SELECT c.category_id,
       c.level,
       COALESCE(g.name || ' → ', '') || COALESCE(p.name || ' → ', '') || c.name AS path
FROM categories AS c
LEFT JOIN categories AS p ON p.category_id = c.parent_id
LEFT JOIN categories AS g ON g.category_id = p.parent_id
ORDER BY path;

-- 2. Поиск: активные объявления в «Транспорт» и подкатегориях, цена до 2 млн
SELECT a.ad_id, a.title, c.name AS category, a.price, a.published_at,
       u.full_name AS seller, u.rating AS seller_rating
FROM ads AS a
JOIN categories AS c ON c.category_id = a.category_id
LEFT JOIN categories AS p ON p.category_id = c.parent_id
LEFT JOIN categories AS g ON g.category_id = p.parent_id
JOIN users AS u ON u.user_id = a.user_id
WHERE 'Транспорт' IN (c.name, p.name, g.name)
  AND a.status = 'активно'
  AND a.price BETWEEN 0 AND 2000000
ORDER BY a.published_at DESC
LIMIT 20;

-- 3. Поиск по названию, вторая страница по 2 штуки
SELECT ad_id, title, price
FROM ads
WHERE title ILIKE '%i%' AND status = 'активно'
ORDER BY price DESC NULLS LAST, ad_id
LIMIT 2 OFFSET 2;

-- 4. Карточка объявления: продавец, число фото и откликов
SELECT a.ad_id, a.title, a.description,
       a.price,
       CASE WHEN a.price IS NULL THEN 'договорная' ELSE 'фиксированная' END AS price_type,
       u.full_name AS seller, u.rating AS seller_rating,
       COUNT(DISTINCT ph.photo_no)   AS photos,
       COUNT(DISTINCT r.response_id) AS responses
FROM ads AS a
JOIN users AS u ON u.user_id = a.user_id
LEFT JOIN photos AS ph ON ph.ad_id = a.ad_id
LEFT JOIN responses AS r ON r.ad_id = a.ad_id
WHERE a.ad_id IN (1, 7)
GROUP BY a.ad_id, a.title, a.description, a.price, u.full_name, u.rating
ORDER BY a.ad_id;

-- 5. Ценовые группы объявлений
SELECT ad_id, title, price,
       CASE
           WHEN price IS NULL     THEN 'договорная'
           WHEN price >= 1000000  THEN 'дорого'
           WHEN price >= 50000    THEN 'средне'
           ELSE 'недорого'
       END AS price_group
FROM ads
WHERE status = 'активно'
ORDER BY price DESC NULLS LAST;

-- 6. Число объявлений во всех категориях, включая пустые (RIGHT JOIN)
SELECT c.category_id, c.name, COUNT(a.ad_id) AS ads_count
FROM ads AS a
RIGHT JOIN categories AS c ON c.category_id = a.category_id
GROUP BY c.category_id, c.name
ORDER BY ads_count DESC, c.category_id;

-- 7. Отчёт по корневым категориям
SELECT COALESCE(g.name, p.name, c.name)                    AS root_category,
       COUNT(a.ad_id)                                      AS ads_total,
       SUM(CASE WHEN a.status = 'активно' THEN 1 ELSE 0 END) AS ads_active,
       ROUND(AVG(a.price), 2)                              AS avg_price,
       MIN(a.price)                                        AS min_price,
       MAX(a.price)                                        AS max_price
FROM categories AS c
LEFT JOIN categories AS p ON p.category_id = c.parent_id
LEFT JOIN categories AS g ON g.category_id = p.parent_id
LEFT JOIN ads AS a ON a.category_id = c.category_id
GROUP BY COALESCE(g.name, p.name, c.name)
ORDER BY ads_total DESC, root_category;

-- 8. Активность пользователей
SELECT u.user_id, u.full_name, u.status, u.rating,
       COUNT(DISTINCT a.ad_id)       AS ads,
       COUNT(DISTINCT r.response_id) AS responses_sent
FROM users AS u
LEFT JOIN ads AS a       ON a.user_id = u.user_id
LEFT JOIN responses AS r ON r.user_id = u.user_id
WHERE u.role = 'пользователь'
GROUP BY u.user_id, u.full_name, u.status, u.rating
ORDER BY ads DESC, responses_sent DESC, u.user_id;

-- 9. Проверка рейтинга: сохранённый и посчитанный по отзывам
SELECT u.user_id, u.full_name,
       u.rating                  AS stored_rating,
       ROUND(AVG(rv.score), 2)   AS calculated_rating,
       COUNT(rv.review_id)       AS reviews,
       CASE WHEN u.rating = ROUND(AVG(rv.score), 2)
              OR (u.rating IS NULL AND COUNT(rv.review_id) = 0)
            THEN 'совпадает' ELSE 'ошибка' END AS check_result
FROM users AS u
LEFT JOIN reviews AS rv ON rv.recipient_id = u.user_id
GROUP BY u.user_id, u.full_name, u.rating
ORDER BY u.user_id;

-- 10. Лучшие продавцы: рейтинг от 4 и минимум 2 отзыва
SELECT u.full_name, u.rating, COUNT(*) AS reviews
FROM users AS u
JOIN reviews AS rv ON rv.recipient_id = u.user_id
GROUP BY u.user_id, u.full_name, u.rating
HAVING COUNT(*) >= 2 AND u.rating >= 4
ORDER BY u.rating DESC;

-- 11. Очередь новых жалоб
SELECT c.complaint_id, c.filed_at, c.reason, c.comment,
       a.title, seller.full_name AS seller, author.full_name AS complained_by
FROM complaints AS c
JOIN ads   AS a      ON a.ad_id = c.ad_id
JOIN users AS seller ON seller.user_id = a.user_id
JOIN users AS author ON author.user_id = c.user_id
WHERE c.status = 'новая'
ORDER BY c.filed_at;

-- 12. Жалобы по причинам и решениям
SELECT reason,
       COUNT(*) AS total,
       SUM(CASE WHEN status = 'новая'     THEN 1 ELSE 0 END) AS new,
       SUM(CASE WHEN status = 'принята'   THEN 1 ELSE 0 END) AS accepted,
       SUM(CASE WHEN status = 'отклонена' THEN 1 ELSE 0 END) AS rejected
FROM complaints
GROUP BY reason
ORDER BY total DESC, reason;

-- 13. История блокировок
SELECT b.ban_id, v.full_name AS violator, adm.full_name AS admin, b.reason,
       b.started_at, b.ended_at,
       CASE WHEN b.ended_at IS NULL OR b.ended_at > LOCALTIMESTAMP
            THEN 'действует' ELSE 'снята' END AS ban_state
FROM bans AS b
JOIN users AS v   ON v.user_id = b.user_id
JOIN users AS adm ON adm.user_id = b.admin_id
ORDER BY b.started_at;

-- 14. Активные объявления без откликов
SELECT a.ad_id, a.title, u.full_name AS seller
FROM ads AS a
JOIN users AS u ON u.user_id = a.user_id
LEFT JOIN responses AS r ON r.ad_id = a.ad_id
WHERE a.status = 'активно' AND r.response_id IS NULL
ORDER BY a.ad_id;

-- 15. Лента действий пользователя 3 (UNION ALL)
SELECT published_at AS action_date, 'объявление' AS action, title AS details
FROM ads WHERE user_id = 3
UNION ALL
SELECT r.responded_at, 'отклик', a.title
FROM responses AS r JOIN ads AS a ON a.ad_id = r.ad_id
WHERE r.user_id = 3
UNION ALL
SELECT created_at, 'отзыв', COALESCE(body, 'без текста')
FROM reviews WHERE author_id = 3
ORDER BY action_date;

-- 16. Общая статистика площадки
SELECT COUNT(*)                AS ads_total,
       COUNT(DISTINCT user_id) AS sellers,
       COUNT(price)            AS with_price,
       MIN(published_at)       AS first_ad,
       MAX(published_at)       AS last_ad
FROM ads;

-- 17. Права ролей
SELECT 'ads_guest' AS role_name,
       has_table_privilege('ads_guest', 'ads.ads', 'SELECT') AS can_select,
       has_table_privilege('ads_guest', 'ads.ads', 'INSERT') AS can_insert,
       has_table_privilege('ads_guest', 'ads.ads', 'DELETE') AS can_delete
UNION ALL
SELECT 'ads_user',
       has_table_privilege('ads_user', 'ads.ads', 'SELECT'),
       has_table_privilege('ads_user', 'ads.ads', 'INSERT'),
       has_table_privilege('ads_user', 'ads.ads', 'DELETE')
UNION ALL
SELECT 'ads_admin',
       has_table_privilege('ads_admin', 'ads.ads', 'SELECT'),
       has_table_privilege('ads_admin', 'ads.ads', 'INSERT'),
       has_table_privilege('ads_admin', 'ads.ads', 'DELETE');
