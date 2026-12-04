-- =============================================================================
-- PesaPap Fintech Growth Analytics - SQL Queries
-- Database: pesapap.db (SQLite)
-- Tables:
--   users (user_id PK, signup_date, county, acquisition_channel)
--   transactions (txn_id PK, user_id FK -> users.user_id, txn_date, product, amount)
--   experiment (user_id PK/FK -> users.user_id, "group", converted)
-- Note: Downstream analytical queries (a-h) filter t.txn_date >= u.signup_date
--       to exclude pre-signup date anomalies uncovered in the validation step.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- Validation Query:
-- Business Question: How many transactions occur before a user's recorded
-- signup_date (or fail referential/amount integrity checks), what share of
-- total transactions and GMV do they represent, and what is the impact window?
-- -----------------------------------------------------------------------------
SELECT
    CASE
        WHEN u.user_id IS NULL THEN 'Orphan User ID'
        WHEN t.amount <= 0 OR t.amount IS NULL THEN 'Invalid Amount'
        WHEN t.txn_date < u.signup_date THEN 'Pre-Signup Anomaly (txn_date < signup_date)'
        ELSE 'Valid Transaction (txn_date >= signup_date)'
    END AS validation_status,
    COUNT(*) AS txn_count,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM transactions), 2) AS pct_of_txns,
    COUNT(DISTINCT t.user_id) AS affected_users,
    ROUND(SUM(t.amount), 0) AS total_gmv_kes,
    ROUND(100.0 * SUM(t.amount) / (SELECT SUM(amount) FROM transactions), 2) AS pct_of_gmv,
    MIN(t.txn_date) AS earliest_txn_date,
    MAX(t.txn_date) AS latest_txn_date
FROM transactions AS t
LEFT JOIN users AS u
    ON t.user_id = u.user_id
GROUP BY validation_status
ORDER BY txn_count DESC;


-- -----------------------------------------------------------------------------
-- Question (a):
-- Business Question: What are PesaPap's monthly signups, monthly active users
-- (MAU), valid transaction volume, gross merchandise volume (GMV in KES), and
-- average transaction value (ATV) across the observed period?
-- -----------------------------------------------------------------------------
WITH monthly_signups AS (
    SELECT
        strftime('%Y-%m', signup_date) AS activity_month,
        COUNT(*) AS new_signups
    FROM users
    GROUP BY activity_month
),
monthly_txns AS (
    SELECT
        strftime('%Y-%m', t.txn_date) AS activity_month,
        COUNT(DISTINCT t.user_id) AS monthly_active_users,
        COUNT(*) AS valid_txn_count,
        ROUND(SUM(t.amount), 0) AS total_gmv_kes,
        ROUND(AVG(t.amount), 2) AS avg_txn_value_kes
    FROM transactions AS t
    INNER JOIN users AS u
        ON t.user_id = u.user_id
    WHERE t.txn_date >= u.signup_date
    GROUP BY activity_month
)
SELECT
    mt.activity_month,
    COALESCE(ms.new_signups, 0) AS new_signups,
    mt.monthly_active_users,
    mt.valid_txn_count,
    mt.total_gmv_kes,
    mt.avg_txn_value_kes,
    CASE
        WHEN mt.activity_month = '2026-06' THEN 'Partial Month (through 2026-06-13)'
        ELSE 'Complete Month'
    END AS observation_completeness
FROM monthly_txns AS mt
LEFT JOIN monthly_signups AS ms
    ON mt.activity_month = ms.activity_month
ORDER BY mt.activity_month;


