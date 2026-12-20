-- Основы проектирования баз данных · Проект PostgreSQL
-- Тема №7. Платформа объявлений — схема БД
-- Выполнил: Абдуллаев Билол
-- Основа: этап 1 (требования, бизнес-правила Б1–Б19) и этап 2 (ER-модель, 8 сущностей)
-- PostgreSQL 15+ (используется UNIQUE NULLS NOT DISTINCT)

DROP TABLE IF EXISTS bans, complaints, reviews, responses, photos, ads, categories, users CASCADE;

-- =====================================================================
-- 1. Таблицы
-- =====================================================================

-- Пользователь (обычные пользователи и администраторы, различаются ролью)
CREATE TABLE users (
    user_id       integer      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name     varchar(100) NOT NULL CHECK (length(trim(full_name)) > 0),
    email         varchar(255) NOT NULL CHECK (email LIKE '%_@_%'),
    phone         varchar(20),
    rating        numeric(3, 2),                              -- производный (Б5)
    status        varchar(20)  NOT NULL DEFAULT 'активен',
    role          varchar(20)  NOT NULL DEFAULT 'пользователь',
    registered_at timestamp    NOT NULL DEFAULT now(),
    CONSTRAINT users_rating_chk CHECK (rating IS NULL OR rating BETWEEN 1 AND 5),       -- Б5
    CONSTRAINT users_status_chk CHECK (status IN ('активен', 'заблокирован')),
    CONSTRAINT users_role_chk   CHECK (role IN ('пользователь', 'администратор'))
);
CREATE UNIQUE INDEX users_email_uq ON users (lower(email));                             -- Б8

-- Категория (дерево через рекурсивную ссылку на родителя)
CREATE TABLE categories (
    category_id integer     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        varchar(100) NOT NULL CHECK (length(trim(name)) > 0),
    parent_id   integer     REFERENCES categories (category_id) ON DELETE RESTRICT,    -- Б6
    level       smallint    NOT NULL DEFAULT 1 CHECK (level >= 1),                     -- производный
    CONSTRAINT categories_not_self_chk CHECK (parent_id <> category_id),               -- Б15
    CONSTRAINT categories_name_uq UNIQUE NULLS NOT DISTINCT (parent_id, name)          -- Б9
);

-- Объявление
CREATE TABLE ads (
    ad_id        integer       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id      integer       NOT NULL REFERENCES users (user_id) ON DELETE RESTRICT,
    category_id  integer       NOT NULL REFERENCES categories (category_id) ON DELETE RESTRICT, -- Б6
    title        varchar(150)  NOT NULL,
    description  text          NOT NULL,
    price        numeric(12, 2),                              -- NULL = цена договорная
    published_at timestamp     NOT NULL DEFAULT now(),
    updated_at   timestamp,
    status       varchar(20)   NOT NULL DEFAULT 'активно',
    CONSTRAINT ads_title_chk   CHECK (length(trim(title)) > 0),                         -- Б7
    CONSTRAINT ads_price_chk   CHECK (price IS NULL OR price >= 0),                     -- Б7
    CONSTRAINT ads_status_chk  CHECK (status IN ('активно', 'снято', 'заблокировано')),
    CONSTRAINT ads_updated_chk CHECK (updated_at IS NULL OR updated_at >= published_at)
);

-- Фото (слабая сущность: составной ключ = объявление + номер)
CREATE TABLE photos (
    ad_id     integer      NOT NULL REFERENCES ads (ad_id) ON DELETE CASCADE,
    photo_no  smallint     NOT NULL CHECK (photo_no BETWEEN 1 AND 10),                 -- Б16
    file_path varchar(255) NOT NULL UNIQUE,
    PRIMARY KEY (ad_id, photo_no)                                                       -- Б16
);

-- Отклик (M:N Пользователь — Объявление)
CREATE TABLE responses (
    response_id  integer   GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id      integer   NOT NULL REFERENCES users (user_id) ON DELETE RESTRICT,
    ad_id        integer   NOT NULL REFERENCES ads (ad_id) ON DELETE CASCADE,
    body         text      NOT NULL CHECK (length(trim(body)) > 0),
    responded_at timestamp NOT NULL DEFAULT now(),
    CONSTRAINT responses_user_ad_uq UNIQUE (user_id, ad_id)                             -- Б12
);

