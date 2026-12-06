-- 지하철역 주변 보행 시설: 연계 지하도 노드 · 링크, 엘리베이터, 출입구 리프트. raw → clean. 점검은 sql/check_facility.sql.
-- 10_subway.sql(clean.subway_station · subway_name_alias · norm_name) 다음에 돌린다.
--
-- 세 데이터는 한 보행망이다: 지하도 데이터(tbTraficUndpass)가 노드 3,491 + 링크 3,072이고,
-- 엘리베이터 552 · 리프트 83은 그 노드 중 ELVT = 1 · LIFT = 1 인 것과 ID · 좌표가 같다(2026-12-06 실측).
-- 좌표는 이미 WKT 위경도(4326)다. NODE_TYPE_CD(0 · 1 · 2) · LNKG_TYPE_CD(1000 · 1011 · 1111)의 뜻은 명세에 없어 코드 그대로 둔다.
-- 역 코드 SBWY_STN_CD는 자체 체계(299개, 역명과 1:1)라 역명 + 거리로 역 기준표에 잇는다.
\set ON_ERROR_STOP 1
BEGIN;

-- ---------- 보행망 노드 ----------
-- 시설 역 코드(SBWY_STN_CD)가 틀린 노드가 있다(2026-12-06 실측): 창신(270) 노드 30개 중 23개는 신당역 바로 옆이고
-- 신당(280) 링크에만 이어진다(신당은 노드가 0개), 사당(124) 노드 1개는 노량진, 금천구청(91) 노드 6개 중 4개는 독산역 옆.
-- → 원본 코드는 fac_stn_cd 로 두고, 노드마다 가장 가까운 역(이름 기준)을 따로 붙인다. 역 연결은 이쪽을 쓴다.
DROP TABLE IF EXISTS clean.subway_ped_node CASCADE;
CREATE TABLE clean.subway_ped_node AS
SELECT split_part(node_id, '.', 1) AS node_id, sbwy_stn_cd AS fac_stn_cd, sbwy_stn_nm AS fac_stn_nm, node_type_cd,
       elvt = '1' AS is_elevator, lift = '1' AS is_lift, sgg_nm, emd_nm,
       ST_GeomFromText(node_wkt, 4326)::geometry(Point, 4326) AS geom
FROM raw.tbtraficundpass WHERE node_type = 'NODE';
ALTER TABLE clean.subway_ped_node ADD PRIMARY KEY (node_id);
CREATE INDEX ON clean.subway_ped_node USING gist (geom);
ALTER TABLE clean.subway_ped_node ADD COLUMN stn_name_norm text, ADD COLUMN stn_m numeric;
UPDATE clean.subway_ped_node n SET stn_name_norm = s.name_norm, stn_m = s.m
FROM (SELECT n2.node_id, x.name_norm, x.m FROM clean.subway_ped_node n2, LATERAL (
        SELECT s.name_norm, round(ST_Distance(s.geom::geography, n2.geom::geography)) AS m
        FROM clean.subway_station s ORDER BY s.geom <-> n2.geom LIMIT 1) x) s
WHERE s.node_id = n.node_id;

-- ---------- 보행망 링크 ----------
-- 시작 · 끝 노드(BGNG/END_LNKG_ID)가 노드 표에 없는 링크도 있다 → FK 없이 두고 점검에서 센다.
-- 링크도 노드와 같은 이유로 가장 가까운 역(선 가운데 점 기준)을 따로 붙인다.
DROP TABLE IF EXISTS clean.subway_ped_link CASCADE;
CREATE TABLE clean.subway_ped_link AS
SELECT split_part(lnkg_id, '.', 1) AS link_id, sbwy_stn_cd AS fac_stn_cd, sbwy_stn_nm AS fac_stn_nm, lnkg_type_cd AS link_type_cd,
       split_part(bgng_lnkg_id, '.', 1) AS from_node_id, split_part(end_lnkg_id, '.', 1) AS to_node_id,
       nullif(lnkg_len, '')::numeric AS length_m_src,
       ST_GeomFromText(lnkg_wkt, 4326)::geometry(LineString, 4326) AS geom
FROM raw.tbtraficundpass WHERE node_type = 'LINK';
ALTER TABLE clean.subway_ped_link ADD PRIMARY KEY (link_id);
CREATE INDEX ON clean.subway_ped_link USING gist (geom);
ALTER TABLE clean.subway_ped_link ADD COLUMN stn_name_norm text, ADD COLUMN stn_m numeric;
UPDATE clean.subway_ped_link l SET stn_name_norm = s.name_norm, stn_m = s.m
FROM (SELECT l2.link_id, x.name_norm, x.m FROM clean.subway_ped_link l2, LATERAL (
        SELECT s.name_norm, round(ST_Distance(s.geom::geography, ST_LineInterpolatePoint(l2.geom, 0.5)::geography)) AS m
        FROM clean.subway_station s ORDER BY s.geom <-> ST_LineInterpolatePoint(l2.geom, 0.5) LIMIT 1) x) s
