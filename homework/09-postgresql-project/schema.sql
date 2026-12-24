-- Платформа объявлений: схема (Абдуллаев Билол)

DROP SCHEMA IF EXISTS ads CASCADE;
CREATE SCHEMA ads;
SET search_path TO ads;

-- Пользователи
CREATE TABLE users (
    user_id       integer PRIMARY KEY,
    full_name     text NOT NULL,
    email         text NOT NULL UNIQUE CHECK (email = lower(email)),            -- Б8
    phone         text,
    rating        numeric(3,2) CHECK (rating BETWEEN 1 AND 5),                   -- Б5
    status        text NOT NULL DEFAULT 'активен' CHECK (status IN ('активен', 'заблокирован')),
    role          text NOT NULL DEFAULT 'пользователь' CHECK (role IN ('пользователь', 'администратор')),
    registered_at timestamp NOT NULL
);

-- Категории (дерево)
CREATE TABLE categories (
    category_id integer PRIMARY KEY,
    name        text NOT NULL,
    parent_id   integer REFERENCES categories(category_id),                     -- Б6
    level       integer NOT NULL CHECK (level BETWEEN 1 AND 3),
    CHECK (parent_id <> category_id),                                           -- Б15
    UNIQUE NULLS NOT DISTINCT (parent_id, name)                                 -- Б9
);

-- Объявления
CREATE TABLE ads (
    ad_id        integer PRIMARY KEY,
    user_id      integer NOT NULL REFERENCES users(user_id),
    category_id  integer NOT NULL REFERENCES categories(category_id),           -- Б6
    title        text NOT NULL CHECK (length(trim(title)) > 0),                 -- Б7
    description  text NOT NULL,
    price        numeric(12,2) CHECK (price >= 0),                              -- Б7, NULL = договорная
    published_at timestamp NOT NULL,
    updated_at   timestamp,
    status       text NOT NULL DEFAULT 'активно' CHECK (status IN ('активно', 'снято', 'заблокировано')),
    CHECK (updated_at >= published_at)
);

-- Фото (слабая сущность)
CREATE TABLE photos (
    ad_id     integer NOT NULL REFERENCES ads(ad_id) ON DELETE CASCADE,
    photo_no  integer NOT NULL CHECK (photo_no BETWEEN 1 AND 10),               -- Б16
    file_path text NOT NULL UNIQUE,
    PRIMARY KEY (ad_id, photo_no)
);

-- Отклики
CREATE TABLE responses (
    response_id  integer PRIMARY KEY,
    user_id      integer NOT NULL REFERENCES users(user_id),
    ad_id        integer NOT NULL REFERENCES ads(ad_id),
    body         text NOT NULL,
    responded_at timestamp NOT NULL,
    UNIQUE (user_id, ad_id)                                                     -- Б12
);

-- Отзывы
CREATE TABLE reviews (
    review_id    integer PRIMARY KEY,
    author_id    integer NOT NULL REFERENCES users(user_id),
    recipient_id integer NOT NULL REFERENCES users(user_id),
    score        integer NOT NULL CHECK (score BETWEEN 1 AND 5),                -- Б4
    body         text,
    created_at   timestamp NOT NULL,
    CHECK (author_id <> recipient_id),                                          -- Б2
    UNIQUE (author_id, recipient_id)                                            -- Б3
);

-- Жалобы
CREATE TABLE complaints (
    complaint_id integer PRIMARY KEY,
    user_id      integer NOT NULL REFERENCES users(user_id),
    ad_id        integer NOT NULL REFERENCES ads(ad_id),
    reason       text NOT NULL CHECK (reason IN ('спам', 'мошенничество', 'запрещённый товар', 'другое')),
    comment      text,
    filed_at     timestamp NOT NULL,
    status       text NOT NULL DEFAULT 'новая' CHECK (status IN ('новая', 'принята', 'отклонена')),
    reviewed_at  timestamp,
    moderator_id integer REFERENCES users(user_id),
    CHECK (status = 'новая' OR (moderator_id IS NOT NULL AND reviewed_at IS NOT NULL)), -- Б19
    CHECK (reviewed_at >= filed_at),
    UNIQUE (user_id, ad_id)                                                     -- Б17
);

-- Блокировки
CREATE TABLE bans (
    ban_id     integer PRIMARY KEY,
    user_id    integer NOT NULL REFERENCES users(user_id),
    admin_id   integer NOT NULL REFERENCES users(user_id),
    reason     text NOT NULL,
    started_at timestamp NOT NULL,
    ended_at   timestamp,                                                       -- NULL = бессрочно
    CHECK (user_id <> admin_id),                                                -- Б18
    CHECK (ended_at > started_at)                                               -- Б19
);

