-- 도로 정제 점검. 결과는 data/checks/road.txt (scripts/db.py check road).
\pset footer off
\echo '# 완료 기준: 링크 5,337개 전부 선 모양(점 2개 이상)'
SELECT count(*) AS 링크, count(*) FILTER (WHERE geom IS NOT NULL AND ST_NPoints(geom) >= 2) AS 선있음,
       count(*) FILTER (WHERE road_name IS NOT NULL) AS 이름있음, count(*) FILTER (WHERE std_link_ids IS NOT NULL) AS 표준링크있음
FROM clean.road_link;
SELECT shape_src AS 선출처, count(*) AS 링크, min(shape_points) AS 점최소, percentile_cont(0.5) WITHIN GROUP (ORDER BY shape_points) AS 점중앙,
       max(shape_points) AS 점최대 FROM clean.road_link GROUP BY 1;

\echo '# 길이(m)'
SELECT min(length_m) AS 최소, round(percentile_cont(0.5) WITHIN GROUP (ORDER BY length_m)) AS 중앙, max(length_m) AS 최대,
       count(*) FILTER (WHERE length_m < 10) AS "10m미만", sum(length_m) / 1000 AS 합계km
FROM clean.road_link;

\echo '# 좌표 범위: 서울(위도 37.4 ~ 37.7, 경도 126.7 ~ 127.2) 밖으로 나간 링크'
SELECT count(*) AS 링크, count(*) FILTER (WHERE NOT ST_Within(geom, ST_MakeEnvelope(126.7, 37.4, 127.2, 37.7, 4326))) AS 범위밖
FROM clean.road_link;
SELECT link_id, road_name, start_node_nm, end_node_nm, ST_AsText(ST_StartPoint(geom)) AS 시작점 FROM clean.road_link
WHERE NOT ST_Within(geom, ST_MakeEnvelope(126.7, 37.4, 127.2, 37.7, 4326));

\echo '# 이어짐 검산: 같은 도로축 · 방향에서 순번 n 링크의 끝점 ↔ 순번 n+1 링크의 시작점 거리(m)'
\echo '  (선 방향이 뒤집혔거나 좌표가 틀리면 여기서 크게 나온다. 같은 순번에 갈래가 둘이면 가까운 쪽)'
\echo '  2026-12-06 확인: 50m 넘는 42곳은 노드명으로 보면 축 중간에 링크가 빠진 곳(천중로 천일초교 ~ 천동초교입구 등)이고,'
\echo '  위례순환로(548)는 축 순번이 링크 방향과 거꾸로 매겨져 있다. 링크 선 자체가 뒤집힌 것은 없다.'
WITH p AS (
  SELECT a.link_id, a.axis_cd, a.axis_dir, a.link_seq,
         min(ST_Distance(ST_EndPoint(a.geom)::geography, ST_StartPoint(b.geom)::geography)) AS m
  FROM clean.road_link a JOIN clean.road_link b
    ON b.axis_cd = a.axis_cd AND b.axis_dir = a.axis_dir AND b.link_seq = a.link_seq + 1
  GROUP BY 1, 2, 3, 4
)
SELECT count(*) AS 이음, round(percentile_cont(0.5) WITHIN GROUP (ORDER BY m)::numeric, 1) AS 중앙,
       round(percentile_cont(0.95) WITHIN GROUP (ORDER BY m)::numeric, 1) AS p95, round(max(m)) AS 최대,
       count(*) FILTER (WHERE m > 50) AS "50m넘음" FROM p;
WITH p AS (
  SELECT a.link_id, a.axis_cd, a.axis_dir, a.link_seq, a.shape_src,
         min(ST_Distance(ST_EndPoint(a.geom)::geography, ST_StartPoint(b.geom)::geography)) AS m
  FROM clean.road_link a JOIN clean.road_link b
    ON b.axis_cd = a.axis_cd AND b.axis_dir = a.axis_dir AND b.link_seq = a.link_seq + 1
  GROUP BY 1, 2, 3, 4, 5
)
SELECT p.axis_cd, x.name AS 도로, p.axis_dir, p.link_seq, p.link_id, p.shape_src, round(p.m) AS m
FROM p JOIN clean.road_axis x USING (axis_cd) WHERE p.m > 50 ORDER BY round(p.m) DESC, p.link_id LIMIT 30;

\echo '# 다른 데이터의 link_id → 링크'
WITH t AS (
  SELECT '실시간 소통 TrafficInfo' AS src, link_id FROM raw.rt_trafficinfo
  UNION ALL SELECT '실시간 돌발 AccInfo', link_id FROM raw.rt_accinfo
  UNION ALL SELECT 'T-Data 1시간 소통(링크 수)', 링크id FROM (SELECT DISTINCT 링크id FROM raw.tdata_link_speed_1h) z
  UNION ALL SELECT '표준링크 매핑 SRVC_LINK_ID(링크 수)', srvc_link_id FROM (SELECT DISTINCT srvc_link_id FROM raw.trafficmlrdlinkinfo) z
)
SELECT src AS 데이터, count(*) AS 행, count(*) FILTER (WHERE EXISTS (SELECT 1 FROM clean.road_link r WHERE r.link_id = t.link_id)) AS 붙음,
       string_agg(link_id, ', ') FILTER (WHERE NOT EXISTS (SELECT 1 FROM clean.road_link r WHERE r.link_id = t.link_id)) AS 안붙은것
FROM t GROUP BY src ORDER BY src;

\echo '# 실시간 돌발 좌표 ↔ 자기 링크 거리(m)'
SELECT a.acc_id, a.link_id, round(ST_Distance(
         ST_Transform(ST_SetSRID(ST_MakePoint(a.grs80tm_x::float8, a.grs80tm_y::float8), 5181), 4326)::geography, r.geom::geography)) AS m
FROM raw.rt_accinfo a JOIN clean.road_link r USING (link_id) ORDER BY m DESC;

\echo '# 교통량 지점 ↔ 가장 가까운 링크 거리(m)'
SELECT count(*) AS 지점, round(percentile_cont(0.5) WITHIN GROUP (ORDER BY m)::numeric, 1) AS 중앙, round(max(m)) AS 최대,
       count(*) FILTER (WHERE m > 100) AS "100m넘음"
FROM (SELECT s.spot_num, (SELECT ST_Distance(s.geom::geography, r.geom::geography) FROM clean.road_link r ORDER BY r.geom <-> s.geom LIMIT 1) AS m
      FROM clean.road_spot s) z;
SELECT s.spot_num, s.name, round(ST_Y(s.geom)::numeric, 5) AS lat, round(ST_X(s.geom)::numeric, 5) AS lon,
       round((SELECT ST_Distance(s.geom::geography, r.geom::geography) FROM clean.road_link r ORDER BY r.geom <-> s.geom LIMIT 1)) AS 가까운링크m
FROM clean.road_spot s WHERE s.spot_num IN ('A-01', 'A-02', 'A-03');
