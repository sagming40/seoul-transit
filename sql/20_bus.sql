-- 버스 정류장 · 노선 · 노선별 정류장 순서 · 노선 선 모양 · 승하차 통계 노선 대응. raw → clean.
-- 근거와 실측은 docs/research/data-inventory.md 3장 · 4.3 · 5장, 점검은 sql/check_bus.sql.
\set ON_ERROR_STOP 1
BEGIN;
CREATE SCHEMA IF NOT EXISTS clean;

-- ---------- 노선 ----------
-- 노선 목록 busRoute(720)와 노선별 경유 busRteInfo(720)는 5개씩 다르다(관광 TOUR 노선 ↔ 청와대 · 한강버스 등).
-- 둘을 합치고, T-Data 노선 정보(BIS 마스터)에서 유형 · 배차 · 첫막차 · 거리를 붙인다.
-- route_type 코드: T-Data 노선유형 = 버스 API routeType. 1 공항 · 2 마을 · 3 간선 · 4 지선 · 5 순환 · 6 광역
--   (740 = 3, 용산04 = 2를 API 응답과 대조, 나머지 이름은 *(판단)*: 유형별 노선명이 6001 · 강남01 · 0017 · 서울01출근 꼴)
DROP TABLE IF EXISTS clean.bus_route CASCADE;
CREATE TABLE clean.bus_route AS
WITH ids AS (
  SELECT rte_id AS route_id, rte_nm AS name FROM raw.busroute
  UNION
  SELECT route_id, min(rte_nm) FROM raw.busrteinfo GROUP BY route_id
)
SELECT DISTINCT ON (ids.route_id) ids.route_id, ids.name,
       rep.대표노선이름 AS rep_name,
       t.노선유형 AS route_type,
       CASE t.노선유형 WHEN '1' THEN '공항' WHEN '2' THEN '마을' WHEN '3' THEN '간선' WHEN '4' THEN '지선'
                       WHEN '5' THEN '순환' WHEN '6' THEN '광역' END AS route_type_nm,
       nullif(t.배차, '')::int AS interval_min, nullif(t.최소배차, '')::int AS interval_min_lo, nullif(t.최대배차, '')::int AS interval_min_hi,
       t.첫차시간 AS first_hhmm, t.막차시간 AS last_hhmm,     -- T-Data 표기 그대로 '0.0600' = 06:00
       nullif(t.거리, '')::numeric AS length_km,
       EXISTS (SELECT 1 FROM raw.busroute b WHERE b.rte_id = ids.route_id) AS in_route_list,
       EXISTS (SELECT 1 FROM raw.busrteinfo r WHERE r.route_id = ids.route_id) AS has_stops
FROM ids
LEFT JOIN raw.tdata_route t ON t.노선id = ids.route_id
LEFT JOIN raw.tdata_rep_route rep ON rep.노선id = ids.route_id
ORDER BY ids.route_id, ids.name;
ALTER TABLE clean.bus_route ADD PRIMARY KEY (route_id);

