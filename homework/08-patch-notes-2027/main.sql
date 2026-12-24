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