-- Индексы (раздел 6 документа: внешние ключи и поля поиска)
-- Остальные внешние ключи уже покрыты PRIMARY KEY и UNIQUE.
CREATE INDEX ads_search_date_idx  ON ads (category_id, status, published_at DESC);
CREATE INDEX ads_search_price_idx ON ads (category_id, status, price);
CREATE INDEX ads_user_idx         ON ads (user_id);
CREATE INDEX responses_ad_idx     ON responses (ad_id);
CREATE INDEX reviews_recipient_idx ON reviews (recipient_id);
CREATE INDEX complaints_ad_idx    ON complaints (ad_id);
CREATE INDEX complaints_moderator_idx ON complaints (moderator_id);
CREATE INDEX bans_user_idx        ON bans (user_id);
CREATE INDEX bans_admin_idx       ON bans (admin_id);

-- Триггеры: правила, которые затрагивают несколько таблиц.
-- SECURITY DEFINER: проверка читает таблицы с правами владельца схемы,
-- поэтому работает и для ролей, которым эти таблицы закрыты.

-- Б11: заблокированный пользователь не публикует, не откликается,
-- не пишет отзывы и жалобы. Имя столбца с автором передаётся в TG_ARGV[0].
CREATE FUNCTION check_author_active() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
DECLARE
    v_author integer := (to_jsonb(NEW) ->> TG_ARGV[0])::integer;
BEGIN
    IF EXISTS (SELECT 1 FROM users
               WHERE user_id = v_author AND status = 'заблокирован') THEN
        RAISE EXCEPTION 'Б11: пользователь % заблокирован', v_author;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER ads_author_active BEFORE INSERT ON ads
    FOR EACH ROW EXECUTE FUNCTION check_author_active('user_id');
CREATE TRIGGER responses_author_active BEFORE INSERT ON responses
    FOR EACH ROW EXECUTE FUNCTION check_author_active('user_id');
CREATE TRIGGER reviews_author_active BEFORE INSERT ON reviews
    FOR EACH ROW EXECUTE FUNCTION check_author_active('author_id');
CREATE TRIGGER complaints_author_active BEFORE INSERT ON complaints
    FOR EACH ROW EXECUTE FUNCTION check_author_active('user_id');

-- Б15: нет циклов, у родителя нет объявлений; уровень = уровень родителя + 1
CREATE FUNCTION check_category() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
BEGIN
    IF NEW.parent_id IS NULL THEN
        NEW.level := 1;
        RETURN NEW;
    END IF;

    IF EXISTS (
        WITH RECURSIVE parents AS (
            SELECT category_id, parent_id FROM categories
            WHERE category_id = NEW.parent_id
            UNION
            SELECT c.category_id, c.parent_id
            FROM categories AS c
            JOIN parents AS p ON c.category_id = p.parent_id
        )
        SELECT 1 FROM parents WHERE category_id = NEW.category_id
    ) THEN
        RAISE EXCEPTION 'Б15: категория % образует цикл', NEW.category_id;
    END IF;

    IF EXISTS (SELECT 1 FROM ads WHERE category_id = NEW.parent_id) THEN
        RAISE EXCEPTION 'Б15: в категории % есть объявления, она должна быть конечной', NEW.parent_id;
    END IF;

    SELECT level + 1 INTO NEW.level FROM categories WHERE category_id = NEW.parent_id;
    IF NEW.level IS NULL THEN
        RAISE EXCEPTION 'Родительская категория % не найдена', NEW.parent_id;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER categories_check BEFORE INSERT OR UPDATE OF category_id, parent_id, level ON categories
    FOR EACH ROW EXECUTE FUNCTION check_category();

-- После переноса категории пересчитываются уровни её подкатегорий
CREATE FUNCTION update_child_levels() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
BEGIN
    UPDATE categories SET level = NEW.level + 1 WHERE parent_id = NEW.category_id;
    RETURN NULL;
END $$;

CREATE TRIGGER categories_child_levels AFTER UPDATE ON categories
    FOR EACH ROW WHEN (OLD.level <> NEW.level)
    EXECUTE FUNCTION update_child_levels();

-- Б15: объявление размещается только в конечной категории
CREATE FUNCTION check_ad_category() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM categories WHERE parent_id = NEW.category_id) THEN
        RAISE EXCEPTION 'Б15: категория % не конечная', NEW.category_id;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER ads_category_leaf BEFORE INSERT OR UPDATE OF category_id ON ads
    FOR EACH ROW EXECUTE FUNCTION check_ad_category();

-- Заблокированное объявление меняет только администратор (таблица 4 документа).
-- Без SECURITY DEFINER: здесь нужна роль того, кто выполняет команду.
CREATE FUNCTION check_blocked_ad() RETURNS trigger
LANGUAGE plpgsql SET search_path = ads, pg_temp AS $$
BEGIN
    IF NOT pg_has_role(current_user, 'ads_admin', 'MEMBER') THEN
        RAISE EXCEPTION 'Объявление % заблокировано, изменить его может только администратор', OLD.ad_id;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER ads_blocked BEFORE UPDATE ON ads
    FOR EACH ROW WHEN (OLD.status = 'заблокировано')
    EXECUTE FUNCTION check_blocked_ad();

-- Б1, Б10, Б13: отклик только на чужое активное объявление и не раньше публикации
CREATE FUNCTION check_response() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
DECLARE
    v_ad ads%ROWTYPE;
