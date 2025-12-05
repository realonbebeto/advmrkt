-- =====================================================
-- 1. CUMULATIVE POSITION ANALYSIS
-- =====================================================
-- Daily Cumulative Position by Instrument
CREATE TABLE adv.v_daily_position AS
SELECT instrument,
  instrument_ccy,
  DATE_TRUNC('day', transfer_date) AS trade_day,
  SUM(
    CASE
      WHEN buy_sell = 'Buy' THEN trade_amount
      WHEN buy_sell = 'Sell' THEN - trade_amount
      ELSE 0
    END
  ) AS daily_position_change,
  SUM(
    SUM(
      CASE
        WHEN buy_sell = 'Buy' THEN trade_amount
        WHEN buy_sell = 'Sell' THEN - trade_amount
        ELSE 0
      END
    )
  ) OVER (
    PARTITION BY instrument
    ORDER BY DATE_TRUNC('day', transfer_date) ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
  ) AS cumulative_position
FROM trades
GROUP BY instrument,
  instrument_ccy,
  DATE_TRUNC('day', transfer_date)
ORDER BY instrument,
  trade_day;
-- Weekly Cumulative Position by Instrument
CREATE TABLE adv.v_weekly_position AS
SELECT instrument,
  instrument_ccy,
  DATE_TRUNC('week', transfer_date) AS trade_day,
  SUM(
    CASE
      WHEN buy_sell = 'Buy' THEN trade_amount
      WHEN buy_sell = 'Sell' THEN - trade_amount
      ELSE 0
    END
  ) AS weekly_position_change,
  SUM(
    SUM(
      CASE
        WHEN buy_sell = 'Buy' THEN trade_amount
        WHEN buy_sell = 'Sell' THEN - trade_amount
        ELSE 0
      END
    )
  ) OVER (
    PARTITION BY instrument
    ORDER BY DATE_TRUNC('week', transfer_date) ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
  ) AS cumulative_position
FROM trades
GROUP BY instrument,
  instrument_ccy,
  DATE_TRUNC('week', transfer_date)
ORDER BY instrument,
  trade_day;
-- Monthly Cumulative Position by Instrument
CREATE TABLE adv.v_monthly_position AS
SELECT instrument,
  instrument_ccy,
  DATE_TRUNC('month', transfer_date) AS trade_day,
  SUM(
    CASE
      WHEN buy_sell = 'Buy' THEN trade_amount
      WHEN buy_sell = 'Sell' THEN - trade_amount
      ELSE 0
    END
  ) AS monthly_position_change,
  SUM(
    SUM(
      CASE
        WHEN buy_sell = 'Buy' THEN trade_amount
        WHEN buy_sell = 'Sell' THEN - trade_amount
        ELSE 0
      END
    )
  ) OVER (
    PARTITION BY instrument
    ORDER BY DATE_TRUNC('month', transfer_date) ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
  ) AS cumulative_position
FROM trades
GROUP BY instrument,
  instrument_ccy,
  DATE_TRUNC('month', transfer_date)
ORDER BY instrument,
  trade_day;
-- Overall Position Summary
CREATE TABLE adv.v_overall_position AS
SELECT instrument,
  instrument_ccy,
  instrument_type,
  instrument_subtype,
  SUM(
    CASE
      WHEN buy_sell = 'Buy' THEN trade_amount
      ELSE 0
    END
  ) AS total_bought,
  SUM(
    CASE
      WHEN buy_sell = 'Sell' THEN trade_amount
      ELSE 0
    END
  ) AS total_sold,
  SUM(
    CASE
      WHEN buy_sell = 'Buy' THEN trade_amount
      WHEN buy_sell = 'Sell' THEN - trade_amount
      ELSE 0
    END
  ) AS net_position,
  MIN(transfer_date) AS first_trade_date,
  MAX(transfer_date) AS last_trade_date
FROM trades
GROUP BY instrument,
  instrument_ccy,
  instrument_type,
  instrument_subtype
ORDER BY net_position DESC;
-- =====================================================
-- 2. CUMULATIVE P/L ANALYSIS
-- =====================================================
-- Daily P/L
CREATE TABLE adv.v_daily_pnl AS
SELECT DATE_TRUNC('day', transfer_date) AS trade_day,
  SUM(settled_pl) AS daily_pnl,
  SUM(SUM(settled_pl)) OVER (
    ORDER BY DATE_TRUNC('day', transfer_date) ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
  ) AS cumulative_pnl,
  COUNT(*) AS trade_count
FROM trades
WHERE settled_pl IS NOT NULL
GROUP BY DATE_TRUNC('day', transfer_date)
ORDER BY trade_day;
-- Weekly P/L
CREATE TABLE adv.v_weekly_pnl AS
SELECT DATE_TRUNC('week', transfer_date) AS trade_week,
  SUM(settled_pl) AS daily_pnl,
  SUM(SUM(settled_pl)) OVER (
    ORDER BY DATE_TRUNC('week', transfer_date) ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
  ) AS cumulative_pnl,
  COUNT(*) AS trade_count
