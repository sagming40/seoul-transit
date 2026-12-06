-- 역 연결표 점검: 데이터마다 몇 % 붙는지, 안 붙는 것 예. 결과는 data/checks/subway.txt (scripts/db.py check).
\pset footer off
\echo '# 역 기준표'
SELECT count(*) AS 역, count(DISTINCT name_norm) AS 역명, count(DISTINCT line_num) AS 노선,
       count(*) FILTER (WHERE geom IS NULL) AS 좌표없음,
       count(*) FILTER (WHERE NOT (lat BETWEEN 37.4 AND 37.7 AND lon BETWEEN 126.7 AND 127.2)) AS 서울범위밖
FROM clean.subway_station;
SELECT coord_src AS 좌표출처, count(*) FROM clean.subway_station GROUP BY 1 ORDER BY 2 DESC;
SELECT line_num AS 노선, count(*) AS 역, count(*) FILTER (WHERE NOT (lat BETWEEN 37.4 AND 37.7 AND lon BETWEEN 126.7 AND 127.2)) AS 서울범위밖
FROM clean.subway_station GROUP BY 1 ORDER BY 1;

\echo '# 데이터별 연결 (행 기준)'
WITH t AS (
  SELECT '역 좌표 subwayStationMaster (노선 구간명, 역명)' AS src, bldn_id || ' ' || route || ' ' || bldn_nm AS k,
         coalesce((SELECT station_cd FROM clean.subway_station WHERE station_cd = bldn_id), clean.subway_station_cd(route, bldn_nm)) AS cd
  FROM raw.subwaystationmaster
  UNION ALL SELECT '역별 승하차 CardSubwayStatsNew (노선, 역명)', sbwy_rout_ln_nm || ' ' || sbwy_stns_nm,
         clean.subway_station_cd(sbwy_rout_ln_nm, sbwy_stns_nm) FROM raw.cardsubwaystatsnew
  UNION ALL SELECT '역 주소 StationAdresTelno (노선, 역명)', sbwy_rout_ln || ' ' || sbwy_stns_nm,
         clean.subway_station_cd(sbwy_rout_ln, sbwy_stns_nm) FROM raw.stationadrestelno
  UNION ALL SELECT '첫차·막차 SUBW_CD', subw_cd || ' ' || sttn,
         (SELECT station_cd FROM clean.subway_station WHERE station_cd = subw_cd) FROM raw.searchfirstandlasttrainbylineservicenew
  UNION ALL SELECT '역명 유래 SUBW_ID', subw_id || ' ' || sttn,
         (SELECT station_cd FROM clean.subway_station WHERE station_cd = subw_id) FROM raw.tbseoulmetrostorigin
  UNION ALL SELECT 'T-Data 지하철역_GEOM (노선 구간명, 역명)', 호선명칭 || ' ' || 역한글명칭,
         clean.subway_station_cd(호선명칭, 역한글명칭) FROM raw.tdata_subway_geom
  UNION ALL SELECT '실시간 statnId', statn_id || ' ' || statn_nm, station_cd FROM clean.subway_rt_station
)
SELECT src AS 데이터, count(*) AS 행, count(cd) AS 붙음, round(100.0 * count(cd) / count(*), 1) AS "%",
       string_agg(k, ' / ') FILTER (WHERE cd IS NULL) AS 안붙은것
FROM t GROUP BY src ORDER BY src;

\echo '# 역 시설 (노선 없음 → 역명만)'
WITH f AS (
  SELECT 'tbTraficElvtr' AS src, sbwy_stn_nm AS nm FROM raw.tbtraficelvtr
  UNION ALL SELECT 'tbTraficEntrcLft', sbwy_stn_nm FROM raw.tbtraficentrclft
  UNION ALL SELECT 'tbTraficUndpass', sbwy_stn_nm FROM raw.tbtraficundpass
), m AS (
  SELECT src, nm, EXISTS (SELECT 1 FROM clean.subway_station s WHERE s.name_norm = coalesce(
           (SELECT name_norm FROM clean.subway_name_alias WHERE alias_norm = clean.norm_name(nm) AND line_num IS NULL), clean.norm_name(nm))) AS ok
  FROM f
)
SELECT src AS 데이터, count(*) AS 행, count(*) FILTER (WHERE ok) AS 붙음, round(100.0 * count(*) FILTER (WHERE ok) / count(*), 1) AS "%",
       string_agg(DISTINCT nm, ' / ') FILTER (WHERE NOT ok) AS 안붙은역명
FROM m GROUP BY src ORDER BY src;

\echo '# 이름으로 붙인 것의 좌표 검산: 원본 좌표 ↔ 붙은 역 좌표 거리(m)'
WITH t AS (
  SELECT 'subwayStationMaster' AS src, ST_SetSRID(ST_MakePoint(lot::float8, lat::float8), 4326) AS g,
         clean.subway_station_cd(route, bldn_nm) AS cd FROM raw.subwaystationmaster
  UNION ALL SELECT 'T-Data 지하철역_GEOM', ST_SetSRID(ST_MakePoint(환승역x좌표::float8, 환승역y좌표::float8), 4326),
         clean.subway_station_cd(호선명칭, 역한글명칭) FROM raw.tdata_subway_geom
)
SELECT src AS 데이터, count(*) AS 행, round(max(ST_Distance(t.g::geography, s.geom::geography))) AS 최대,
       count(*) FILTER (WHERE ST_Distance(t.g::geography, s.geom::geography) > 300) AS "300m넘음"
FROM t JOIN clean.subway_station s ON s.station_cd = t.cd GROUP BY 1;

\echo '# 실시간 ID가 있는 노선의 역 중 statnId를 아는 역 수 (실시간 스냅샷 한 장 기준이라 낮다)'
SELECT s.line_num AS 노선, count(*) AS 역, count(r.cd) AS 실시간id
FROM clean.subway_station s JOIN clean.subway_line l ON l.line_num = s.line_num
LEFT JOIN (SELECT DISTINCT station_cd AS cd FROM clean.subway_rt_station) r ON r.cd = s.station_cd
WHERE l.rt_subway_id IS NOT NULL GROUP BY 1 ORDER BY 1;