WHERE s.link_id = l.link_id;

-- ---------- 시설 데이터의 역 → 역 기준표 ----------
-- 시설 역마다 중심을 잡고, 같은 역명인 역 중 중심에서 1km 안에 있는 역을 모두(환승역이면 노선마다) 붙인다.
-- 중심은 가장 가까운 역 이름이 시설 역명과 같은 노드 · 링크로 잡는다(코드가 틀린 노드를 빼려고). 그런 게 없으면 전부.
-- 같은 이름이 멀리 떨어진 다른 역(양평: 5호선 ↔ 경의중앙 53km)은 거리로 걸러진다.
DROP TABLE IF EXISTS clean.subway_facility_stn CASCADE;
CREATE TABLE clean.subway_facility_stn AS
WITH g AS (
  SELECT fac_stn_cd, fac_stn_nm, geom, stn_name_norm, true AS is_node FROM clean.subway_ped_node
  UNION ALL SELECT fac_stn_cd, fac_stn_nm, geom, stn_name_norm, false FROM clean.subway_ped_link
), nm AS (
  SELECT DISTINCT ON (fac_stn_cd) fac_stn_cd, fac_stn_nm,
         coalesce((SELECT a.name_norm FROM clean.subway_name_alias a
                   WHERE a.alias_norm = clean.norm_name(fac_stn_nm) AND a.line_num IS NULL), clean.norm_name(fac_stn_nm)) AS name_norm
  FROM g ORDER BY fac_stn_cd
), n AS (
  SELECT nm.*,
         (SELECT count(*) FROM g WHERE g.fac_stn_cd = nm.fac_stn_cd AND g.is_node) AS nodes,
         (SELECT count(*) FROM g WHERE g.fac_stn_cd = nm.fac_stn_cd AND NOT g.is_node) AS links,
         (SELECT count(*) FROM g WHERE g.fac_stn_cd = nm.fac_stn_cd AND g.stn_name_norm IS DISTINCT FROM nm.name_norm) AS off_name,
         coalesce((SELECT ST_Centroid(ST_Collect(g.geom)) FROM g WHERE g.fac_stn_cd = nm.fac_stn_cd AND g.stn_name_norm = nm.name_norm),
                  (SELECT ST_Centroid(ST_Collect(g.geom)) FROM g WHERE g.fac_stn_cd = nm.fac_stn_cd)) AS center
  FROM nm
)
SELECT n.fac_stn_cd, n.fac_stn_nm, n.name_norm, n.nodes, n.links, n.off_name, n.center::geometry(Point, 4326) AS center,
       (SELECT array_agg(s.station_cd ORDER BY s.line_num) FROM clean.subway_station s
         WHERE s.name_norm = n.name_norm AND ST_DWithin(s.geom::geography, n.center::geography, 1000)) AS station_cds,
       (SELECT s.station_cd FROM clean.subway_station s WHERE s.name_norm = n.name_norm
         ORDER BY s.geom::geography <-> n.center::geography LIMIT 1) AS nearest_station_cd,
       (SELECT round(min(ST_Distance(s.geom::geography, n.center::geography))) FROM clean.subway_station s
         WHERE s.name_norm = n.name_norm) AS nearest_m
FROM n;
ALTER TABLE clean.subway_facility_stn ADD PRIMARY KEY (fac_stn_cd);
ALTER TABLE clean.subway_ped_node ADD FOREIGN KEY (fac_stn_cd) REFERENCES clean.subway_facility_stn;
ALTER TABLE clean.subway_ped_link ADD FOREIGN KEY (fac_stn_cd) REFERENCES clean.subway_facility_stn;

-- ---------- 엘리베이터 · 리프트 ----------
-- 원본 두 표는 보행 노드 중 ELVT = 1 · LIFT = 1 인 것과 ID · 좌표가 같다 → 따로 옮기지 않고 노드 표의 뷰로 둔다.
-- 원본 표와 같은지는 check_facility.sql 이 매번 다시 센다.
CREATE VIEW clean.subway_elevator AS SELECT * FROM clean.subway_ped_node WHERE is_elevator;
CREATE VIEW clean.subway_lift AS SELECT * FROM clean.subway_ped_node WHERE is_lift;

COMMIT;
