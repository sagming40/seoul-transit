-- 지하철 역 연결표. raw 스키마(scripts/db.py load) → clean 스키마.
-- 역 하나 = 노선별 역 목록(SearchSTNBySubwayLineInfo)의 STATION_CD 하나 = (역명, 운영 노선) 하나.
-- 다른 데이터는 코드가 맞으면 코드로, 아니면 (노선 별칭 → 운영 노선, 정규화 역명)으로 붙인다.
-- 근거와 실측은 docs/research/data-inventory.md 3장 · 5장.
\set ON_ERROR_STOP 1
BEGIN;
CREATE SCHEMA IF NOT EXISTS clean;

-- 역명 정규화: 괄호 내용 · 공백 제거, 끝의 "역" 제거(두 글자 이하는 그대로). joins.py norm_name과 같다.
CREATE OR REPLACE FUNCTION clean.norm_name(s text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN length(x) > 2 AND right(x, 1) = '역' THEN left(x, length(x) - 1) ELSE x END
  FROM (SELECT replace(regexp_replace(coalesce(s, ''), '\(.*?\)', '', 'g'), ' ', '') AS x) t $$;

-- 운영 노선 24개(노선별 역 목록 LINE_NUM 표기)와 실시간 subwayId.
-- subwayId는 실시간 위치의 subwayNm으로 확인(2026-12-06 스냅샷). 1094 신림선은 도착 데이터에만 있어 역명으로 확인.
DROP TABLE IF EXISTS clean.subway_line CASCADE;
CREATE TABLE clean.subway_line (line_num text PRIMARY KEY, rt_subway_id text UNIQUE);
INSERT INTO clean.subway_line VALUES
 ('01호선','1001'),('02호선','1002'),('03호선','1003'),('04호선','1004'),('05호선','1005'),('06호선','1006'),
 ('07호선','1007'),('08호선','1008'),('09호선','1009'),('경의선','1063'),('공항철도','1065'),('경춘선','1067'),
 ('수인분당선','1075'),('신분당선','1077'),('경강선','1081'),('우이신설경전철','1092'),('서해선','1093'),
 ('신림선','1094'),('GTX-A','1032'),
 ('인천선',NULL),('인천2호선',NULL),('용인경전철',NULL),('의정부경전철',NULL),('김포도시철도',NULL);

-- 노선 별칭: 다른 데이터가 쓰는 노선 이름(철도 구간 이름 포함) → 운영 노선.
-- 한 구간이 두 운영 노선에 걸치면 줄이 둘이고, 같은 역명이 둘 다에 있으면 priority가 작은 쪽을 쓴다.
DROP TABLE IF EXISTS clean.subway_line_alias CASCADE;
CREATE TABLE clean.subway_line_alias (alias text, line_num text REFERENCES clean.subway_line, priority int DEFAULT 1,
  PRIMARY KEY (alias, line_num));
INSERT INTO clean.subway_line_alias (alias, line_num, priority)
SELECT line_num, line_num, 1 FROM clean.subway_line
UNION ALL VALUES
 ('1호선','01호선',1),('경부선','01호선',1),('경원선','01호선',1),('경인선','01호선',1),('장항선','01호선',1),
 ('경원선','경의선',2),                           -- 용산 ~ 청량리 ~ 회기는 경의중앙선도 지난다
 ('2호선','02호선',1),('3호선','03호선',1),('일산선','03호선',1),
 ('4호선','04호선',1),('안산선','04호선',1),('안산선','수인분당선',2),('과천선','04호선',1),('진접선','04호선',1),
 ('5호선','05호선',1),('6호선','06호선',1),('7호선','07호선',1),('7호선(인천)','07호선',1),
 ('8호선','08호선',1),('별내선','08호선',1),
 ('9호선','09호선',1),('9호선(연장)','09호선',1),('9호선2~3단계','09호선',1),
 ('분당선','수인분당선',1),('수인선','수인분당선',1),
 ('경의중앙선','경의선',1),('중앙선','경의선',1),('중앙선','경춘선',2),
 ('경춘선','경의선',2),                           -- ITX-청춘이 용산까지 간다(실시간 경춘선 '용산')
 ('공항철도1호선','공항철도',1),('공항철도 1호선','공항철도',1),
 ('인천1호선','인천선',1),('신분당선(연장)','신분당선',1),('신분당선(연장2)','신분당선',1),
 ('에버라인선','용인경전철',1),('의정부선','의정부경전철',1),('우이신설선','우이신설경전철',1),
 ('김포골드라인','김포도시철도',1),('수도권 광역급행철도','GTX-A',1);

-- 역명 별칭: 데이터마다 다른 표기 → 기준 표기(노선별 역 목록, 정규화 후). 실측으로 안 맞은 것만 넣는다.
DROP TABLE IF EXISTS clean.subway_name_alias CASCADE;
-- line_num이 있으면 그 운영 노선에서만 쓴다(같은 표기가 다른 노선에선 다른 역일 때: 총신대입구 · 운정).
CREATE TABLE clean.subway_name_alias (alias_norm text NOT NULL, line_num text REFERENCES clean.subway_line,
  name_norm text NOT NULL, note text);
CREATE UNIQUE INDEX ON clean.subway_name_alias (alias_norm, coalesce(line_num, ''));
\ir subway_name_alias.sql

-- 역 기준표
DROP TABLE IF EXISTS clean.subway_station CASCADE;
CREATE TABLE clean.subway_station AS
SELECT s.station_cd, s.station_nm AS name, clean.norm_name(s.station_nm) AS name_norm, s.line_num, s.fr_code,
       s.station_nm_eng AS name_eng, NULL::float8 AS lat, NULL::float8 AS lon, NULL::text AS coord_src
FROM raw.searchstnbysubwaylineinfo s;
ALTER TABLE clean.subway_station ADD PRIMARY KEY (station_cd),
  ADD FOREIGN KEY (line_num) REFERENCES clean.subway_line, ADD UNIQUE (name_norm, line_num);

-- 좌표 1: 역 좌표(subwayStationMaster) BLDN_ID = STATION_CD
UPDATE clean.subway_station s SET lat = m.lat::float8, lon = m.lot::float8, coord_src = 'master_code'
FROM raw.subwaystationmaster m WHERE m.bldn_id = s.station_cd;
-- 좌표 2: 코드가 없으면 같은 역명 + 같은 운영 노선(별칭 경유)의 역 좌표
UPDATE clean.subway_station s SET lat = x.lat, lon = x.lon, coord_src = 'master_name_line'
FROM (SELECT DISTINCT ON (s.station_cd) s.station_cd, m.lat::float8 lat, m.lot::float8 lon
      FROM clean.subway_station s
      JOIN raw.subwaystationmaster m ON clean.norm_name(m.bldn_nm) = s.name_norm
      JOIN clean.subway_line_alias a ON a.alias = m.route AND a.line_num = s.line_num
      WHERE s.lat IS NULL ORDER BY s.station_cd, a.priority) x
WHERE x.station_cd = s.station_cd;
-- 좌표 3: 그래도 없으면 같은 역명의 역 좌표들이 500m 안에 모여 있을 때 그 평균(환승역 · 공용 구간)
UPDATE clean.subway_station s SET lat = x.lat, lon = x.lon, coord_src = 'master_name_near'
FROM (SELECT s.station_cd, avg(m.lat::float8) lat, avg(m.lot::float8) lon
      FROM clean.subway_station s JOIN raw.subwaystationmaster m ON clean.norm_name(m.bldn_nm) = s.name_norm
      WHERE s.lat IS NULL GROUP BY s.station_cd
      HAVING ST_Distance(ST_SetSRID(ST_MakePoint(min(m.lot::float8), min(m.lat::float8)), 4326)::geography,
                         ST_SetSRID(ST_MakePoint(max(m.lot::float8), max(m.lat::float8)), 4326)::geography) <= 500) x
WHERE x.station_cd = s.station_cd;
ALTER TABLE clean.subway_station ADD COLUMN geom geometry(Point, 4326);
UPDATE clean.subway_station SET geom = ST_SetSRID(ST_MakePoint(lon, lat), 4326) WHERE lat IS NOT NULL;
CREATE INDEX ON clean.subway_station USING gist (geom);

-- (노선 이름, 역명) → STATION_CD. 다른 데이터를 붙일 때 쓰는 함수.
-- 인자 이름에 p_를 붙인다: SQL 함수 안에서는 열 이름이 인자보다 먼저라 `name`이면 subway_station.name으로 읽힌다.
DROP FUNCTION IF EXISTS clean.subway_station_cd(text, text);
CREATE OR REPLACE FUNCTION clean.subway_station_cd(p_line text, p_name text) RETURNS text LANGUAGE sql STABLE AS $$
  SELECT s.station_cd
  FROM clean.subway_line_alias a
  JOIN clean.subway_station s ON s.line_num = a.line_num
   AND s.name_norm = coalesce((SELECT n.name_norm FROM clean.subway_name_alias n
                               WHERE n.alias_norm = clean.norm_name(p_name) AND (n.line_num = a.line_num OR n.line_num IS NULL)
                               ORDER BY n.line_num NULLS LAST LIMIT 1),
                              clean.norm_name(p_name))
  WHERE a.alias = trim(p_line)
  ORDER BY a.priority LIMIT 1 $$;

-- 실시간 statnId → STATION_CD. 받은 실시간 스냅샷에 나온 (ID, 역명) 쌍을 모은다 — 스냅샷이 늘면 채워진다.
DROP TABLE IF EXISTS clean.subway_rt_station CASCADE;
CREATE TABLE clean.subway_rt_station AS
WITH seen AS (
  SELECT subwayid, statnid id, statnnm nm FROM raw.rt_realtimeposition
  UNION SELECT subwayid, statntid, statntnm FROM raw.rt_realtimeposition
  UNION SELECT subwayid, statnid, statnnm FROM raw.rt_realtimestationarrival
  UNION SELECT subwayid, bstatnid, bstatnnm FROM raw.rt_realtimestationarrival
)
SELECT DISTINCT ON (seen.id) seen.id AS statn_id, seen.subwayid AS subway_id, seen.nm AS statn_nm,
       l.line_num, clean.subway_station_cd(l.line_num, seen.nm) AS station_cd
FROM seen LEFT JOIN clean.subway_line l ON l.rt_subway_id = seen.subwayid
WHERE seen.id ~ '^\d{10}$' AND seen.nm IS NOT NULL AND seen.nm <> ''
ORDER BY seen.id, seen.nm;
ALTER TABLE clean.subway_rt_station ADD PRIMARY KEY (statn_id);

COMMIT;
