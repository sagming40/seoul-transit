-- 역 시설 정제 점검. 결과는 data/checks/facility.txt (scripts/db.py check facility).
\pset footer off
\echo '# 표 크기'
SELECT (SELECT count(*) FROM clean.subway_facility_stn) AS 시설역, (SELECT count(*) FROM clean.subway_ped_node) AS 보행노드,
       (SELECT count(*) FROM clean.subway_ped_link) AS 보행링크, (SELECT count(*) FROM clean.subway_elevator) AS 엘리베이터,
       (SELECT count(*) FROM clean.subway_lift) AS 리프트;

\echo '# 시설 역 → 역 기준표'
SELECT count(*) AS 시설역, count(*) FILTER (WHERE station_cds IS NOT NULL) AS 붙음, sum(off_name) AS "코드 틀린 노드·링크",
       sum(cardinality(station_cds)) AS 붙은역합계, count(*) FILTER (WHERE cardinality(station_cds) > 1) AS 환승역,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY nearest_m)::numeric) AS "가까운역 중앙m", max(nearest_m) AS "최대m"
FROM clean.subway_facility_stn;
SELECT fac_stn_cd, fac_stn_nm, name_norm, nearest_station_cd, nearest_m, station_cds FROM clean.subway_facility_stn
WHERE station_cds IS NULL OR nearest_m > 300 ORDER BY nearest_m DESC NULLS FIRST;
\echo '같은 이름 다른 역 거르기 예: 양평 · 신촌'
SELECT f.fac_stn_nm, f.station_cds, (SELECT string_agg(s.station_cd || ' ' || s.line_num, ', ') FROM clean.subway_station s WHERE s.name_norm = f.name_norm) AS 같은이름역전부
FROM clean.subway_facility_stn f WHERE f.name_norm IN ('양평', '신촌', '서울');
\echo '붙은 역의 노선 분포(시설 데이터가 어느 노선 역인지)'
SELECT s.line_num AS 노선, count(*) FROM clean.subway_facility_stn f, unnest(f.station_cds) cd JOIN clean.subway_station s ON s.station_cd = cd
GROUP BY 1 ORDER BY 2 DESC;

\echo '# 엘리베이터 · 리프트 원본 표 = 보행 노드의 ELVT · LIFT 표시(뷰)와 같은가'
SELECT (SELECT count(*) FROM raw.tbtraficelvtr) AS "원본 엘리베이터",
       (SELECT count(*) FROM raw.tbtraficelvtr r JOIN clean.subway_elevator e ON e.node_id = split_part(r.node_id, '.', 1)
         WHERE ST_Equals(e.geom, ST_GeomFromText(r.node_wkt, 4326)) AND e.fac_stn_cd = r.sbwy_stn_cd) AS 일치,
       (SELECT count(*) FROM clean.subway_elevator) AS "뷰 엘리베이터",
       (SELECT count(*) FROM raw.tbtraficentrclft) AS "원본 리프트",
       (SELECT count(*) FROM raw.tbtraficentrclft r JOIN clean.subway_lift e ON e.node_id = split_part(r.node_id, '.', 1)
         WHERE ST_Equals(e.geom, ST_GeomFromText(r.node_wkt, 4326)) AND e.fac_stn_cd = r.sbwy_stn_cd) AS 일치,
       (SELECT count(*) FROM clean.subway_lift) AS "뷰 리프트";

\echo '# 시설 역 코드가 틀린 노드 · 링크(가장 가까운 역 이름 ≠ 시설 역명)'
\echo '  2026-12-06 확인: 창신(270) 노드 23개 = 신당역 옆(신당 280 링크에만 이어짐), 사당(124) 노드 1개 = 노량진, 금천구청(91) 노드 4 · 링크 5 = 독산역 옆.'
\echo '  이수 ↔ 총신대입구는 같은 환승역(7호선 이수 · 4호선 총신대입구)이라 코드가 틀린 게 아니다. 응암 ↔ 독바위 · 쌍문 ↔ 미아사거리 링크 1개씩은 역 사이 지하도로 보인다(판단).'
SELECT f.fac_stn_nm AS 시설역, x.kind AS 종류, x.stn_name_norm AS 가까운역, count(*), round(avg(x.stn_m)) AS "평균m"
FROM (SELECT 'node' AS kind, fac_stn_cd, stn_name_norm, stn_m FROM clean.subway_ped_node
      UNION ALL SELECT 'link', fac_stn_cd, stn_name_norm, stn_m FROM clean.subway_ped_link) x
JOIN clean.subway_facility_stn f USING (fac_stn_cd)
WHERE x.stn_name_norm IS DISTINCT FROM f.name_norm AND x.stn_m <= 300
GROUP BY 1, 2, 3 ORDER BY 4 DESC LIMIT 30;
\echo '  가까운 역이 300m 넘게 떨어진 노드 · 링크(역 밖 지하도 · 이름 별칭 차이는 여기서 본다)'
SELECT kind AS 종류, count(*), round(percentile_cont(0.5) WITHIN GROUP (ORDER BY stn_m)::numeric) AS 중앙m, max(stn_m) AS 최대m
FROM (SELECT 'node' AS kind, stn_m FROM clean.subway_ped_node UNION ALL SELECT 'link', stn_m FROM clean.subway_ped_link) z
WHERE stn_m > 300 GROUP BY 1;

\echo '# 보행 링크: 끝 노드가 있나, 선 끝점 ↔ 노드 거리, 원본 길이 ↔ 선 길이'
SELECT count(*) AS 링크,
       count(*) FILTER (WHERE fn.node_id IS NOT NULL AND tn.node_id IS NOT NULL) AS 양끝노드있음,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY ST_Distance(ST_StartPoint(l.geom)::geography, fn.geom::geography))::numeric, 2) AS "시작점↔노드 중앙m",
       round(max(least(ST_Distance(ST_StartPoint(l.geom)::geography, fn.geom::geography), ST_Distance(ST_EndPoint(l.geom)::geography, fn.geom::geography)))::numeric, 1) AS "시작노드 최대m",
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY abs(ST_Length(l.geom::geography) - l.length_m_src))::numeric, 2) AS "길이차 중앙m",
       count(*) FILTER (WHERE abs(ST_Length(l.geom::geography) - l.length_m_src) > 5) AS "길이차 5m넘음"
FROM clean.subway_ped_link l
LEFT JOIN clean.subway_ped_node fn ON fn.node_id = l.from_node_id
LEFT JOIN clean.subway_ped_node tn ON tn.node_id = l.to_node_id;
SELECT link_type_cd AS 링크유형, count(*), round(avg(length_m_src), 1) AS 평균길이 FROM clean.subway_ped_link GROUP BY 1 ORDER BY 1;
SELECT node_type_cd AS 노드유형, count(*), count(*) FILTER (WHERE is_elevator) AS 엘리베이터, count(*) FILTER (WHERE is_lift) AS 리프트
FROM clean.subway_ped_node GROUP BY 1 ORDER BY 1;

\echo '# 좌표 범위'
SELECT count(*) FILTER (WHERE NOT ST_Within(geom, ST_MakeEnvelope(126.7, 37.4, 127.2, 37.7, 4326))) AS "노드 서울범위밖" FROM clean.subway_ped_node;
SELECT count(*) AS "노드 ↔ 자기 시설역 중심 1km 넘음" FROM clean.subway_ped_node n JOIN clean.subway_facility_stn f USING (fac_stn_cd)
WHERE NOT ST_DWithin(n.geom::geography, f.center::geography, 1000);
