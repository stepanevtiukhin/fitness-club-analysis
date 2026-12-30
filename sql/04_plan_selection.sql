-- Подбор абонемента по профилю потребностей (правило БП-1, история US-03).
-- Для каждой заявки показывает все абонементы: подходящие выше, у остальных видно, что не совпало.
-- Противопоказания не убирают варианты, а включают предупреждение для менеджера.

SET search_path TO fitness_club;

WITH visit_time (code, time_from, time_to) AS (
    VALUES ('morning', TIME '07:00', TIME '12:00'),
           ('day',     TIME '12:00', TIME '17:00'),
           ('evening', TIME '17:00', TIME '23:00')
),
checked AS (
    SELECT n.lead_id,
           p.name AS plan,
           p.price,
           p.access_from <= t.time_from AND p.access_to >= t.time_to AS time_ok,
           n.budget IS NULL OR p.price <= n.budget                   AS budget_ok,
           p.has_pool OR NOT n.needs_pool                            AS pool_ok,
           n.contraindications IS NOT NULL                           AS ask_trainer
    FROM needs_profile AS n
    JOIN visit_time AS t ON t.code = n.preferred_time
    CROSS JOIN plan AS p
)
SELECT l.contact_name,
       c.plan,
       c.price,
       c.time_ok AND c.budget_ok AND c.pool_ok AS suitable,
       CONCAT_WS(', ',
                 CASE WHEN NOT c.time_ok   THEN 'время' END,
                 CASE WHEN NOT c.budget_ok THEN 'бюджет' END,
                 CASE WHEN NOT c.pool_ok   THEN 'нет бассейна' END) AS mismatches,
       c.ask_trainer
FROM checked AS c
JOIN lead AS l ON l.id = c.lead_id
ORDER BY c.lead_id, suitable DESC, c.price;
