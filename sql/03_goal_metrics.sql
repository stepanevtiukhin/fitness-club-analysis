-- По одному запросу на каждую цель проекта.
-- Дата отчёта в примерах: 1 декабря 2026 года.

SET search_path TO fitness_club;

-- Ц1. Доля заявок, взятых в работу за 30 минут (цель: не менее 95 %)
SELECT COUNT(*) AS leads,
       COUNT(*) FILTER (WHERE accepted_at <= created_at + INTERVAL '30 minutes') AS in_time,
       ROUND(100.0 * COUNT(*) FILTER (WHERE accepted_at <= created_at + INTERVAL '30 minutes')
             / COUNT(*), 1) AS percent
FROM lead;

-- Ц2. Доля договоров без исправлений после подписания (цель: не менее 98 %)
SELECT COUNT(*) AS contracts,
       COUNT(*) FILTER (WHERE corrected_at IS NULL) AS without_corrections,
       ROUND(100.0 * COUNT(*) FILTER (WHERE corrected_at IS NULL) / COUNT(*), 1) AS percent
FROM contract
WHERE status = 'signed';

-- Ц3. Взносы, просроченные больше чем на 7 дней: доступ должен быть заблокирован
SELECT cl.full_name,
       c.number AS contract,
       i.due_date,
       DATE '2026-12-01' - i.due_date AS days_overdue,
       i.amount,
       m.status AS membership_status
FROM installment AS i
JOIN contract AS c ON c.id = i.contract_id
JOIN client AS cl ON cl.id = c.client_id
JOIN membership AS m ON m.contract_id = c.id
WHERE DATE '2026-12-01' - i.due_date > 7
  AND NOT EXISTS (
      SELECT 1
      FROM payment AS p
      WHERE p.installment_id = i.id AND p.status = 'confirmed'
  )
ORDER BY days_overdue DESC;

-- Ц4. Доступ готов не позже чем через 5 минут после активации
SELECT c.number AS contract,
       m.access_ready_at - m.activated_at AS setup_time,
       m.access_ready_at <= m.activated_at + INTERVAL '5 minutes' AS in_time
FROM membership AS m
JOIN contract AS c ON c.id = m.contract_id
ORDER BY setup_time DESC;

-- Ц5. Новые клиенты без вводной тренировки, которые от неё не отказывались (цель: таких нет)
SELECT cl.full_name, c.number AS contract, c.signed_at
FROM contract AS c
JOIN client AS cl ON cl.id = c.client_id
LEFT JOIN intro_training AS t ON t.client_id = cl.id
WHERE c.status = 'signed' AND t.id IS NULL AND cl.intro_declined_at IS NULL;

-- Ц6. Доля заявок на заморозку, обработанных за сутки (цель: не менее 95 %).
-- Упрощение: считаем 24 часа, а не рабочий день.
SELECT COUNT(*) AS requests,
       COUNT(*) FILTER (WHERE processed_at <= requested_at + INTERVAL '1 day') AS in_time,
       ROUND(100.0 * COUNT(*) FILTER (WHERE processed_at <= requested_at + INTERVAL '1 day')
             / COUNT(*), 1) AS percent
FROM membership_freeze;
