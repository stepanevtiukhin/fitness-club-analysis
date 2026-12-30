-- Вымышленные данные, чтобы проверить схему и запросы.
-- В данных специально есть нарушения целей: иначе запросы показывали бы только 100 %.

SET search_path TO fitness_club;

INSERT INTO staff (full_name, role) VALUES
    ('Менеджер 1', 'sales_manager'), ('Менеджер 2', 'sales_manager'),
    ('Тренер 1', 'trainer'), ('Финансовый менеджер', 'finance_manager'),
    ('Администратор 1', 'receptionist');

INSERT INTO plan (name, duration_months, price, access_from, access_to, has_pool) VALUES
    ('Годовой', 12, 42000, '07:00', '23:00', true),
    ('Полугодовой', 6, 27000, '07:00', '23:00', false),
    ('Годовой дневной', 12, 30000, '07:00', '17:00', false);

INSERT INTO client (full_name, birth_date, phone, email, pd_consent_at) VALUES
    ('Клиент А', '1990-04-12', '+79000000001', 'a@example.com', '2026-10-04 19:05'),
    ('Клиент Б', '1985-09-30', '+79000000002', 'b@example.com', '2026-10-03 13:50'),
    ('Клиент В', '1998-01-22', '+79000000003', NULL,            '2026-10-06 18:10'),
    ('Клиент Г', '1979-07-05', '+79000000004', 'g@example.com', '2026-10-14 11:30');

INSERT INTO lead (client_id, manager_id, contact_name, phone, pd_consent_at, channel, status,
                  lost_reason, created_at, accepted_at, next_contact_at) VALUES
    (1, 1, 'Клиент А', '+79000000001', '2026-10-01 20:15', 'site',      'won',  NULL, '2026-10-01 20:15', '2026-10-01 20:31', NULL),
    (2, 1, 'Клиент Б', '+79000000002', '2026-10-02 12:00', 'messenger', 'won',  NULL, '2026-10-02 12:00', '2026-10-02 12:10', NULL),
    (3, 2, 'Клиент В', '+79000000003', NULL,               'phone',     'won',  NULL, '2026-10-05 18:00', '2026-10-05 18:00', NULL),
    (4, 2, 'Клиент Г', '+79000000004', '2026-10-12 09:05', 'site',      'won',  NULL, '2026-10-12 09:05', '2026-10-12 10:02', NULL),
    (NULL, 1, 'Гость 5', '+79000000005', '2026-10-14 13:20', 'site',      'lost', 'Высокая цена', '2026-10-14 13:20', '2026-10-14 13:41', NULL),
    (NULL, 2, 'Гость 6', '+79000000006', '2026-11-03 16:00', 'messenger', 'postponed', NULL, '2026-11-03 16:00', '2026-11-03 16:12', '2026-11-06 12:00'),
    (NULL, 1, 'Гость 7', '+79000000007', '2026-11-20 19:40', 'site',      'in_progress', NULL, '2026-11-20 19:40', '2026-11-20 19:55', NULL),
    (NULL, 2, 'Гость 8', '+79000000008', '2026-11-21 11:00', 'site',      'in_progress', NULL, '2026-11-21 11:00', '2026-11-21 11:24', NULL);

INSERT INTO needs_profile (lead_id, goal, preferred_time, needs_pool, budget,
                           contraindications, health_consent_at, saved_at) VALUES
    (1, 'Снизить вес',            'evening', false, 45000, NULL, NULL, '2026-10-02 19:35'),
    (2, 'Поддерживать форму',     'evening', false, 30000, NULL, NULL, '2026-10-03 13:30'),
    (3, 'Набрать мышечную массу', 'day',     false, 30000, 'Ограничение осевой нагрузки', '2026-10-06 17:45', '2026-10-06 17:50'),
    (4, 'Плавание',               'morning', true,  50000, NULL, NULL, '2026-10-13 09:40'),
    (6, 'Плавание',               'evening', true,  35000, NULL, NULL, '2026-11-04 18:30');

INSERT INTO contract (number, lead_id, client_id, plan_id, price, payment_type, status,
                      created_at, signed_at, corrected_at) VALUES
    ('Д-001', 1, 1, 1, 42000, 'installment', 'signed', '2026-10-04 19:12', '2026-10-04 19:20', NULL),
    ('Д-002', 2, 2, 2, 27000, 'full',        'signed', '2026-10-03 13:58', '2026-10-03 14:03', NULL),
    ('Д-003', 3, 3, 3, 30000, 'installment', 'signed', '2026-10-06 18:20', '2026-10-06 18:29', NULL),
    ('Д-004', 4, 4, 1, 42000, 'full',        'signed', '2026-10-14 11:40', '2026-10-14 11:52', '2026-10-15 10:00');