-- -----------------------------------------------------------------------------
-- Question (b):
-- Business Question: How do transaction volume, unique active users, average
-- ticket size, and share of total GMV break down across PesaPap's four payment
-- products?
-- -----------------------------------------------------------------------------
WITH valid_txns AS (
    SELECT
        t.txn_id,
        t.user_id,
        t.product,
        t.amount
    FROM transactions AS t
    INNER JOIN users AS u
        ON t.user_id = u.user_id
    WHERE t.txn_date >= u.signup_date
)
SELECT
    vt.product,
    COUNT(*) AS txn_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS txn_share_pct,
    COUNT(DISTINCT vt.user_id) AS unique_users,
    ROUND(SUM(vt.amount), 0) AS total_gmv_kes,
    ROUND(100.0 * SUM(vt.amount) / SUM(SUM(vt.amount)) OVER (), 2) AS gmv_share_pct,
    ROUND(AVG(vt.amount), 2) AS avg_ticket_kes,
    ROUND(1.0 * COUNT(*) / COUNT(DISTINCT vt.user_id), 2) AS txns_per_user
FROM valid_txns AS vt
GROUP BY vt.product
ORDER BY total_gmv_kes DESC;


-- -----------------------------------------------------------------------------
-- Question (c):
-- Business Question: Which Kenyan counties drive the largest user base,
-- transacting conversion rate, transaction frequency, and total GMV?
-- -----------------------------------------------------------------------------
WITH valid_txns AS (
    SELECT
        t.txn_id,
        t.user_id,
        t.amount
    FROM transactions AS t
    INNER JOIN users AS u
        ON t.user_id = u.user_id
    WHERE t.txn_date >= u.signup_date
)
SELECT
    u.county,
    COUNT(DISTINCT u.user_id) AS total_signups,
    COUNT(DISTINCT vt.user_id) AS transacting_users,
    ROUND(100.0 * COUNT(DISTINCT vt.user_id) / COUNT(DISTINCT u.user_id), 2) AS transacting_rate_pct,
    COUNT(vt.txn_id) AS valid_txn_count,
    ROUND(COALESCE(SUM(vt.amount), 0), 0) AS total_gmv_kes,
    ROUND(COALESCE(SUM(vt.amount), 0) / COUNT(DISTINCT u.user_id), 2) AS gmv_per_signup_kes,
    ROUND(COALESCE(AVG(vt.amount), 0), 2) AS avg_ticket_kes
FROM users AS u
LEFT JOIN valid_txns AS vt
    ON u.user_id = vt.user_id
GROUP BY u.county
ORDER BY total_gmv_kes DESC;


-- -----------------------------------------------------------------------------
-- Question (d):
-- Business Question: How do acquisition channels (Referral, Social, Agent,
-- Search) compare on user volume, 30-day activation rate, repeat rate, and
-- GMV per acquired user?
-- -----------------------------------------------------------------------------
WITH user_activity AS (
    SELECT
        u.user_id,
        u.acquisition_channel,
        u.signup_date,
        COUNT(t.txn_id) AS valid_txns,
        COALESCE(SUM(t.amount), 0) AS user_gmv_kes,
        MAX(CASE
            WHEN julianday(t.txn_date) - julianday(u.signup_date) BETWEEN 0 AND 30 THEN 1
            ELSE 0
        END) AS activated_30d
    FROM users AS u
    LEFT JOIN transactions AS t
        ON u.user_id = t.user_id
        AND t.txn_date >= u.signup_date
    GROUP BY u.user_id, u.acquisition_channel, u.signup_date
)
SELECT
    ua.acquisition_channel,
    COUNT(*) AS acquired_users,
    SUM(ua.activated_30d) AS activated_users_30d,
    ROUND(100.0 * SUM(ua.activated_30d) / COUNT(*), 2) AS activation_rate_30d_pct,
    SUM(CASE WHEN ua.valid_txns >= 2 THEN 1 ELSE 0 END) AS repeat_users,
    ROUND(100.0 * SUM(CASE WHEN ua.valid_txns >= 2 THEN 1 ELSE 0 END) / COUNT(*), 2) AS repeat_user_pct,
    SUM(ua.valid_txns) AS total_valid_txns,
    ROUND(SUM(ua.user_gmv_kes), 0) AS total_gmv_kes,
    ROUND(AVG(ua.user_gmv_kes), 2) AS gmv_per_acquired_user_kes