-- ---------- 노선별 정류장 순서 ----------
-- 기본은 노선 경유 busRteInfo(노선 하나 = 기점 → 회차 → 기점 한 바퀴).
-- ⚠️ 원본 83,519행 중 서로 다른 행은 43,560개다(같은 행이 두 번씩 들어 있다). 그래서 (노선, 순번)마다 한 줄만 쓴다.
-- ⚠️ 노선 11개는 같은 순번에 다른 정류장이 두 벌 섞여 있다(노선 변경 전후로 보임 *(판단)*). 어느 쪽이 지금 것인지 원본만으로는
--    알 수 없어서, 이 노선들은 T-Data 노선별 경유노드에서 정류장 노드만 순서대로 뽑아 쓴다(가상 정류장 제외).
--    겹치지 않는 노선 707개 중 665개는 두 출처의 순서가 똑같았다(나머지는 가상 정류장 · 우회 정류장 차이).
DROP TABLE IF EXISTS clean.bus_route_stop CASCADE;
CREATE TABLE clean.bus_route_stop AS
WITH conflict AS (
  SELECT DISTINCT route_id FROM (SELECT route_id, sn FROM raw.busrteinfo GROUP BY 1, 2 HAVING count(DISTINCT node_id) > 1) z
),
rte AS (
  SELECT DISTINCT ON (route_id, sn::int) route_id, sn::int AS seq, node_id, station_nm AS name_on_route, 'route_stops'::text AS seq_src
  FROM raw.busrteinfo WHERE route_id NOT IN (SELECT route_id FROM conflict)
  ORDER BY route_id, sn::int, station_nm
),
td AS (
  SELECT r.노선id AS route_id, row_number() OVER (PARTITION BY r.노선id ORDER BY r.노드순번::int)::int AS seq,
         r.노드id AS node_id, s.정류장명 AS name_on_route, 'tdata_route_node'::text AS seq_src
  FROM raw.tdata_route_node r JOIN raw.tdata_stop s ON s.정류장id = r.노드id AND s.가상정류장여부 <> '1'
  WHERE r.노선id IN (SELECT route_id FROM conflict)
)
SELECT * FROM rte UNION ALL SELECT * FROM td;
ALTER TABLE clean.bus_route_stop ADD PRIMARY KEY (route_id, seq), ADD FOREIGN KEY (route_id) REFERENCES clean.bus_route;
CREATE INDEX ON clean.bus_route_stop (node_id);

-- ---------- 정류장 ----------
-- 정류장 = 노선별 정류장 순서 · 정류장 위치 · 승하차 통계에 나오는 노드 ID(9자리)의 합집합.
-- ⚠️ 정류장 위치 busStopLocationXyInfo는 필드 이름이 뒤바뀌어 있다: STOPS_NO = 노드 ID, NODE_ID = ARS 번호.
-- 좌표 후보 넷(노선 경유 · 정류장 위치 · T-Data 정류장 맵핑좌표 · T-Data 노드정보) 중 나머지와의 거리 합이 가장 작은 것을 쓴다.
-- 넷이 대부분 같고(중앙값 0m), 수 km 튀는 값이 출처마다 몇 개씩 있어서 여럿이 맞는 쪽을 고르기 위해서다.
-- T-Data 정류장 정보는 원좌표(좌표X/Y)가 가끔 수 km 틀리고 맵핑좌표가 다른 출처와 맞아서 맵핑좌표를 쓴다
-- (사천고가앞 113900266: 원좌표만 14.8km 떨어짐). 정류장 위치 데이터도 같은 오류를 갖고 있다(원좌표와 같은 값).
DROP TABLE IF EXISTS clean.bus_stop CASCADE;
CREATE TABLE clean.bus_stop AS
WITH rte AS (   -- 노선 경유는 같은 노드가 노선마다 좌표 · 이름이 조금씩 다를 수 있다 → 가장 많이 나온 값
  SELECT DISTINCT ON (node_id) node_id, ars_id, station_nm, xcrd::float8 x, ycrd::float8 y
  FROM (SELECT node_id, ars_id, station_nm, xcrd, ycrd, count(*) OVER (PARTITION BY node_id, xcrd, ycrd) c FROM raw.busrteinfo) z
  ORDER BY node_id, c DESC, xcrd, ycrd
),
loc AS (SELECT stops_no AS node_id, node_id AS ars_id, stops_nm, stops_type, xcrd::float8 x, ycrd::float8 y FROM raw.busstoplocationxyinfo),
tds AS (SELECT 정류장id AS node_id, 정류장번호 AS ars_id, 정류장명 AS nm, 맵핑좌표x::float8 x, 맵핑좌표y::float8 y FROM raw.tdata_stop),
tnd AS (SELECT 노드id AS node_id, 좌표x::float8 x, 좌표y::float8 y FROM raw.tdata_node),
card AS (SELECT DISTINCT ON (stops_id) stops_id AS node_id, stops_ars_no AS ars_id, regexp_replace(sbwy_stns_nm, '\(\d+\)$', '') AS nm
         FROM raw.cardbusstatisticsservicenew ORDER BY stops_id, use_ymd DESC),