INSERT INTO signature_code (contract_id, code_hash, expires_at, attempts, confirmed_at) VALUES
    (1, 'hash-1', '2026-10-04 19:25', 1, '2026-10-04 19:20'),
    (2, 'hash-2', '2026-10-03 14:07', 1, '2026-10-03 14:03'),
    (3, 'hash-3', '2026-10-06 18:33', 2, '2026-10-06 18:29'),
    (4, 'hash-4', '2026-10-14 11:56', 1, '2026-10-14 11:52');

-- Рассрочка: 6 равных взносов, первый в день договора.
-- Если сумма не делится поровну, остаток входит в первый взнос.
INSERT INTO installment (contract_id, number, due_date, amount)
SELECT c.id, n, (c.signed_at::date + make_interval(months => n - 1))::date,
       c.price / 6 + CASE WHEN n = 1 THEN c.price % 6 ELSE 0 END
FROM contract AS c CROSS JOIN generate_series(1, 6) AS n
WHERE c.payment_type = 'installment'
ORDER BY c.id, n;

-- Полная оплата: один взнос
INSERT INTO installment (contract_id, number, due_date, amount)
SELECT id, 1, signed_at::date, price
FROM contract
WHERE payment_type = 'full'
ORDER BY id;

INSERT INTO payment (installment_id, amount, status, bank_reference, idempotency_key, created_at, confirmed_at)
SELECT i.id, i.amount, p.status, p.ref, 'key-' || p.ref, p.created_at::timestamp, p.confirmed_at::timestamp
FROM (VALUES
    ('Д-001', 1, 'confirmed', 'bank-101', '2026-10-04 19:22', '2026-10-04 19:23'),
    ('Д-001', 2, 'declined',  'bank-102', '2026-11-04 12:00', NULL),
    ('Д-001', 2, 'confirmed', 'bank-103', '2026-11-05 09:30', '2026-11-05 09:31'),
    ('Д-002', 1, 'confirmed', 'bank-104', '2026-10-03 14:05', '2026-10-03 14:06'),
    ('Д-003', 1, 'confirmed', 'bank-105', '2026-10-06 18:31', '2026-10-06 18:33'),
    ('Д-004', 1, 'confirmed', 'bank-106', '2026-10-14 11:55', '2026-10-14 11:56')
) AS p (contract_number, installment_number, status, ref, created_at, confirmed_at)
JOIN contract AS c ON c.number = p.contract_number
JOIN installment AS i ON i.contract_id = c.id AND i.number = p.installment_number;

-- У второго и четвёртого абонементов дата окончания уже сдвинута на срок заморозки
INSERT INTO membership (contract_id, status, start_date, end_date, activated_at, access_ready_at) VALUES
    (1, 'active',  '2026-10-04', '2027-10-04', '2026-10-04 19:24', '2026-10-04 19:27'),
    (2, 'active',  '2026-10-03', '2027-04-13', '2026-10-03 14:07', '2026-10-03 14:09'),
    (3, 'blocked', '2026-10-06', '2027-10-06', '2026-10-06 18:34', '2026-10-06 18:43'),
    (4, 'frozen',  '2026-10-14', '2027-11-13', '2026-10-14 11:57', '2026-10-14 12:01');

INSERT INTO membership_freeze (membership_id, date_from, date_to, requested_at, processed_at) VALUES
    (2, '2026-10-20', '2026-10-30', '2026-10-18 15:00', '2026-10-20 09:00'),
    (4, '2026-11-10', '2026-12-10', '2026-11-08 10:00', '2026-11-08 10:20');

INSERT INTO wristband (uid, client_id, bound_at) VALUES
    ('WB-1001', 1, '2026-10-04 19:26'), ('WB-1002', 2, '2026-10-03 14:08'),
    ('WB-1003', 3, '2026-10-06 18:41'), ('WB-1004', 4, '2026-10-14 12:00'),
    ('WB-1005', NULL, NULL);

INSERT INTO intro_training (client_id, trainer_id, starts_at, status) VALUES
    (1, 3, '2026-10-10 10:00', 'done'), (2, 3, '2026-10-05 18:00', 'done'),
    (3, 3, '2026-10-08 12:00', 'done');