FROM user_activity AS ua
GROUP BY ua.acquisition_channel
ORDER BY gmv_per_acquired_user_kes DESC;


-- -----------------------------------------------------------------------------
-- Question (e):
-- Business Question: How is valid transaction frequency distributed across
-- user tiers (0 txns, 1 txn, 2-3 txns, 4+ txns), and what share of GMV comes
-- from repeat transactors?
-- -----------------------------------------------------------------------------
WITH user_counts AS (
    SELECT
        u.user_id,
        COUNT(t.txn_id) AS txn_count,
        COALESCE(SUM(t.amount), 0) AS user_gmv_kes
    FROM users AS u
    LEFT JOIN transactions AS t
        ON u.user_id = t.user_id
        AND t.txn_date >= u.signup_date
    GROUP BY u.user_id
),
bucketed AS (
    SELECT
        uc.user_id,
        uc.txn_count,
        uc.user_gmv_kes,
        CASE
            WHEN uc.txn_count = 0 THEN '0 Transactions (Unactivated)'
            WHEN uc.txn_count = 1 THEN '1 Transaction (One-Time)'
            WHEN uc.txn_count BETWEEN 2 AND 3 THEN '2-3 Transactions (Emerging Repeat)'
            ELSE '4+ Transactions (Core Repeat)'
        END AS frequency_tier,
        CASE
            WHEN uc.txn_count = 0 THEN 1
            WHEN uc.txn_count = 1 THEN 2
            WHEN uc.txn_count BETWEEN 2 AND 3 THEN 3
            ELSE 4
        END AS tier_order
    FROM user_counts AS uc
)
SELECT
    b.frequency_tier,
    COUNT(*) AS user_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_users,
    SUM(b.txn_count) AS total_txns,
    ROUND(SUM(b.user_gmv_kes), 0) AS total_gmv_kes,
    ROUND(100.0 * SUM(b.user_gmv_kes) / NULLIF(SUM(SUM(b.user_gmv_kes)) OVER (), 0), 2) AS pct_of_gmv,
    ROUND(AVG(b.user_gmv_kes), 2) AS avg_gmv_per_user_kes
FROM bucketed AS b
GROUP BY b.frequency_tier, b.tier_order
ORDER BY b.tier_order;


-- -----------------------------------------------------------------------------
-- Question (f):
-- Business Question: How do experiment groups A (Control) and B (Simplified
-- Onboarding) compare on sample size, acquisition-channel balance, and raw
-- conversion rates?
-- -----------------------------------------------------------------------------
SELECT
    e."group" AS experiment_group,
    u.acquisition_channel,
    COUNT(*) AS assigned_users,
    SUM(e.converted) AS converted_users,
    ROUND(100.0 * AVG(e.converted), 2) AS conversion_rate_pct
FROM experiment AS e
INNER JOIN users AS u
    ON e.user_id = u.user_id
GROUP BY e."group", u.acquisition_channel
ORDER BY u.acquisition_channel, e."group";