-- Отзыв (рекурсивная M:N Пользователь — Пользователь)
CREATE TABLE reviews (
    review_id    integer   GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    author_id    integer   NOT NULL REFERENCES users (user_id) ON DELETE RESTRICT,
    recipient_id integer   NOT NULL REFERENCES users (user_id) ON DELETE RESTRICT,
    score        smallint  NOT NULL CHECK (score BETWEEN 1 AND 5),                      -- Б4
    body         text,
    created_at   timestamp NOT NULL DEFAULT now(),
    CONSTRAINT reviews_not_self_chk CHECK (author_id <> recipient_id),                  -- Б2
    CONSTRAINT reviews_pair_uq UNIQUE (author_id, recipient_id)                         -- Б3
);

-- Жалоба (M:N Пользователь — Объявление + модератор)
CREATE TABLE complaints (
    complaint_id integer     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id      integer     NOT NULL REFERENCES users (user_id) ON DELETE RESTRICT,
    ad_id        integer     NOT NULL REFERENCES ads (ad_id) ON DELETE CASCADE,
    reason       varchar(30) NOT NULL,
    comment      text,
    filed_at     timestamp   NOT NULL DEFAULT now(),
    status       varchar(20) NOT NULL DEFAULT 'новая',
    reviewed_at  timestamp,
    moderator_id integer     REFERENCES users (user_id) ON DELETE RESTRICT,
    CONSTRAINT complaints_reason_chk CHECK (reason IN ('спам', 'мошенничество', 'запрещённый товар', 'другое')),
    CONSTRAINT complaints_status_chk CHECK (status IN ('новая', 'принята', 'отклонена')),
    CONSTRAINT complaints_reviewed_chk CHECK (                                          -- Б19
        status = 'новая' OR (moderator_id IS NOT NULL AND reviewed_at IS NOT NULL)),
    CONSTRAINT complaints_dates_chk CHECK (reviewed_at IS NULL OR reviewed_at >= filed_at),
    CONSTRAINT complaints_user_ad_uq UNIQUE (user_id, ad_id)                            -- Б17
);

-- Блокировка (история; рекурсивная M:N Пользователь — Пользователь)
CREATE TABLE bans (
    ban_id     integer   GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id    integer   NOT NULL REFERENCES users (user_id) ON DELETE RESTRICT,       -- нарушитель
    admin_id   integer   NOT NULL REFERENCES users (user_id) ON DELETE RESTRICT,       -- администратор
    reason     text      NOT NULL CHECK (length(trim(reason)) > 0),
    started_at timestamp NOT NULL DEFAULT now(),
    ended_at   timestamp,                                     -- NULL = бессрочно / до снятия
    CONSTRAINT bans_not_self_chk CHECK (user_id <> admin_id),                           -- Б18
    CONSTRAINT bans_dates_chk    CHECK (ended_at IS NULL OR ended_at > started_at)      -- Б19
);

-- =====================================================================
-- 2. Индексы (внешние ключи и поля поиска — этап 1, разделы 6 и 8)
-- =====================================================================
CREATE INDEX categories_parent_idx   ON categories (parent_id);
CREATE INDEX ads_user_idx            ON ads (user_id);
CREATE INDEX ads_search_idx          ON ads (category_id, status, published_at);  -- П1
CREATE INDEX ads_price_idx           ON ads (price);
CREATE INDEX responses_ad_idx        ON responses (ad_id);
CREATE INDEX reviews_recipient_idx   ON reviews (recipient_id);                    -- П4
CREATE INDEX complaints_ad_idx       ON complaints (ad_id);
CREATE INDEX complaints_status_idx   ON complaints (status);
CREATE INDEX bans_user_idx           ON bans (user_id);

-- =====================================================================
-- 3. Триггеры (правила, затрагивающие несколько таблиц)
-- =====================================================================

-- Вспомогательная проверка: пользователь не заблокирован (Б11)
CREATE FUNCTION check_user_active(p_user_id integer) RETURNS void AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM users WHERE user_id = p_user_id AND status = 'заблокирован') THEN
        RAISE EXCEPTION 'Б11: пользователь % заблокирован', p_user_id;
    END IF;
END;
$$ LANGUAGE plpgsql;

-- Вспомогательная проверка: пользователь — администратор (Б18)
CREATE FUNCTION check_user_admin(p_user_id integer) RETURNS void AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM users WHERE user_id = p_user_id AND role = 'администратор') THEN
        RAISE EXCEPTION 'Б18: пользователь % не администратор', p_user_id;
    END IF;
END;
$$ LANGUAGE plpgsql;

