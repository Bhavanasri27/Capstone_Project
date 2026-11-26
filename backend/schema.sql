-- PostgreSQL schema for the Smart Apartment Assistance app.
-- The API also creates these tables automatically on first start (SQLAlchemy create_all),
-- so this file is for manual / DBA setup:
--     createdb smart_apartment
--     psql -d smart_apartment -f schema.sql
-- All timestamps are stored as UTC.

BEGIN;

CREATE TABLE IF NOT EXISTS users (
    id             SERIAL PRIMARY KEY,
    name           VARCHAR(100)  NOT NULL,
    email          VARCHAR(255)  NOT NULL UNIQUE,
    phone          VARCHAR(20)   NOT NULL,
    password_hash  VARCHAR(255)  NOT NULL,
    role           VARCHAR(20)   NOT NULL CHECK (role IN ('resident', 'provider', 'admin')),
    flat_number    VARCHAR(20),
    language       VARCHAR(5)    NOT NULL DEFAULT 'en',
    is_active      BOOLEAN       NOT NULL DEFAULT TRUE,
    fcm_token      VARCHAR(512),
    created_at     TIMESTAMP     NOT NULL DEFAULT (now() AT TIME ZONE 'utc')
);
CREATE INDEX IF NOT EXISTS ix_users_role ON users (role);

CREATE TABLE IF NOT EXISTS service_providers (
    id            SERIAL PRIMARY KEY,
    user_id       INTEGER      NOT NULL UNIQUE REFERENCES users (id) ON DELETE CASCADE,
    category      VARCHAR(30)  NOT NULL
                  CHECK (category IN ('plumbing', 'electrical', 'water_supply', 'appliance', 'general_repair')),
    description   TEXT,
    experience_years INTEGER   CHECK (experience_years IS NULL OR experience_years BETWEEN 0 AND 60),
    languages     VARCHAR(100),
    working_hours VARCHAR(100),
    is_available  BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at    TIMESTAMP    NOT NULL DEFAULT (now() AT TIME ZONE 'utc')
);
CREATE INDEX IF NOT EXISTS ix_service_providers_category ON service_providers (category);

CREATE TABLE IF NOT EXISTS provider_slots (
    id           SERIAL PRIMARY KEY,
    provider_id  INTEGER    NOT NULL REFERENCES service_providers (id) ON DELETE CASCADE,
    start_time   TIMESTAMP  NOT NULL,
    end_time     TIMESTAMP  NOT NULL,
    is_booked    BOOLEAN    NOT NULL DEFAULT FALSE,
    CHECK (end_time > start_time)
);
CREATE INDEX IF NOT EXISTS ix_provider_slots_provider_id ON provider_slots (provider_id);
CREATE INDEX IF NOT EXISTS ix_provider_slots_start_time ON provider_slots (start_time);

CREATE TABLE IF NOT EXISTS complaints (
    id                    SERIAL PRIMARY KEY,
    code                  VARCHAR(24) UNIQUE,            -- e.g. CMP-2026-00042
    resident_id           INTEGER      NOT NULL REFERENCES users (id),
    category              VARCHAR(30)  NOT NULL,
    title                 VARCHAR(120) NOT NULL,
    description           TEXT         NOT NULL,
    priority              VARCHAR(15)  NOT NULL DEFAULT 'medium'
                          CHECK (priority IN ('low', 'medium', 'high', 'emergency')),
    status                VARCHAR(20)  NOT NULL DEFAULT 'open'
                          CHECK (status IN ('open', 'assigned', 'in_progress', 'resolved', 'closed')),
    assigned_provider_id  INTEGER REFERENCES service_providers (id),
    resolution_notes      TEXT,
    created_at            TIMESTAMP    NOT NULL DEFAULT (now() AT TIME ZONE 'utc'),
    updated_at            TIMESTAMP    NOT NULL DEFAULT (now() AT TIME ZONE 'utc'),
    resolved_at           TIMESTAMP
);
CREATE INDEX IF NOT EXISTS ix_complaints_resident_id ON complaints (resident_id);
CREATE INDEX IF NOT EXISTS ix_complaints_status ON complaints (status);

