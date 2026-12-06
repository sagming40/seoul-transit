-- 도로 축 · 링크 · 링크 선 모양 · 교통량 지점. raw → clean. 점검은 sql/check_road.sql.
-- 좌표는 GRS80 TM = EPSG:5181(data-inventory 3장) → ST_Transform으로 위경도(4326).
\set ON_ERROR_STOP 1
BEGIN;
CREATE SCHEMA IF NOT EXISTS clean;

-- ---------- 도로 축 ----------
DROP TABLE IF EXISTS clean.road_axis CASCADE;
CREATE TABLE clean.road_axis AS
SELECT i.axis_cd, i.axis_name AS name, i.road_div_cd, d.road_div_nm, f.func_code, f.func_nm
FROM raw.roadinfo i
LEFT JOIN raw.roaddivinfo d ON d.road_div_cd = i.road_div_cd
LEFT JOIN raw.roadfunctypeinfo f ON f.road_code = i.axis_cd;
ALTER TABLE clean.road_axis ADD PRIMARY KEY (axis_cd);

-- ---------- 링크 ----------
-- 링크 목록 = 도로별 링크 LinkWithLoad(5,337, 링크마다 축 · 방향 · 순번 하나).
-- 동부간선도로(124) 하행은 같은 순번에 링크가 둘인 곳이 8군데다(나란한 두 갈래) → 순번은 링크의 키가 아니다.
-- 링크 이름(도로명 · 시작/종료 노드명 · 방향 · 도로구분)은 T-Data 1시간 소통정보에서 링크마다 하나씩 가져온다(5,118개).
DROP TABLE IF EXISTS clean.road_link CASCADE;
CREATE TABLE clean.road_link AS
WITH names AS (
  SELECT DISTINCT ON (링크id) 링크id AS link_id, 도로명 AS road_name, 시작노드명 AS start_node_nm, 종료노드명 AS end_node_nm,
         도로방향구분명 AS dir_nm, 도로구분명 AS road_class_nm
  FROM raw.tdata_link_speed_1h ORDER BY 링크id, 기준일 DESC
)
SELECT l.link_id, l.axis_cd, l.axis_dir, l.link_seq::int AS link_seq,
       n.road_name, n.start_node_nm, n.end_node_nm, n.road_class_nm
FROM raw.linkwithload l LEFT JOIN names n ON n.link_id = l.link_id;
ALTER TABLE clean.road_link ADD PRIMARY KEY (link_id), ADD FOREIGN KEY (axis_cd) REFERENCES clean.road_axis;

-- ---------- 링크 선 모양 ----------
-- 1) 서비스링크 보간점 trafficSvcLinkInfo. ⚠️ 끝 10,895행은 서버에서부터 빈 행(link_id 없음) → 버린다.
-- 2) 보간점이 없는 링크 244개는 돌발 링크 Vertex LinkVerInfo(링크마다 1회 호출, download.py)로 채운다. 두 출처는 겹치지 않는다.
ALTER TABLE clean.road_link ADD COLUMN geom geometry(LineString, 4326), ADD COLUMN shape_src text, ADD COLUMN shape_points int;
WITH v AS (
  SELECT link_id, ver_seq::int AS seq, trim(grs80tm_x)::float8 AS x, trim(grs80tm_y)::float8 AS y, 'svc_link_vertex' AS src
  FROM raw.trafficsvclinkinfo WHERE link_id IS NOT NULL
  UNION ALL
  SELECT link_id, ver_seq::int, trim(grs80tm_x)::float8, trim(grs80tm_y)::float8, 'acc_link_vertex'
  FROM raw.linkverinfo_missing
  WHERE link_id NOT IN (SELECT link_id FROM raw.trafficsvclinkinfo WHERE link_id IS NOT NULL)
), g AS (
  SELECT link_id, min(src) AS src, count(*) AS n,
         ST_Transform(ST_SetSRID(ST_MakeLine(ST_MakePoint(x, y) ORDER BY seq), 5181), 4326) AS line
  FROM v GROUP BY link_id
)
UPDATE clean.road_link r SET geom = g.line, shape_src = g.src, shape_points = g.n
FROM g WHERE g.link_id = r.link_id;
ALTER TABLE clean.road_link ADD COLUMN length_m numeric;
UPDATE clean.road_link SET length_m = round(ST_Length(geom::geography)::numeric, 1) WHERE geom IS NOT NULL;
CREATE INDEX ON clean.road_link USING gist (geom);

-- 국가 표준링크 매핑(서비스링크 1개 ↔ 표준링크 여러 개, 순서대로)
ALTER TABLE clean.road_link ADD COLUMN std_link_ids text[];
UPDATE clean.road_link r SET std_link_ids = m.ids
FROM (SELECT srvc_link_id, array_agg(std_link_id ORDER BY std_link_num::int) ids FROM raw.trafficmlrdlinkinfo GROUP BY 1) m
WHERE m.srvc_link_id = r.link_id;

-- ---------- 교통량 지점 ----------
DROP TABLE IF EXISTS clean.road_spot CASCADE;
CREATE TABLE clean.road_spot AS
SELECT spot_num, spot_nm AS name,
       ST_Transform(ST_SetSRID(ST_MakePoint(trim(grs80tm_x)::float8, trim(grs80tm_y)::float8), 5181), 4326)::geometry(Point, 4326) AS geom
FROM raw.spotinfo;
ALTER TABLE clean.road_spot ADD PRIMARY KEY (spot_num);

COMMIT;
