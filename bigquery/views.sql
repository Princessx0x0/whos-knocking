-- ============================================================
-- Who's knocking? BigQuery views
-- Paste this whole file into the BigQuery editor and click Run.
-- Views are saved queries: they cost nothing to keep, and they
-- re-read the tables each time you open them.
-- ============================================================

-- 1. Flow logs from OUTSIDE the VPC only, with readable time and protocol.
CREATE OR REPLACE VIEW whos_knocking.v_external_flows AS
SELECT
  TIMESTAMP_SECONDS(start) AS seen_at,
  srcaddr AS source_ip,
  dstport,
  CASE protocol WHEN 6 THEN 'TCP' WHEN 17 THEN 'UDP' WHEN 1 THEN 'ICMP' ELSE CAST(protocol AS STRING) END AS protocol,
  action,
  packets,
  bytes
FROM whos_knocking.flow_logs
WHERE NOT STARTS_WITH(srcaddr, '10.20.')   -- drop my own VPC's internal traffic
  AND log_status = 'OK';

-- 2. Which doors did they try? (ports, attempts, how many different attackers)
CREATE OR REPLACE VIEW whos_knocking.v_ports_tried AS
SELECT
  dstport,
  protocol,
  COUNTIF(action = 'REJECT') AS rejected,
  COUNTIF(action = 'ACCEPT') AS accepted,
  COUNT(DISTINCT source_ip) AS unique_ips
FROM whos_knocking.v_external_flows
GROUP BY dstport, protocol;

-- 3. Who knocked the most? (top source IPs)
CREATE OR REPLACE VIEW whos_knocking.v_top_sources AS
SELECT
  source_ip,
  COUNT(*) AS flows,
  COUNT(DISTINCT dstport) AS ports_tried,
  COUNTIF(action = 'REJECT') AS rejected,
  COUNTIF(action = 'ACCEPT') AS accepted,
  MIN(seen_at) AS first_seen,
  MAX(seen_at) AS last_seen
FROM whos_knocking.v_external_flows
GROUP BY source_ip;

-- 4. Knocks over time (per hour): good for a chart.
CREATE OR REPLACE VIEW whos_knocking.v_hourly AS
SELECT
  TIMESTAMP_TRUNC(seen_at, HOUR) AS hour,
  COUNTIF(action = 'ACCEPT') AS accepted,
  COUNTIF(action = 'REJECT') AS rejected,
  COUNT(DISTINCT source_ip) AS unique_ips
FROM whos_knocking.v_external_flows
GROUP BY hour;

-- 5. nginx access log, split into columns with a regular expression.
--    Line shape: IP - - [time] "METHOD /path HTTP/1.1" status bytes "referer" "user-agent" "x-forwarded-for"
CREATE OR REPLACE VIEW whos_knocking.v_nginx AS
WITH parsed AS (
  SELECT
    line,
    REGEXP_EXTRACT(line, r'^(\S+)') AS source_ip,
    REGEXP_EXTRACT(line, r'\[([^\]]+)\]') AS raw_time,
    REGEXP_EXTRACT(line, r'\] "([^"]*)"') AS request,
    SAFE_CAST(REGEXP_EXTRACT(line, r'" (\d{3}) ') AS INT64) AS status,
    REGEXP_EXTRACT(line, r'" \d{3} \S+ "[^"]*" "([^"]*)"') AS user_agent
  FROM whos_knocking.nginx_raw
)
SELECT
  SAFE.PARSE_TIMESTAMP('%d/%b/%Y:%H:%M:%S %z', raw_time) AS seen_at,
  source_ip,
  REGEXP_EXTRACT(request, r'^(\S+)') AS method,
  REGEXP_EXTRACT(request, r'^\S+ (\S+)') AS path,   -- NULL when the "request" was junk (e.g. TLS on port 80)
  request,
  status,
  user_agent
FROM parsed;

-- 6. What were they hunting for? (paths, hits, how many different IPs)
CREATE OR REPLACE VIEW whos_knocking.v_paths_hunted AS
SELECT
  COALESCE(path, '(not HTTP: ' || LEFT(request, 20) || ')') AS path,
  COUNT(*) AS hits,
  COUNT(DISTINCT source_ip) AS unique_ips,
  ARRAY_AGG(DISTINCT CAST(status AS STRING) IGNORE NULLS) AS statuses
FROM whos_knocking.v_nginx
GROUP BY 1;

-- 7. The join: IPs that BOTH port-scanned me (rejected) AND sent HTTP requests.
--    Same attacker, seen by two different sensors in two different clouds' worth of tooling.
CREATE OR REPLACE VIEW whos_knocking.v_scanned_then_browsed AS
SELECT
  n.source_ip,
  COUNT(DISTINCT n.path) AS paths_requested,
  ANY_VALUE(n.user_agent) AS sample_user_agent,
  t.ports_tried,
  t.rejected AS rejected_flows
FROM whos_knocking.v_nginx AS n
JOIN whos_knocking.v_top_sources AS t USING (source_ip)
WHERE t.rejected > 0
GROUP BY n.source_ip, t.ports_tried, t.rejected;