-- -----------------------------------------------------------------------------
-- Question (g) [Uses CTE, CASE WHEN, and LAG]:
-- Business Question: What is the month-over-month (MoM) GMV and active-user
-- growth trajectory, and how is each month classified by growth momentum?
-- -----------------------------------------------------------------------------
WITH valid_txns AS (
    SELECT
        strftime('%Y-%m', t.txn_date) AS txn_month,
        t.user_id,
        t.amount
    FROM transactions AS t
    INNER JOIN users AS u
        ON t.user_id = u.user_id
    WHERE t.txn_date >= u.signup_date
),
monthly_summary AS (
    SELECT
        vt.txn_month,
        COUNT(DISTINCT vt.user_id) AS active_users,
        COUNT(*) AS txn_count,
        ROUND(SUM(vt.amount), 0) AS monthly_gmv_kes
    FROM valid_txns AS vt
    GROUP BY vt.txn_month
),
monthly_with_lag AS (
    SELECT
        ms.txn_month,
        ms.active_users,
        ms.txn_count,
        ms.monthly_gmv_kes,
        LAG(ms.monthly_gmv_kes) OVER (ORDER BY ms.txn_month) AS prev_month_gmv_kes,
        LAG(ms.active_users) OVER (ORDER BY ms.txn_month) AS prev_month_active_users
    FROM monthly_summary AS ms
)
SELECT
    mwl.txn_month,
    mwl.active_users,
    mwl.txn_count,
    mwl.monthly_gmv_kes,
    mwl.prev_month_gmv_kes,
    ROUND(
        100.0 * (mwl.monthly_gmv_kes - mwl.prev_month_gmv_kes)
        / NULLIF(mwl.prev_month_gmv_kes, 0),
        2
    ) AS mom_gmv_growth_pct,
    ROUND(
        100.0 * (mwl.active_users - mwl.prev_month_active_users)
        / NULLIF(mwl.prev_month_active_users, 0),
        2
    ) AS mom_mau_growth_pct,
    CASE
        WHEN mwl.txn_month = '2026-06' THEN 'Incomplete Month (Cutoff 2026-06-13)'
        WHEN mwl.prev_month_gmv_kes IS NULL THEN 'Baseline Launch Month'
        WHEN 100.0 * (mwl.monthly_gmv_kes - mwl.prev_month_gmv_kes) / mwl.prev_month_gmv_kes >= 50.0 THEN 'Hypergrowth (>= 50% MoM)'
        WHEN 100.0 * (mwl.monthly_gmv_kes - mwl.prev_month_gmv_kes) / mwl.prev_month_gmv_kes >= 0.0 THEN 'Positive Expansion'
        ELSE 'Contraction'
    END AS growth_regime
FROM monthly_with_lag AS mwl
ORDER BY mwl.txn_month;


-- -----------------------------------------------------------------------------
-- Question (h) [Uses CTE, CASE WHEN, and LAG]:
-- Business Question: Among repeat transactions, how many days elapse between
-- consecutive user transactions, and how do repeat transactions distribute
-- across inter-transaction cadence tiers?
-- -----------------------------------------------------------------------------
WITH valid_ordered_txns AS (
    SELECT
        t.txn_id,
        t.user_id,
        t.txn_date,
        t.product,
        t.amount,
        LAG(t.txn_date) OVER (
            PARTITION BY t.user_id
            ORDER BY t.txn_date ASC, t.txn_id ASC
        ) AS prev_txn_date
    FROM transactions AS t
    INNER JOIN users AS u
        ON t.user_id = u.user_id
    WHERE t.txn_date >= u.signup_date
),
repeat_gaps AS (
    SELECT
        vot.txn_id,
        vot.user_id,
        vot.product,
        vot.amount,
        CAST(julianday(vot.txn_date) - julianday(vot.prev_txn_date) AS INTEGER) AS days_since_prev_txn,
        CASE
            WHEN vot.prev_txn_date IS NULL THEN '1. First Valid Transaction'
            WHEN julianday(vot.txn_date) - julianday(vot.prev_txn_date) <= 7 THEN '2. Rapid Repeat (0-7 days)'
            WHEN julianday(vot.txn_date) - julianday(vot.prev_txn_date) <= 30 THEN '3. Monthly Repeat (8-30 days)'
            ELSE '4. Reactivated (>30 days)'
        END AS cadence_tier
    FROM valid_ordered_txns AS vot
)
SELECT
    rg.cadence_tier,
    COUNT(*) AS txn_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_valid_txns,
    COUNT(DISTINCT rg.user_id) AS distinct_users,
    ROUND(AVG(rg.days_since_prev_txn), 1) AS avg_days_gap,
    ROUND(AVG(rg.amount), 2) AS avg_ticket_kes,
    ROUND(SUM(rg.amount), 0) AS total_gmv_kes
FROM repeat_gaps AS rg
GROUP BY rg.cadence_tier
ORDER BY rg.cadence_tier;