-- 3.1 Категория: уровень, запрет циклов, родитель без объявлений (Б15)
CREATE FUNCTION categories_before_save() RETURNS trigger AS $$
BEGIN
    IF NEW.parent_id IS NULL THEN
        NEW.level := 1;
    ELSE
        IF TG_OP = 'UPDATE' AND EXISTS (
            WITH RECURSIVE ancestors AS (
                SELECT category_id, parent_id FROM categories WHERE category_id = NEW.parent_id
                UNION ALL
                SELECT c.category_id, c.parent_id
                FROM categories AS c
                JOIN ancestors AS a ON c.category_id = a.parent_id
            )
            SELECT 1 FROM ancestors WHERE category_id = NEW.category_id
        ) THEN
            RAISE EXCEPTION 'Б15: перенос категории % создаёт цикл', NEW.category_id;
        END IF;

        IF EXISTS (SELECT 1 FROM ads WHERE category_id = NEW.parent_id) THEN
            RAISE EXCEPTION 'Б15: в категории % есть объявления, подкатегорию добавить нельзя', NEW.parent_id;
        END IF;

        SELECT level + 1 INTO NEW.level FROM categories WHERE category_id = NEW.parent_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER categories_before_save
BEFORE INSERT OR UPDATE OF parent_id ON categories
FOR EACH ROW EXECUTE FUNCTION categories_before_save();

-- При переносе категории пересчитать уровень у её подкатегорий
CREATE FUNCTION categories_after_move() RETURNS trigger AS $$
BEGIN
    UPDATE categories SET parent_id = parent_id WHERE parent_id = NEW.category_id;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER categories_after_move
AFTER UPDATE OF parent_id ON categories
FOR EACH ROW WHEN (OLD.parent_id IS DISTINCT FROM NEW.parent_id)
EXECUTE FUNCTION categories_after_move();

-- 3.2 Объявление: автор не заблокирован (Б11), категория конечная (Б15),
--     заблокированное не редактируется, дата изменения
CREATE FUNCTION ads_before_save() RETURNS trigger AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        PERFORM check_user_active(NEW.user_id);
    END IF;

    IF TG_OP = 'INSERT' OR NEW.category_id <> OLD.category_id THEN
        IF EXISTS (SELECT 1 FROM categories WHERE parent_id = NEW.category_id) THEN
            RAISE EXCEPTION 'Б15: категория % не конечная', NEW.category_id;
        END IF;
    END IF;

    IF TG_OP = 'UPDATE' AND (NEW.title, NEW.description, NEW.price, NEW.category_id)
                 IS DISTINCT FROM (OLD.title, OLD.description, OLD.price, OLD.category_id) THEN
        IF OLD.status = 'заблокировано' THEN
            RAISE EXCEPTION 'Объявление % заблокировано, редактирование запрещено', OLD.ad_id;
        END IF;
        NEW.updated_at := now();
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER ads_before_save
BEFORE INSERT OR UPDATE ON ads
FOR EACH ROW EXECUTE FUNCTION ads_before_save();

-- 3.3 Отклик: не на своё (Б1), не раньше публикации (Б10),
--     автор не заблокирован (Б11), объявление активно (Б13)
CREATE FUNCTION responses_before_insert() RETURNS trigger AS $$
DECLARE
    v_ad ads%ROWTYPE;
BEGIN
    SELECT * INTO v_ad FROM ads WHERE ad_id = NEW.ad_id;

    IF v_ad.user_id = NEW.user_id THEN
        RAISE EXCEPTION 'Б1: нельзя откликнуться на своё объявление';
    END IF;
    IF NEW.responded_at < v_ad.published_at THEN
        RAISE EXCEPTION 'Б10: дата отклика раньше даты публикации объявления';
    END IF;
    PERFORM check_user_active(NEW.user_id);
    IF v_ad.status <> 'активно' THEN
        RAISE EXCEPTION 'Б13: объявление % не активно', NEW.ad_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER responses_before_insert
BEFORE INSERT ON responses
FOR EACH ROW EXECUTE FUNCTION responses_before_insert();

-- 3.4 Отзыв: автор не заблокирован (Б11), между пользователями был отклик (Б14)
CREATE FUNCTION reviews_before_save() RETURNS trigger AS $$
BEGIN
    IF NEW.author_id = NEW.recipient_id THEN
        RETURN NEW;                       -- отзыв себе отклонит CHECK reviews_not_self_chk (Б2)
    END IF;

    IF TG_OP = 'INSERT' THEN
        PERFORM check_user_active(NEW.author_id);
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM responses AS r
        JOIN ads AS a ON a.ad_id = r.ad_id
        WHERE (r.user_id = NEW.author_id AND a.user_id = NEW.recipient_id)
           OR (r.user_id = NEW.recipient_id AND a.user_id = NEW.author_id)
    ) THEN
        RAISE EXCEPTION 'Б14: между пользователями % и % не было отклика',
                        NEW.author_id, NEW.recipient_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER reviews_before_save
