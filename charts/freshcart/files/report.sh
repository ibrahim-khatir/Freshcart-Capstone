#!/bin/sh
# Nightly sales report: orders created since the previous successful run.
# set -e + ON_ERROR_STOP mean any failure makes the Job FAIL visibly (no more silent death).
set -eu
psql -v ON_ERROR_STOP=1 --no-psqlrc <<'SQL'
\echo '=== FreshCart sales report ==='
WITH last AS (SELECT COALESCE(MAX(ran_at), 'epoch'::timestamptz) AS t FROM report_runs)
SELECT (SELECT t FROM last)                         AS since,
       count(o.id)                                  AS orders,
       COALESCE(sum(o.quantity), 0)                 AS items,
       COALESCE(sum(o.quantity * p.price_cents), 0) / 100.0 AS revenue
FROM orders o
JOIN products p ON p.id = o.product_id
WHERE o.created_at > (SELECT t FROM last);
INSERT INTO report_runs (ran_at) VALUES (now());
SQL
