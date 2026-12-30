-- Продажа абонемента в фитнес-клубе: схема базы данных, PostgreSQL
-- Описание таблиц и правил: docs/03-data-model.md
-- Суммы в рублях, время московское.

CREATE SCHEMA fitness_club;
SET search_path TO fitness_club;

-- ===== Люди =====
CREATE TABLE staff (
    id        integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name text NOT NULL,
    role      text NOT NULL CHECK (role IN
              ('sales_manager', 'receptionist', 'trainer', 'finance_manager'))
);

CREATE TABLE client (
    id            integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name     text NOT NULL,
    birth_date    date NOT NULL,
    phone         text NOT NULL UNIQUE,        -- по телефону ищем дубли
    email         text,
    photo_url     text,
    pd_consent_at     timestamp NOT NULL,      -- согласие на обработку персональных данных
    ads_consent_at    timestamp,               -- разрешил звонить с предложениями; пусто – не звоним
    intro_declined_at timestamp                -- отказался от вводной тренировки, больше не предлагаем
);

-- ===== Заявка и подбор абонемента =====
CREATE TABLE lead (
    id              integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    client_id       integer REFERENCES client (id),   -- пусто, пока клиент не заполнил анкету
    manager_id      integer REFERENCES staff (id),
    contact_name    text NOT NULL,
    phone           text NOT NULL,
    pd_consent_at   timestamp,                        -- согласие, данное вместе с заявкой
    channel         text NOT NULL CHECK (channel IN ('site', 'messenger', 'phone')),
    status          text NOT NULL DEFAULT 'new' CHECK (status IN
                    ('new', 'in_progress', 'postponed', 'won', 'lost')),
    lost_reason     text,
    created_at      timestamp NOT NULL,
    accepted_at     timestamp,                        -- менеджер взял заявку в работу
    next_contact_at timestamp,                        -- когда перезвонить
    CHECK (accepted_at >= created_at),
    CHECK (channel = 'phone' OR pd_consent_at IS NOT NULL),
    CHECK (status <> 'lost' OR lost_reason IS NOT NULL),
    UNIQUE (id, client_id)                            -- нужно для внешнего ключа из contract
);

CREATE TABLE needs_profile (
    lead_id           integer PRIMARY KEY REFERENCES lead (id),
    goal              text NOT NULL,
    preferred_time    text NOT NULL CHECK (preferred_time IN ('morning', 'day', 'evening')),
    needs_pool        boolean NOT NULL DEFAULT false,
    budget            integer CHECK (budget > 0),     -- на весь срок абонемента
    contraindications text,                           -- данные о здоровье, доступ ограничен
    health_consent_at timestamp,                      -- отдельное согласие на эти данные
    saved_at          timestamp NOT NULL,
    CHECK (contraindications IS NULL OR health_consent_at IS NOT NULL)
);

CREATE TABLE plan (
    id              integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name            text NOT NULL UNIQUE,
    duration_months smallint NOT NULL CHECK (duration_months > 0),
    price           integer NOT NULL CHECK (price > 0),
    access_from     time NOT NULL,
    access_to       time NOT NULL,
    has_pool        boolean NOT NULL
);

-- ===== Договор и подпись =====
CREATE TABLE contract (
    id           integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    number       text NOT NULL UNIQUE,
    lead_id      integer NOT NULL UNIQUE,
    client_id    integer NOT NULL REFERENCES client (id),
    plan_id      integer NOT NULL REFERENCES plan (id),
    price        integer NOT NULL CHECK (price > 0),  -- цена на дату договора
    payment_type text NOT NULL CHECK (payment_type IN ('full', 'installment')),
    status       text NOT NULL DEFAULT 'draft' CHECK (status IN
                 ('draft', 'on_review', 'rejected', 'agreed', 'signed')),
    created_at   timestamp NOT NULL,
    signed_at    timestamp,
    corrected_at timestamp,                           -- исправляли ли после подписания
    rejection_comment text,                           -- замечания, если клиент не согласен
    CHECK ((status = 'signed') = (signed_at IS NOT NULL)),
    CHECK (status <> 'rejected' OR rejection_comment IS NOT NULL),
    FOREIGN KEY (lead_id, client_id) REFERENCES lead (id, client_id)  -- клиент тот же, что в заявке
);

CREATE TABLE signature_code (
    id           integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    contract_id  integer NOT NULL REFERENCES contract (id),
    code_hash    text NOT NULL,                       -- сам код не храним
    expires_at   timestamp NOT NULL,
    attempts     smallint NOT NULL DEFAULT 0 CHECK (attempts BETWEEN 0 AND 3),
    confirmed_at timestamp
);

-- ===== Оплата =====
CREATE TABLE installment (
    id          integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    contract_id integer NOT NULL REFERENCES contract (id),
    number      smallint NOT NULL CHECK (number > 0),
    due_date    date NOT NULL,
    amount      integer NOT NULL CHECK (amount > 0),
    UNIQUE (contract_id, number)
);

CREATE TABLE payment (
    id              integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    installment_id  integer NOT NULL REFERENCES installment (id),
    amount          integer NOT NULL CHECK (amount > 0),
    status          text NOT NULL DEFAULT 'pending' CHECK (status IN
                    ('pending', 'confirmed', 'declined')),
    bank_reference  text UNIQUE,
    idempotency_key text NOT NULL UNIQUE,             -- повтор запроса не создаёт второй платёж
    created_at      timestamp NOT NULL,
    confirmed_at    timestamp,
    CHECK ((status = 'confirmed') = (confirmed_at IS NOT NULL))
);

-- У взноса может быть много неудачных попыток, но только один платёж в работе или подтверждённый
CREATE UNIQUE INDEX one_active_payment
    ON payment (installment_id) WHERE status IN ('pending', 'confirmed');

-- ===== Абонемент и доступ =====
CREATE TABLE membership (
    id              integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    contract_id     integer NOT NULL UNIQUE REFERENCES contract (id),
    status          text NOT NULL DEFAULT 'issued' CHECK (status IN
                    ('issued', 'active', 'frozen', 'blocked', 'terminated')),
    start_date      date NOT NULL,
    end_date        date NOT NULL,
    activated_at    timestamp,
    access_ready_at timestamp,                        -- турникет принимает браслет
    CHECK (end_date > start_date)
);

CREATE TABLE membership_freeze (
    id            integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    membership_id integer NOT NULL REFERENCES membership (id),
    date_from     date NOT NULL,
    date_to       date NOT NULL,
    requested_at  timestamp NOT NULL,
    processed_at  timestamp,
    CHECK (date_to > date_from)
);

CREATE TABLE wristband (
    uid       text PRIMARY KEY,
    client_id integer UNIQUE REFERENCES client (id),  -- у клиента один браслет
    bound_at  timestamp
);

CREATE TABLE intro_training (
    id         integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    client_id  integer NOT NULL UNIQUE REFERENCES client (id),
    trainer_id integer NOT NULL REFERENCES staff (id),
    starts_at  timestamp NOT NULL,
    status     text NOT NULL DEFAULT 'booked' CHECK (status IN ('booked', 'done', 'cancelled'))
);