BEFORE INSERT OR UPDATE OF author_id, recipient_id ON reviews
FOR EACH ROW EXECUTE FUNCTION reviews_before_save();

-- 3.5 Пересчёт рейтинга получателя (Б5)
CREATE FUNCTION recalc_rating(p_user_id integer) RETURNS void AS $$
BEGIN
    UPDATE users
    SET rating = (SELECT round(avg(score), 2) FROM reviews WHERE recipient_id = p_user_id)
    WHERE user_id = p_user_id;
END;
$$ LANGUAGE plpgsql;

CREATE FUNCTION reviews_after_change() RETURNS trigger AS $$
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM recalc_rating(NEW.recipient_id);
    END IF;
    IF TG_OP = 'DELETE' OR (TG_OP = 'UPDATE' AND OLD.recipient_id <> NEW.recipient_id) THEN
        PERFORM recalc_rating(OLD.recipient_id);
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER reviews_after_change
AFTER INSERT OR UPDATE OR DELETE ON reviews
FOR EACH ROW EXECUTE FUNCTION reviews_after_change();

-- 3.6 Жалоба: не на своё объявление (Б17), автор не заблокирован (Б11),
--     рассматривает только администратор (Б18), решение только по новой жалобе
CREATE FUNCTION complaints_before_save() RETURNS trigger AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF EXISTS (SELECT 1 FROM ads WHERE ad_id = NEW.ad_id AND user_id = NEW.user_id) THEN
            RAISE EXCEPTION 'Б17: нельзя пожаловаться на своё объявление';
        END IF;
        PERFORM check_user_active(NEW.user_id);
    END IF;

    IF TG_OP = 'UPDATE' AND OLD.status <> 'новая' AND NEW.status IS DISTINCT FROM OLD.status THEN
        RAISE EXCEPTION 'Жалоба % уже рассмотрена', OLD.complaint_id;
    END IF;

    IF NEW.moderator_id IS NOT NULL THEN
        PERFORM check_user_admin(NEW.moderator_id);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER complaints_before_save
BEFORE INSERT OR UPDATE ON complaints
FOR EACH ROW EXECUTE FUNCTION complaints_before_save();

-- Принятая жалоба блокирует объявление (процесс 9)
CREATE FUNCTION complaints_after_accept() RETURNS trigger AS $$
BEGIN
    UPDATE ads SET status = 'заблокировано' WHERE ad_id = NEW.ad_id;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER complaints_after_accept
AFTER INSERT OR UPDATE OF status ON complaints
FOR EACH ROW WHEN (NEW.status = 'принята')
EXECUTE FUNCTION complaints_after_accept();

-- 3.7 Блокировка: накладывает только администратор (Б18)
CREATE FUNCTION bans_before_save() RETURNS trigger AS $$
BEGIN
    PERFORM check_user_admin(NEW.admin_id);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER bans_before_save
BEFORE INSERT OR UPDATE OF admin_id ON bans
FOR EACH ROW EXECUTE FUNCTION bans_before_save();

-- Статус пользователя = есть ли у него действующая блокировка (процесс 10)
CREATE FUNCTION sync_user_status(p_user_id integer) RETURNS void AS $$
BEGIN
    UPDATE users
    SET status = CASE
            WHEN EXISTS (SELECT 1 FROM bans
                         WHERE user_id = p_user_id
                           AND (ended_at IS NULL OR ended_at > now()))
            THEN 'заблокирован' ELSE 'активен' END
    WHERE user_id = p_user_id;
END;
$$ LANGUAGE plpgsql;

CREATE FUNCTION bans_after_change() RETURNS trigger AS $$
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM sync_user_status(NEW.user_id);
    END IF;
    IF TG_OP = 'DELETE' OR (TG_OP = 'UPDATE' AND OLD.user_id <> NEW.user_id) THEN
        PERFORM sync_user_status(OLD.user_id);
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER bans_after_change
AFTER INSERT OR UPDATE OR DELETE ON bans
FOR EACH ROW EXECUTE FUNCTION bans_after_change();
