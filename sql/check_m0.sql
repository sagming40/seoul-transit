-- M0 완료 기준 한눈에. 결과는 data/checks/m0.txt (scripts/db.py check m0). 표마다 자세한 건 check_subway · bus · road · facility.
\pset footer off

\echo '# 완료 기준 4: 원본 행 수 → 정제 후 행 수 (표마다)'
\echo '  원본이 여럿인 표는 주 원본만 적는다. 줄어든 이유는 비고.'
SELECT * FROM (VALUES
  ('clean.subway_station', 'subwayStationMaster 역 좌표 + SearchSTNBySubwayLineInfo 노선별 역', (SELECT count(*) FROM raw.searchstnbysubwaylineinfo), (SELECT count(*) FROM clean.subway_station), '노선별 역 목록 = 역 기준(799). 좌표만 있는 GTX-A 삼성 1개는 빠짐'),
  ('clean.subway_rt_station', '실시간 위치 · 도착 스냅샷 statnId', NULL::bigint, (SELECT count(*) FROM clean.subway_rt_station), '스냅샷 한 장에서 모은 고유 ID'),
  ('clean.bus_route', 'busRouteList ∪ busRteInfo 노선', (SELECT count(*) FROM raw.busroute), (SELECT count(*) FROM clean.bus_route), '노선 목록 ∪ 경유 노선'),
  ('clean.bus_route_stop', 'busRteInfo 노선 경유', (SELECT count(*) FROM raw.busrteinfo), (SELECT count(*) FROM clean.bus_route_stop), '같은 행 두 번씩 → (노선, 순번)으로 하나'),
  ('clean.bus_stop', 'busStopLocationXyInfo 정류장 위치', (SELECT count(*) FROM raw.busstoplocationxyinfo), (SELECT count(*) FROM clean.bus_stop), '위치 데이터 ∪ 경유 정류장 ∪ 승하차 정류장'),
  ('clean.bus_card_route', 'CardBusStatisticsServiceNew 승하차 노선', (SELECT count(DISTINCT rte_id) FROM raw.cardbusstatisticsservicenew), (SELECT count(*) FROM clean.bus_card_route), '노선 고유값'),
  ('clean.road_axis', 'RoadInfo 도로 축', (SELECT count(*) FROM raw.roadinfo), (SELECT count(*) FROM clean.road_axis), ''),
  ('clean.road_link', 'LinkWithLoad 도로별 링크', (SELECT count(*) FROM raw.linkwithload), (SELECT count(*) FROM clean.road_link), ''),
  ('clean.road_spot', 'SpotInfo 교통량 지점', (SELECT count(*) FROM raw.spotinfo), (SELECT count(*) FROM clean.road_spot), ''),
  ('clean.subway_facility_stn', 'tbTraficUndpass 시설 역 코드', (SELECT count(DISTINCT sbwy_stn_cd) FROM raw.tbtraficundpass), (SELECT count(*) FROM clean.subway_facility_stn), '고유값'),
  ('clean.subway_ped_node', 'tbTraficUndpass NODE', (SELECT count(*) FROM raw.tbtraficundpass WHERE node_type = 'NODE'), (SELECT count(*) FROM clean.subway_ped_node), ''),
  ('clean.subway_ped_link', 'tbTraficUndpass LINK', (SELECT count(*) FROM raw.tbtraficundpass WHERE node_type = 'LINK'), (SELECT count(*) FROM clean.subway_ped_link), ''),
  ('clean.subway_elevator (뷰)', 'tbTraficElvtr', (SELECT count(*) FROM raw.tbtraficelvtr), (SELECT count(*) FROM clean.subway_elevator), ''),
  ('clean.subway_lift (뷰)', 'tbTraficEntrcLft', (SELECT count(*) FROM raw.tbtraficentrclft), (SELECT count(*) FROM clean.subway_lift), '')
) t(정제표, 주원본, 원본행, 정제행, 비고);

\echo '# 완료 기준 3: 좌표가 서울 범위(위도 37.4 ~ 37.7, 경도 126.7 ~ 127.2) 밖인 행 (표마다)'
\echo '  지하철 · 버스 노선은 수도권 전체를 다녀서 범위 밖이 정상이다. 도로 링크 57개는 부천 · 성남 · 용인 · 평택 쪽 축 연장.'
WITH env AS (SELECT ST_MakeEnvelope(126.7, 37.4, 127.2, 37.7, 4326) AS e)
SELECT 표, 행, 좌표있음, 범위밖 FROM (
  SELECT 1 AS o, 'clean.subway_station' AS 표, count(*) AS 행, count(geom) AS 좌표있음, count(*) FILTER (WHERE NOT ST_Within(geom, e)) AS 범위밖 FROM clean.subway_station, env GROUP BY e
  UNION ALL SELECT 2, 'clean.bus_stop', count(*), count(geom), count(*) FILTER (WHERE NOT ST_Within(geom, e)) FROM clean.bus_stop, env GROUP BY e
  UNION ALL SELECT 3, 'clean.bus_route (선, 일부라도 밖)', count(*), count(geom), count(*) FILTER (WHERE NOT ST_Within(geom, e)) FROM clean.bus_route, env GROUP BY e
  UNION ALL SELECT 4, 'clean.road_link (선, 일부라도 밖)', count(*), count(geom), count(*) FILTER (WHERE NOT ST_Within(geom, e)) FROM clean.road_link, env GROUP BY e
  UNION ALL SELECT 5, 'clean.road_spot', count(*), count(geom), count(*) FILTER (WHERE NOT ST_Within(geom, e)) FROM clean.road_spot, env GROUP BY e
  UNION ALL SELECT 6, 'clean.subway_ped_node', count(*), count(geom), count(*) FILTER (WHERE NOT ST_Within(geom, e)) FROM clean.subway_ped_node, env GROUP BY e
  UNION ALL SELECT 7, 'clean.subway_ped_link', count(*), count(geom), count(*) FILTER (WHERE NOT ST_Within(geom, e)) FROM clean.subway_ped_link, env GROUP BY e
) z ORDER BY o;
\echo '  서울 밖 역: 노선별'
SELECT line_num AS 노선, count(*) FILTER (WHERE NOT ST_Within(geom, ST_MakeEnvelope(126.7, 37.4, 127.2, 37.7, 4326))) AS 범위밖, count(*) AS 역
FROM clean.subway_station GROUP BY 1 HAVING count(*) FILTER (WHERE NOT ST_Within(geom, ST_MakeEnvelope(126.7, 37.4, 127.2, 37.7, 4326))) > 0 ORDER BY 2 DESC;
\echo '  좌표 없는 버스 정류장(승하차 통계에만 있는 정류장)'
SELECT count(*) AS 좌표없음 FROM clean.bus_stop WHERE geom IS NULL;