ids AS (SELECT node_id FROM clean.bus_route_stop UNION SELECT node_id FROM loc UNION SELECT node_id FROM card),
cand AS (
  SELECT node_id, 'route_stops' src, 3 pri, ST_SetSRID(ST_MakePoint(x, y), 4326) g FROM rte
  UNION ALL SELECT node_id, 'stop_location', 2, ST_SetSRID(ST_MakePoint(x, y), 4326) FROM loc
  UNION ALL SELECT t.node_id, 'tdata_stop', 1, ST_SetSRID(ST_MakePoint(t.x, t.y), 4326) FROM tds t JOIN ids USING (node_id)
  UNION ALL SELECT t.node_id, 'tdata_node', 4, ST_SetSRID(ST_MakePoint(t.x, t.y), 4326) FROM tnd t JOIN ids USING (node_id)
),
scored AS (
  SELECT a.node_id, a.src, a.pri, a.g,
         coalesce(sum(ST_Distance(a.g::geography, b.g::geography)), 0) AS dsum,
         count(b.*) AS others, max(ST_Distance(a.g::geography, b.g::geography)) AS dmax
  FROM cand a LEFT JOIN cand b ON b.node_id = a.node_id AND b.src <> a.src
  GROUP BY a.node_id, a.src, a.pri, a.g
),
best AS (
  SELECT DISTINCT ON (node_id) node_id, src AS coord_src, g AS geom, others + 1 AS coord_n
  -- 거리 합은 1mm로 반올림해 비교한다: 같은 좌표인 후보끼리 부동소수점 끝자리로 갈리면 다시 돌릴 때마다 출처가 바뀐다
  FROM scored ORDER BY node_id, round(dsum::numeric, 3), pri
),
spread AS (SELECT node_id, round(max(dmax))::int AS coord_spread_m FROM scored GROUP BY node_id)
SELECT ids.node_id,
       coalesce(nullif(rte.ars_id, ''), nullif(loc.ars_id, ''), nullif(tds.ars_id, ''), nullif(card.ars_id, '')) AS ars_id,
       coalesce(nullif(loc.stops_nm, ''), nullif(tds.nm, ''), rte.station_nm, card.nm) AS name,
       loc.stops_type AS stop_type,
       best.geom, best.coord_src, best.coord_n, coalesce(spread.coord_spread_m, 0) AS coord_spread_m,
       rte.node_id IS NOT NULL AS on_route_stops, loc.node_id IS NOT NULL AS in_stop_location,
       tds.node_id IS NOT NULL AS in_tdata, card.node_id IS NOT NULL AS in_card_stats
FROM ids
LEFT JOIN rte USING (node_id) LEFT JOIN loc USING (node_id) LEFT JOIN tds USING (node_id) LEFT JOIN card USING (node_id)
LEFT JOIN best USING (node_id) LEFT JOIN spread USING (node_id);
ALTER TABLE clean.bus_stop ADD PRIMARY KEY (node_id);
ALTER TABLE clean.bus_stop ALTER COLUMN geom TYPE geometry(Point, 4326);
CREATE INDEX ON clean.bus_stop USING gist (geom);
CREATE INDEX ON clean.bus_stop (ars_id);
ALTER TABLE clean.bus_route_stop ADD FOREIGN KEY (node_id) REFERENCES clean.bus_stop;