FROM trades
WHERE settled_pl IS NOT NULL
GROUP BY DATE_TRUNC('week', transfer_date)
ORDER BY trade_week;
-- Monthly P/L
CREATE TABLE adv.v_monthly_pnl AS
SELECT DATE_TRUNC('month', transfer_date) AS trade_month,
  SUM(settled_pl) AS daily_pnl,
  SUM(SUM(settled_pl)) OVER (
    ORDER BY DATE_TRUNC('month', transfer_date) ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
  ) AS cumulative_pnl,
  COUNT(*) AS trade_count
FROM trades
WHERE settled_pl IS NOT NULL
GROUP BY DATE_TRUNC('month', transfer_date)
ORDER BY trade_month;
-- Overall P/L Summary
CREATE TABLE adv.v_overall_pnl AS
SELECT SUM(settled_pl) AS total_pnl,
  AVG(settled_pl) AS avg_pnl_per_trade,
  MAX(settled_pl) AS max_winning_trade,
  MIN(settled_pl) AS max_losing_trade,
  COUNT(*) AS total_trades,
  SUM(
    CASE
      WHEN settled_pl > 0 THEN 1
      ELSE 0
    END
  ) AS winning_trades,
  SUM(
    CASE
      WHEN settled_pl < 0 THEN 1
      ELSE 0
    END
  ) AS losing_trades,
  SUM(
    CASE
      WHEN settled_pl > 0 THEN settled_pl
      ELSE 0
    END
  ) AS total_wins,
  SUM(
    CASE
      WHEN settled_pl < 0 THEN settled_pl
      ELSE 0
    END
  ) AS total_losses,
  CAST(
    SUM(
      CASE
        WHEN settled_pl > 0 THEN 1
        ELSE 0
      END
    ) AS FLOAT
  ) / COUNT(*) * 100 AS win_rate_pct
FROM trades
WHERE settled_pl IS NOT NULL;
-- =====================================================
-- 3. TOXICITY ANALYSIS - Quick Turns
-- =====================================================
-- Identify Quick Turn Trades (within 1 minute)
CREATE TABLE adv.v_quick_turns AS WITH trade_pairs AS (
  SELECT t1.order_id AS buy_order_id,
    t1.transfer_date AS buy_time,
    t1.instrument,
    t1.trade_amount AS buy_amount,
    t1.trade_price AS buy_price,
    t2.order_id AS sell_order_id,
    t2.transfer_date AS sell_time,
    t2.trade_amount AS sell_amount,
    t2.trade_price AS sell_price,
    EXTRACT(
      EPOCH
      FROM (t2.transfer_date - t1.transfer_date)
    ) / 60.0 AS minutes_held,
    t2.settled_pl AS realized_pnl
  FROM trades t1
    JOIN trades t2 ON t1.Instrument = t2.Instrument
    AND t1.buy_sell = 'Buy'
    AND t2.buy_sell = 'Sell'
    AND t2.transfer_date > t1.transfer_date
    AND t2.transfer_date <= t1.transfer_date + INTERVAL '1 minute'
)
SELECT buy_order_id,
  sell_order_id,
  instrument,
  buy_time,
  sell_time,
  minutes_held,
  buy_amount,
  sell_amount,
  buy_price,
  sell_price,
  realized_pnl,
  CASE
    WHEN minutes_held < 0.017 THEN 'Extreme (<1 sec)'
    WHEN minutes_held < 0.083 THEN 'Very Fast (<5 sec)'
    WHEN minutes_held < 0.5 THEN 'Fast (<30 sec)'
    ELSE 'Quick (<1 min)'
  END AS toxicity_level
FROM trade_pairs
ORDER BY minutes_held;
-- Quick Turn Summary Statistics
CREATE TABLE adv.v_quick_turn_summary AS WITH quick_turns AS (
  SELECT t1.instrument,
    COUNT(*) AS quick_turn_count,
    AVG(
      EXTRACT(
        EPOCH
        FROM (t2.transfer_date - t1.transfer_date)
      ) / 60.0
    ) AS avg_minutes_held,
    MIN(
      EXTRACT(
        EPOCH
        FROM (t2.transfer_date - t1.transfer_date)
      ) / 60.0
    ) AS min_minutes_held,
    SUM(t2.settled_pl) AS total_quick_turn_pnl
  FROM trades t1
    JOIN trades t2 ON t1.instrument = t2.instrument
    AND t1.buy_sell = 'Buy'
    AND t2.buy_sell = 'Sell'
    AND t2.transfer_date > t1.transfer_date
    AND t2.transfer_date <= t1.transfer_date + INTERVAL '1 minute'
  GROUP BY t1.instrument
),
all_trades AS (
  SELECT instrument,
    COUNT(*) AS total_trade_count
  FROM trades
  GROUP BY instrument
)
SELECT qt.instrument,
  qt.quick_turn_count,
  at.total_trade_count,
  CAST(qt.quick_turn_count AS FLOAT) / at.total_trade_count * 100 AS quick_turn_pct,
  qt.avg_minutes_held,
  qt.min_minutes_held,
  qt.total_quick_turn_pnl,
  CASE
    WHEN CAST(qt.quick_turn_count AS FLOAT) / at.total_trade_count > 0.3 THEN 'High Toxicity'
    WHEN CAST(qt.quick_turn_count AS FLOAT) / at.total_trade_count > 0.15 THEN 'Medium Toxicity'
    ELSE 'Low Toxicity'
  END AS toxicity_rating