BEGIN
    SELECT * INTO v_ad FROM ads WHERE ad_id = NEW.ad_id;
    IF v_ad.user_id = NEW.user_id THEN
        RAISE EXCEPTION 'Б1: нельзя откликнуться на своё объявление';
    END IF;
    IF NEW.responded_at < v_ad.published_at THEN
        RAISE EXCEPTION 'Б10: отклик раньше публикации объявления';
    END IF;
    IF v_ad.status <> 'активно' THEN
        RAISE EXCEPTION 'Б13: объявление % не активно', NEW.ad_id;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER responses_check BEFORE INSERT ON responses
    FOR EACH ROW EXECUTE FUNCTION check_response();

-- Б14: отзыв только при наличии отклика между пользователями
CREATE FUNCTION check_review() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM responses AS r
        JOIN ads AS a ON a.ad_id = r.ad_id
        WHERE (r.user_id = NEW.author_id    AND a.user_id = NEW.recipient_id)
           OR (r.user_id = NEW.recipient_id AND a.user_id = NEW.author_id)
    ) THEN
        RAISE EXCEPTION 'Б14: между пользователями % и % не было отклика',
            NEW.author_id, NEW.recipient_id;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER reviews_check BEFORE INSERT OR UPDATE OF author_id, recipient_id ON reviews
    FOR EACH ROW WHEN (NEW.author_id <> NEW.recipient_id)
    EXECUTE FUNCTION check_review();

-- Б5: рейтинг пересчитывается при каждом изменении отзывов
CREATE FUNCTION update_rating() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
BEGIN
    IF TG_OP <> 'INSERT' THEN
        UPDATE users
        SET rating = (SELECT ROUND(AVG(score), 2) FROM reviews WHERE recipient_id = OLD.recipient_id)
        WHERE user_id = OLD.recipient_id;
    END IF;
    IF TG_OP <> 'DELETE' THEN
        UPDATE users
        SET rating = (SELECT ROUND(AVG(score), 2) FROM reviews WHERE recipient_id = NEW.recipient_id)
        WHERE user_id = NEW.recipient_id;
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER reviews_rating AFTER INSERT OR UPDATE OR DELETE ON reviews
    FOR EACH ROW EXECUTE FUNCTION update_rating();

-- Б17: нельзя жаловаться на своё объявление
CREATE FUNCTION check_complaint() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM ads WHERE ad_id = NEW.ad_id AND user_id = NEW.user_id) THEN
        RAISE EXCEPTION 'Б17: нельзя жаловаться на своё объявление';
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER complaints_check BEFORE INSERT OR UPDATE OF user_id, ad_id ON complaints
    FOR EACH ROW EXECUTE FUNCTION check_complaint();

-- Б18: жалобы рассматривает и пользователей блокирует только администратор
CREATE FUNCTION check_admin() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ads, pg_temp AS $$
DECLARE
    v_admin integer := (to_jsonb(NEW) ->> TG_ARGV[0])::integer;
BEGIN
    IF v_admin IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM users WHERE user_id = v_admin AND role = 'администратор'
    ) THEN
        RAISE EXCEPTION 'Б18: пользователь % не администратор', v_admin;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER complaints_admin BEFORE INSERT OR UPDATE OF moderator_id ON complaints
    FOR EACH ROW EXECUTE FUNCTION check_admin('moderator_id');
CREATE TRIGGER bans_admin BEFORE INSERT OR UPDATE OF admin_id ON bans
    FOR EACH ROW EXECUTE FUNCTION check_admin('admin_id');

-- Роли
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ads_guest') THEN
        CREATE ROLE ads_guest NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ads_user') THEN
        CREATE ROLE ads_user NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ads_admin') THEN
        CREATE ROLE ads_admin NOLOGIN;
    END IF;
END $$;

REVOKE ALL ON SCHEMA ads FROM PUBLIC;
GRANT USAGE ON SCHEMA ads TO ads_guest, ads_user, ads_admin;

-- Гость: просмотр, имя и рейтинг продавца, регистрация
GRANT SELECT ON categories, ads, photos TO ads_guest;
GRANT SELECT (user_id, full_name, rating) ON users TO ads_guest;
GRANT INSERT (user_id, full_name, email, phone, registered_at) ON users TO ads_guest;

-- Пользователь: без чужих email и телефонов, без решений по жалобам.
-- «Только свои» записи проверяет приложение.
GRANT SELECT ON categories, ads, photos, responses, reviews TO ads_user;
GRANT SELECT (user_id, full_name, rating) ON users TO ads_user;
GRANT INSERT ON ads, photos, responses, reviews TO ads_user;
GRANT INSERT (complaint_id, user_id, ad_id, reason, comment, filed_at) ON complaints TO ads_user;
GRANT UPDATE (category_id, title, description, price, updated_at, status) ON ads TO ads_user;
GRANT UPDATE (photo_no, file_path) ON photos TO ads_user;
GRANT UPDATE (body) ON responses TO ads_user;
GRANT UPDATE (score, body) ON reviews TO ads_user;
GRANT DELETE ON photos TO ads_user;

-- Администратор: полный доступ
GRANT ALL ON ALL TABLES IN SCHEMA ads TO ads_admin;
