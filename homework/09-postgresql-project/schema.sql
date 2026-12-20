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
    UNIQUE (parent_id, name)                                                    -- Б9
);

-- Объявления
CREATE TABLE ads (
    ad_id        integer PRIMARY KEY,
    user_id      integer NOT NULL REFERENCES users(user_id),
    category_id  integer NOT NULL REFERENCES categories(category_id),           -- Б6
    title        text NOT NULL CHECK (title <> ''),                             -- Б7
    description  text NOT NULL,
    price        numeric(12,2) CHECK (price >= 0),                              -- Б7, NULL = договорная
    published_at timestamp NOT NULL,
    updated_at   timestamp,
    status       text NOT NULL DEFAULT 'активно' CHECK (status IN ('активно', 'снято', 'заблокировано')),
    CHECK (updated_at >= published_at)
);

-- Фото (слабая сущность)
CREATE TABLE photos (
    ad_id     integer NOT NULL REFERENCES ads(ad_id),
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

GRANT SELECT ON categories, ads, photos TO ads_guest;
GRANT SELECT ON ALL TABLES IN SCHEMA ads TO ads_user;
GRANT INSERT, UPDATE ON ads, photos, responses, reviews, complaints TO ads_user;
GRANT ALL ON ALL TABLES IN SCHEMA ads TO ads_admin;