FROM quick_turns qt
  JOIN all_trades at ON qt.instrument = at.instrument
ORDER BY quick_turn_pct DESC;
-- =====================================================
-- 4. POSITION HOLDING TIME ANALYSIS
-- =====================================================
-- Holding Period Summary by Instrument
CREATE TABLE adv.v_holding_summary_by_instrument AS WITH position_pairs AS (
  SELECT t1.order_id AS entry_order_id,
    t1.transfer_date AS entry_time,
    t1.instrument,
    t1.instrument_type,
    t1.instrument_subtype,
    t1.trade_amount AS entry_amount,
    t1.buy_sell AS entry_side,
    t2.order_id AS exit_order_id,
    t2.transfer_date AS exit_time,
    t2.trade_amount AS exit_amount,
    t2.buy_sell AS exit_side,
    EXTRACT(
      EPOCH
      FROM (t2.transfer_date - t1.transfer_date)
    ) / 3600.0 AS hours_held,
    EXTRACT(
      EPOCH
      FROM (t2.transfer_date - t1.transfer_date)
    ) / 86400.0 AS days_held,
    t2.settled_pl AS realized_pnl,
    ROW_NUMBER() OVER (
      PARTITION BY t1.order_id
      ORDER BY t2.transfer_date
    ) AS rn
  FROM trades t1
    JOIN trades t2 ON t1.instrument = t2.instrument
    AND (
      (
        t1.buy_sell = 'Buy'
        AND t2.buy_sell = 'Sell'
      )
      OR (
        t1.buy_sell = 'Sell'
        AND t2.buy_sell = 'Buy'
      )
    )
    AND t2.transfer_date > t1.transfer_date
),
v_holding_periods AS (
  SELECT entry_order_id,
    exit_order_id,
    instrument,
    instrument_type,
    instrument_subtype,
    entry_time,
    exit_time,
    entry_side,
    entry_amount,
    exit_amount,
    hours_held,
    days_held,
    realized_pnl,
    CASE
      WHEN hours_held < 1 THEN 'Ultra Short (<1 hour)'
      WHEN hours_held < 24 THEN 'Intraday (<1 day)'
      WHEN days_held < 7 THEN 'Short Term (<1 week)'
      WHEN days_held < 30 THEN 'Medium Term (<1 month)'
      ELSE 'Long Term (>1 month)'
    END AS holding_category
  FROM position_pairs
  WHERE rn = 1 -- Take first matching exit to avoid duplicates
  ORDER BY entry_time
)
SELECT instrument,
  instrument_type,
  COUNT(*) AS total_positions,
  AVG(hours_held) AS avg_hours_held,
  AVG(days_held) AS avg_days_held,
  MIN(hours_held) AS min_hours_held,
  MAX(hours_held) AS max_hours_held,
  PERCENTILE_CONT(0.5) WITHIN GROUP (
    ORDER BY hours_held
  ) AS median_hours_held,
  SUM(
    CASE
      WHEN holding_category = 'Ultra Short (<1 hour)' THEN 1
      ELSE 0
    END
  ) AS ultra_short_count,
  SUM(
    CASE
      WHEN holding_category = 'Intraday (<1 day)' THEN 1
      ELSE 0
    END
  ) AS intraday_count,
  SUM(
    CASE
      WHEN holding_category = 'Short Term (<1 week)' THEN 1
      ELSE 0
    END
  ) AS short_term_count,
  SUM(
    CASE
      WHEN holding_category = 'Medium Term (<1 month)' THEN 1
      ELSE 0
    END
  ) AS medium_term_count,
  SUM(
    CASE
      WHEN holding_category = 'Long Term (>1 month)' THEN 1
      ELSE 0
    END
  ) AS long_term_count,
  AVG(realized_pnl) AS avg_pnl_per_position,
  SUM(realized_pnl) AS total_pnl
FROM v_holding_periods
GROUP BY Instrument,
  instrument_type
ORDER BY total_positions DESC;