CREATE TABLE IF NOT EXISTS complaint_events (
    id            SERIAL PRIMARY KEY,
    complaint_id  INTEGER     NOT NULL REFERENCES complaints (id) ON DELETE CASCADE,
    status        VARCHAR(20) NOT NULL,
    note          TEXT,
    created_at    TIMESTAMP   NOT NULL DEFAULT (now() AT TIME ZONE 'utc')
);
CREATE INDEX IF NOT EXISTS ix_complaint_events_complaint_id ON complaint_events (complaint_id);

CREATE TABLE IF NOT EXISTS bookings (
    id            SERIAL PRIMARY KEY,
    resident_id   INTEGER      NOT NULL REFERENCES users (id),
    provider_id   INTEGER      NOT NULL REFERENCES service_providers (id),
    slot_id       INTEGER REFERENCES provider_slots (id),
    complaint_id  INTEGER REFERENCES complaints (id),
    category      VARCHAR(30)  NOT NULL,
    description   TEXT         NOT NULL,
    status        VARCHAR(20)  NOT NULL DEFAULT 'pending'
                  CHECK (status IN ('pending', 'confirmed', 'in_progress', 'completed', 'rejected', 'cancelled')),
    created_at    TIMESTAMP    NOT NULL DEFAULT (now() AT TIME ZONE 'utc'),
    updated_at    TIMESTAMP    NOT NULL DEFAULT (now() AT TIME ZONE 'utc')
);
CREATE INDEX IF NOT EXISTS ix_bookings_resident_id ON bookings (resident_id);
CREATE INDEX IF NOT EXISTS ix_bookings_provider_id ON bookings (provider_id);
CREATE INDEX IF NOT EXISTS ix_bookings_status ON bookings (status);

CREATE TABLE IF NOT EXISTS notifications (
    id          SERIAL PRIMARY KEY,
    user_id     INTEGER      NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    title       VARCHAR(150) NOT NULL,
    body        TEXT         NOT NULL,
    is_read     BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at  TIMESTAMP    NOT NULL DEFAULT (now() AT TIME ZONE 'utc')
);
CREATE INDEX IF NOT EXISTS ix_notifications_user_id ON notifications (user_id);

CREATE TABLE IF NOT EXISTS chat_messages (
    id          SERIAL PRIMARY KEY,
    user_id     INTEGER     NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    role        VARCHAR(10) NOT NULL CHECK (role IN ('user', 'assistant')),
    content     TEXT        NOT NULL,
    category    VARCHAR(30),
    created_at  TIMESTAMP   NOT NULL DEFAULT (now() AT TIME ZONE 'utc')
);
CREATE INDEX IF NOT EXISTS ix_chat_messages_user_id ON chat_messages (user_id);

CREATE TABLE IF NOT EXISTS apartment_info (
    id           SERIAL PRIMARY KEY,
    name         VARCHAR(150) NOT NULL,
    tagline      VARCHAR(200),
    address      TEXT,
    owner_name   VARCHAR(100) NOT NULL,
    owner_phone  VARCHAR(20)  NOT NULL,
    owner_email  VARCHAR(255)
);

CREATE TABLE IF NOT EXISTS emergency_contacts (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    phone       VARCHAR(20)  NOT NULL,
    kind        VARCHAR(20)  NOT NULL DEFAULT 'other',
    sort_order  INTEGER      NOT NULL DEFAULT 0
);

COMMIT;

-- Upgrading an existing database (tables created before provider profiles were added):
--   ALTER TABLE service_providers ADD COLUMN IF NOT EXISTS experience_years INTEGER;
--   ALTER TABLE service_providers ADD COLUMN IF NOT EXISTS languages VARCHAR(100);
--   ALTER TABLE service_providers ADD COLUMN IF NOT EXISTS working_hours VARCHAR(100);

-- Note: complaints.updated_at / bookings.updated_at are maintained by the application layer.
-- The first admin user and default emergency numbers are created by the API on startup
-- (or with:  python -m app.seed).
