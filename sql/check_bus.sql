-- 버스 정제 점검. 결과는 data/checks/bus.txt (scripts/db.py check bus).
\pset footer off
\echo '# 표 크기'
SELECT (SELECT count(*) FROM clean.bus_route) AS 노선, (SELECT count(*) FROM clean.bus_route WHERE has_stops) AS 정류장있는노선,
       (SELECT count(*) FROM clean.bus_stop) AS 정류장, (SELECT count(*) FROM clean.bus_route_stop) AS 노선별정류장,
       (SELECT count(*) FROM raw.busrteinfo) AS 원본노선경유행;
SELECT seq_src AS 순서출처, count(DISTINCT route_id) AS 노선, count(*) AS 행 FROM clean.bus_route_stop GROUP BY 1;
SELECT coalesce(route_type_nm, '(T-Data 없음)') AS 유형, count(*) FROM clean.bus_route GROUP BY 1 ORDER BY 2 DESC;

\echo '# 완료 기준 1: 노선별 정류장 → 좌표 있는 정류장 (조사 때 정류장 위치 데이터만으로 85.4%)'
SELECT count(*) AS 행, count(*) FILTER (WHERE s.geom IS NOT NULL) AS 좌표있음,
       round(100.0 * count(*) FILTER (WHERE s.geom IS NOT NULL) / count(*), 2) AS "%",
       count(DISTINCT rs.node_id) AS 정류장, count(DISTINCT rs.node_id) FILTER (WHERE s.in_stop_location) AS 정류장위치데이터에있음
FROM clean.bus_route_stop rs LEFT JOIN clean.bus_stop s USING (node_id);

\echo '# 완료 기준 2: 승하차 통계 정류장 → 노선별 정류장 (조사 때 99.3%)'
WITH c AS (SELECT DISTINCT stops_id FROM raw.cardbusstatisticsservicenew)
SELECT count(*) AS 통계정류장, count(*) FILTER (WHERE EXISTS (SELECT 1 FROM clean.bus_route_stop r WHERE r.node_id = c.stops_id)) AS 노선에있음,
       round(100.0 * count(*) FILTER (WHERE EXISTS (SELECT 1 FROM clean.bus_route_stop r WHERE r.node_id = c.stops_id)) / count(*), 2) AS "%",
       count(*) FILTER (WHERE EXISTS (SELECT 1 FROM clean.bus_stop s WHERE s.node_id = c.stops_id AND s.geom IS NOT NULL)) AS 좌표있음
FROM c;

\echo '# 정류장 좌표: 고른 출처 · 출처끼리 어긋난 정도'
SELECT coord_src AS 좌표출처, coord_n AS 후보수, count(*) FROM clean.bus_stop GROUP BY 1, 2 ORDER BY 1, 2;
SELECT count(*) FILTER (WHERE coord_spread_m > 50) AS "출처차 50m넘음", count(*) FILTER (WHERE coord_spread_m > 300) AS "300m넘음",
       count(*) FILTER (WHERE geom IS NULL) AS 좌표없음,
       count(*) FILTER (WHERE NOT (ST_Y(geom) BETWEEN 37.4 AND 37.7 AND ST_X(geom) BETWEEN 126.7 AND 127.2)) AS 서울범위밖
FROM clean.bus_stop;
SELECT node_id, name, coord_src, coord_n, coord_spread_m AS 출처차m FROM clean.bus_stop WHERE coord_spread_m > 300 ORDER BY coord_spread_m DESC;

\echo '# 노선 선 모양 (T-Data 경유노드)'
SELECT count(*) FILTER (WHERE has_stops) AS 정류장있는노선, count(*) FILTER (WHERE has_stops AND geom IS NOT NULL) AS 선있음,
       sum(shape_missing_nodes) AS 좌표없는노드,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY ST_Length(geom::geography) / 1000 / nullif(length_km, 0))::numeric, 3) AS "선길이/노선거리 중앙값",
       count(*) FILTER (WHERE abs(ST_Length(geom::geography) / 1000 / nullif(length_km, 0) - 1) > 0.1) AS "10%넘게다름"
FROM clean.bus_route;
SELECT route_id, name FROM clean.bus_route WHERE has_stops AND geom IS NULL;
\echo '정류장 ↔ 자기 노선 선 거리(m). 100m 넘는 것은 대부분 경유 정류장 데이터와 T-Data 선이 다른 길(우회 · 개편)'
WITH d AS (SELECT ST_Distance(s.geom::geography, b.geom::geography) AS m
           FROM clean.bus_route_stop rs JOIN clean.bus_stop s USING (node_id) JOIN clean.bus_route b USING (route_id)
           WHERE b.geom IS NOT NULL AND s.geom IS NOT NULL)
SELECT count(*) AS 행, round(percentile_cont(0.5) WITHIN GROUP (ORDER BY m)::numeric, 1) AS 중앙값,
       round(percentile_cont(0.99) WITHIN GROUP (ORDER BY m)::numeric) AS p99, round(max(m)) AS 최대,
       count(*) FILTER (WHERE m > 100) AS "100m넘음" FROM d;
SELECT rs.route_id, b.name AS 노선, rs.seq, rs.node_id, s.name AS 정류장, s.coord_src, round(ST_Distance(s.geom::geography, b.geom::geography)) AS m,
       EXISTS (SELECT 1 FROM raw.tdata_route_node t WHERE t.노선id = rs.route_id AND t.노드id = rs.node_id) AS 선에있는노드
FROM clean.bus_route_stop rs JOIN clean.bus_stop s USING (node_id) JOIN clean.bus_route b USING (route_id)
WHERE ST_Distance(s.geom::geography, b.geom::geography) > 100 ORDER BY m DESC;

\echo '# 승하차 통계 노선 → 노선 (정류장 겹침 Jaccard + 이름)'
SELECT count(*) AS 통계노선, count(route_id) AS 붙음, round(100.0 * count(route_id) / count(*), 1) AS "%",
       count(*) FILTER (WHERE route_id IS NOT NULL AND jaccard >= 0.8) AS "붙은것중 J≥0.8",
       count(*) FILTER (WHERE route_id IS NOT NULL AND jaccard < 0.5) AS "붙은것중 J<0.5"
FROM clean.bus_card_route;
\echo '안 붙인 것(후보와 점수)'
SELECT card_rte_id, rte_no, cand_route_name, jaccard, name_score FROM clean.bus_card_route WHERE route_id IS NULL ORDER BY rte_no;
\echo '붙은 것 중 Jaccard 0.8 미만'
SELECT card_rte_id, rte_no, cand_route_name, jaccard FROM clean.bus_card_route WHERE route_id IS NOT NULL AND jaccard < 0.8 ORDER BY jaccard;
\echo 'A/B 분기'
SELECT card_rte_id, rte_no, cand_route_name, jaccard FROM clean.bus_card_route WHERE rte_no ~ '[AB]$' ORDER BY rte_no;
\echo '같은 노선에 통계 노선 둘 이상이 붙은 것'
SELECT route_id, cand_route_name, string_agg(rte_no || '(' || jaccard || ')', ', ') FROM clean.bus_card_route
WHERE route_id IS NOT NULL GROUP BY 1, 2 HAVING count(*) > 1;
