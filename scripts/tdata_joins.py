"""T-Data 파일(data/raw/files/TDATA_*.csv)이 이미 받은 서울 키 데이터와 몇 % 이어지는지 센다
→ data/tdata_joins.txt. 기준 데이터는 data/raw/*.json (download.py로 받은 것).
"""
import csv
import io
import json
import sys
from collections import Counter

from seoulapi import ROOT

RAW = ROOT / "data" / "raw"
F = RAW / "files"
out = []


def say(*a):
    s = " ".join(str(x) for x in a)
    out.append(s)
    print(s)


def tcsv(name):
    t = (F / f"TDATA_{name}.csv").read_bytes().decode("utf-8-sig").replace("﻿", "")
    return list(csv.DictReader(io.StringIO(t)))


def js(name):
    d = json.loads((RAW / f"{name}.json").read_text(encoding="utf-8"))
    return d["rows"] if isinstance(d, dict) else d


def rate(label, keys, ref):
    uk = {k for k in keys if k not in (None, "", "-", "0")}
    hit = uk & set(ref)
    miss = sorted(uk - hit)[:4]
    say(f"  {label:58} {len(hit):>7}/{len(uk):<7} {100 * len(hit) / max(len(uk), 1):5.1f}%  miss: {miss}")


# 기준
svc_links = {r["LINK_ID"] for r in js("trafficSvcLinkInfo") if r.get("LINK_ID")}
mlrd = js("trafficMlrdLinkInfo")
std_links = {r["STD_LINK_ID"] for r in mlrd}
rte = js("busRteInfo")
route_ids = {r["ROUTE_ID"] for r in rte}
stop_node = {r["NODE_ID"] for r in rte}
stop_ars = {r["ARS_ID"] for r in rte}
station = js("subwayStationMaster")

say("# 지하철역_GEOM (T-Data 36)")
geom = tcsv("지하철역_GEOM")
say(f"  행 {len(geom)} / 서울 키 subwayStationMaster 행 {len(station)}")
st_key = {(r["BLDN_ID"], r["BLDN_NM"], r["ROUTE"]) for r in station}
rate("(외구간_역_수, 역명, 호선) → (BLDN_ID, BLDN_NM, ROUTE)",
     [(r["외구간_역_수"], r["역한글명칭"], r["호선명칭"]) for r in geom], st_key)
st_xy = {r["BLDN_ID"]: (r["LAT"], r["LOT"]) for r in station}
same_xy = sum(1 for r in geom if st_xy.get(r["외구간_역_수"]) == (r["환승역Y좌표"], r["환승역X좌표"]))
say(f"  좌표까지 같은 행 {same_xy}/{len(geom)}")

say("\n# 버스 BIS 기반 (T-Data 13 · 53 · 57 · 58 · 61 · 62 · 64)")
route = tcsv("노선정보")
rate("노선정보 노선ID → busRteInfo ROUTE_ID", [r["노선ID"] for r in route], route_ids)
rate("busRteInfo ROUTE_ID → 노선정보 노선ID", route_ids, {r["노선ID"] for r in route})
say(f"  노선정보 운행여부 분포 {Counter(r['운행여부'] for r in route).most_common()}"
    f" · 사용여부 {Counter(r['사용여부'] for r in route).most_common()}")
stops = tcsv("정류장정보")
say(f"  정류장정보 지역유형 분포 {Counter(r['정류장지역유형(0:서울/1:경기/2:인천)'] for r in stops).most_common()}")
rate("busRteInfo NODE_ID → 정류장정보 정류장ID", stop_node, {r["정류장ID"] for r in stops})
rate("busRteInfo ARS_ID → 정류장정보 정류장번호", stop_ars, {r["정류장번호"] for r in stops})
nodes = tcsv("노드정보")
rate("busRteInfo NODE_ID → 노드정보 노드ID", stop_node, {r["노드ID"] for r in nodes})
say(f"  노드정보 노드유형 분포 {Counter(r['노드유형'] for r in nodes).most_common(6)}")

rlink = tcsv("노선링크")
bis_links = {r["링크ID"] for r in rlink}
rate("노선링크 노선ID → busRteInfo ROUTE_ID", [r["노선ID"] for r in rlink], route_ids)
rate("노선링크 링크ID → 도로 서비스링크(보간점) LINK_ID", bis_links, svc_links)
rate("노선링크 링크ID → 표준링크 STD_LINK_ID", bis_links, std_links)
via = tcsv("노선별경유노드")
rate("노선별경유노드 노선ID → busRteInfo ROUTE_ID", [r["노선ID"] for r in via], route_ids)
rate("노선별경유노드 노드ID → 노드정보 노드ID", [r["노드ID"] for r in via], {r["노드ID"] for r in nodes})
sec = tcsv("구간정보")
seclink = tcsv("구간링크")
rate("노선별경유노드 구간ID → 구간정보 구간ID", [r["구간ID"] for r in via], {r["구간ID"] for r in sec})
rate("구간링크 링크ID → 노선링크 링크ID", [r["링크ID"] for r in seclink], bis_links)
rate("구간링크 링크ID → 도로 서비스링크 LINK_ID", [r["링크ID"] for r in seclink], svc_links)
rate("구간링크 링크ID → 표준링크 STD_LINK_ID", [r["링크ID"] for r in seclink], std_links)

say("\n# 버스 통계 (T-Data 25 · 39)")
load_ = tcsv("재차인원_노선_구간")
say(f"  재차인원 기준일 {sorted(Counter(r['기준일'] for r in load_).items())[:8]}")
rate("재차인원 노선ID → busRteInfo ROUTE_ID", [r["노선ID"] for r in load_], route_ids)
rate("재차인원 출발정류장ID → busRteInfo NODE_ID", [r["출발정류장ID"] for r in load_], stop_node)
spd = tcsv("노선구간속도_시간")
say(f"  노선구간속도 기준일 {sorted(Counter(r['기준일'] for r in spd).items())[:8]}")
rate("노선구간속도 노선ID → busRteInfo ROUTE_ID", [r["노선ID"] for r in spd], route_ids)

say("\n# 도로 1시간 소통 (T-Data 15)")
hr = tcsv("1시간소통정보_구간별")
days = Counter(r["기준일"] for r in hr)
say(f"  기준일 {sorted(days)[0]} ~ {sorted(days)[-1]} ({len(days)}일), 시간코드 {len({r['시간코드'] for r in hr})}개")
rate("1시간소통 링크ID → 도로 서비스링크 LINK_ID", [r["링크ID"] for r in hr], svc_links)
rate("도로 서비스링크 LINK_ID → 1시간소통 링크ID", svc_links, {r["링크ID"] for r in hr})

(ROOT / "data" / "tdata_joins.txt").write_text("\n".join(out) + "\n", encoding="utf-8")
sys.exit(0)