-- ---------- 노선 선 모양 ----------
-- T-Data 노선별 경유노드(정류장 + 교차로 노드, 노드순번 순서) → T-Data 노드정보 좌표를 이은 선.
ALTER TABLE clean.bus_route ADD COLUMN geom geometry(LineString, 4326), ADD COLUMN shape_nodes int, ADD COLUMN shape_missing_nodes int;
WITH pts AS (
  SELECT r.노선id AS route_id, r.노드순번::int AS ord, ST_SetSRID(ST_MakePoint(n.좌표x::float8, n.좌표y::float8), 4326) AS g
  FROM raw.tdata_route_node r LEFT JOIN raw.tdata_node n ON n.노드id = r.노드id
  WHERE r.사용여부 = '1'
), agg AS (
  SELECT route_id, ST_MakeLine(g ORDER BY ord) FILTER (WHERE g IS NOT NULL) AS line,
         count(*) AS n, count(*) FILTER (WHERE g IS NULL) AS miss
  FROM pts GROUP BY route_id
)
UPDATE clean.bus_route b SET geom = CASE WHEN ST_NPoints(agg.line) >= 2 THEN agg.line END,
       shape_nodes = agg.n, shape_missing_nodes = agg.miss
FROM agg WHERE agg.route_id = b.route_id;
CREATE INDEX ON clean.bus_route USING gist (geom);

-- ---------- 승하차 통계 노선 대응 ----------
-- 승하차 통계 RTE_ID(11110001 꼴)는 노선 목록과 다른 체계라 정류장 겹침으로 잇는다:
-- 통계 노선의 정류장 집합과 각 노선의 정류장 집합의 Jaccard 지수 + 이름 일치 가산점(같음 1 · 앞부분 같음 0.5)이 가장 큰 노선.
-- 같은 정류장을 도는 A/B 분기(110A · 110B)는 정류장이 거의 같아 이름(110A ↔ 110A고려대)이 가른다.
DROP TABLE IF EXISTS clean.bus_card_route CASCADE;
CREATE TABLE clean.bus_card_route AS
WITH c AS (SELECT DISTINCT rte_id, rte_no, rte_nm, stops_id FROM raw.cardbusstatisticsservicenew),
cs AS (SELECT rte_id, min(rte_no) rte_no, min(rte_nm) rte_nm, count(DISTINCT stops_id) n FROM c GROUP BY rte_id),
rs AS (SELECT route_id, count(DISTINCT node_id) n FROM clean.bus_route_stop GROUP BY route_id),
inter AS (
  SELECT c.rte_id, s.route_id, count(DISTINCT c.stops_id) AS k
  FROM c JOIN clean.bus_route_stop s ON s.node_id = c.stops_id GROUP BY 1, 2
),
scored AS (
  SELECT cs.rte_id, cs.rte_no, cs.rte_nm, i.route_id, b.name,
         round(i.k::numeric / (cs.n + rs.n - i.k), 3) AS jaccard,
         CASE WHEN b.name = cs.rte_no THEN 1 WHEN b.name LIKE cs.rte_no || '%' OR cs.rte_no LIKE b.name || '%' THEN 0.5 ELSE 0 END AS name_score
  FROM cs JOIN inter i USING (rte_id) JOIN rs USING (route_id) JOIN clean.bus_route b USING (route_id)
)
-- 이름이 전혀 안 맞으면(name_score 0) 붙이지 않고 후보만 남긴다: 급행605 → 605(J 0.17), 8773구산퇴 → 8773출근 같은 오답이 나와서.
SELECT cs.rte_id AS card_rte_id, cs.rte_no, cs.rte_nm,
       CASE WHEN x.name_score > 0 THEN x.route_id END AS route_id,
       x.route_id AS cand_route_id, x.name AS cand_route_name, x.jaccard, x.name_score
FROM cs LEFT JOIN LATERAL (
  SELECT * FROM scored s WHERE s.rte_id = cs.rte_id ORDER BY s.jaccard + s.name_score DESC, s.jaccard DESC LIMIT 1
) x ON true;
ALTER TABLE clean.bus_card_route ADD PRIMARY KEY (card_rte_id);

COMMIT;
