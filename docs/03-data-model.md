# База данных

[← назад](../README.md)

В базе 13 таблиц, они повторяют путь клиента: заявка, профиль, договор, оплата, абонемент, доступ. PostgreSQL выбран, чтобы проверить модель на данных. Если клуб решит дорабатывать 1С, те же таблицы станут справочниками и документами.

```mermaid
erDiagram
    staff |o--o{ lead : accepts
    staff ||--o{ intro_training : conducts
    client |o--o{ lead : leaves
    lead ||--o| needs_profile : has
    lead ||--o| contract : leads_to
    client ||--o{ contract : signs
    plan ||--o{ contract : chosen_in
    contract ||--o{ signature_code : confirmed_by
    contract ||--o{ installment : split_into
    installment ||--o{ payment : paid_by
    contract ||--o| membership : opens
    membership ||--o{ membership_freeze : paused_by
    client |o--o| wristband : wears
    client ||--o| intro_training : attends

    lead {
        int id PK
        int client_id FK
        int manager_id FK
        text channel
        text status
        timestamp pd_consent_at
        timestamp created_at
        timestamp accepted_at
    }
    needs_profile {
        int lead_id PK, FK
        text goal
        text preferred_time
        boolean needs_pool
        int budget
        text contraindications
        timestamp health_consent_at
    }
    plan {
        int id PK
        text name UK
        int duration_months
        int price
        time access_from
        time access_to
        boolean has_pool
    }
    client {
        int id PK
        text full_name
        text phone UK
        timestamp pd_consent_at
        timestamp ads_consent_at
        timestamp intro_declined_at
    }
    contract {
        int id PK
        int lead_id FK, UK
        int client_id FK
        int plan_id FK
        int price
        text payment_type
        text status
        timestamp signed_at
    }
    installment {
        int id PK
        int contract_id FK
        int number
        date due_date
        int amount
    }
    payment {
        int id PK
        int installment_id FK
        text status
        text bank_reference UK
        text idempotency_key UK
    }
    membership {
        int id PK
        int contract_id FK, UK
        text status
        date start_date
        date end_date
        timestamp activated_at
        timestamp access_ready_at
    }
```

## Почему таблицы такие

Заявка и клиент хранятся отдельно: оставить заявку может и тот, кто ничего не купит. Поэтому `lead.client_id` бывает пустым. А в договоре составной внешний ключ следит, чтобы клиент был тот же, что в заявке.

Взнос и платёж – тоже разные вещи. Взнос говорит, сколько и когда нужно заплатить, платёж – это попытка. Неудачных попыток может быть сколько угодно, но в работе или подтверждён только один платёж, за этим следит индекс `one_active_payment`. Полная оплата – просто один взнос, отдельной логики для неё нет.

Цена записана в договоре. Подорожает абонемент – старые договоры не изменятся.

Код подписи лежит в виде хеша, сотрудник с доступом к базе его не прочитает.

У абонемента два времени: когда активирован и когда турникет подтвердил доступ. По разнице видно, сколько клиент ждал бы у входа.

У клиента есть `ads_consent_at`: пока он пустой, с предложениями не звоним. Ставит эту галочку сам клиент. Рядом `intro_declined_at`: если человек отказался от вводной тренировки, второй раз её не предлагаем.

## Что проверяет сама база

Один взнос нельзя оплатить дважды, а двух клиентов с одним телефоном – завести. Заявка с сайта не сохранится без согласия на обработку данных, противопоказания – без отдельного согласия, отказ – без причины. Второй браслет клиенту не выдать.

## Что происходит с абонементом

```mermaid
stateDiagram-v2
    [*] --> Оформлен: договор подписан, взнос оплачен
    Оформлен --> Действует: активирован
    Действует --> Заморожен: началась заморозка
    Заморожен --> Действует: заморозка закончилась
    Действует --> Заблокирован: просрочка больше 7 дней
    Заблокирован --> Действует: долг погашен
    Действует --> Прекращён: срок вышел или расторжение
    Заморожен --> Прекращён: расторжение
    Заблокирован --> Прекращён: расторжение
    Прекращён --> [*]
```

## Как запустить

В pgAdmin по порядку номеров: [таблицы](../sql/01_schema.sql), [тестовые данные](../sql/02_test_data.sql), [показатели целей](../sql/03_goal_metrics.sql), [подбор абонемента](../sql/04_plan_selection.sql).

В данных специально есть нарушения, чтобы запросам было что искать. Например, 7 из 8 заявок взяты вовремя, в одном случае из четырёх доступ открыли за 9 минут вместо 5, а одному новичку забыли предложить вводную тренировку.

Подбор показывает и причину отказа. Гостю 6 нужны бассейн и вечер, а бюджет 35 000 рублей:

| Абонемент | Цена | Что не совпало |
| --- | --- | --- |
| Полугодовой | 27 000 | нет бассейна |
| Годовой дневной | 30 000 | время, нет бассейна |
| Годовой | 42 000 | бюджет |

Не подошло ничего, дальше решает менеджер.
