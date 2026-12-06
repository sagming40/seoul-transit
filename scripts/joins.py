"""데이터셋끼리 이어지는 열쇠가 실제로 몇 % 맞물리는지 센다 → data/joins.json, 화면 출력."""
import json
import math
import re
from collections import Counter, defaultdict

from seoulapi import ROOT

RAW = ROOT / "data" / "raw"


def load(name):
    d = json.loads((RAW / f"{name}.json").read_text(encoding="utf-8"))
    return d["rows"] if isinstance(d, dict) else d


R = {}


def rate(label, keys, ref, show_miss=5):
    keys = [k for k in keys if k not in (None, "")]
    uk = set(keys)
    hit = uk & set(ref)
    miss = sorted(uk - hit)[:show_miss]
    pct = round(100 * len(hit) / len(uk), 1) if uk else 0
    R[label] = {"unique": len(uk), "matched": len(hit), "pct": pct, "miss_examples": miss}
    print(f"  {label:62} {len(hit):>6}/{len(uk):<6} {pct:>5}%  miss: {miss}")


def norm_name(s):
    s = re.sub(r"\(.*?\)", "", str(s))
    s = s.strip().replace(" ", "")
    return s[:-1] if s.endswith("역") and len(s) > 2 else s


def num(s):
    return str(int(float(s))) if s not in (None, "") else ""


# ---------------- 지하철 ----------------
print("\n# 지하철 코드 체계")
line_info = load("SearchSTNBySubwayLineInfo")  # 기준: STATION_CD(4자리) · FR_CODE(외부코드)
st_cd = {r["STATION_CD"] for r in line_info}
fr_cd = {r["FR_CODE"] for r in line_info}
names = {norm_name(r["STATION_NM"]) for r in line_info}

rate("역 마스터 BLDN_ID → STATION_CD", [r["BLDN_ID"] for r in load("subwayStationMaster")], st_cd)
fl = load("SearchFirstAndLastTrainbyLineServiceNew")
rate("첫차·막차 SUBW_CD → STATION_CD", [r["SUBW_CD"] for r in fl], st_cd)
rate("첫차·막차 OTSD_CD → FR_CODE", [r["OTSD_CD"] for r in fl], fr_cd)
rate("역명유래 SUBW_ID → STATION_CD", [r["SUBW_ID"] for r in load("TbSeoulmetroStOrigin")], st_cd)
rate("역명검색 STATION_CD → STATION_CD", [r["STATION_CD"] for r in load("SearchInfoBySubwayNameService")], st_cd)

# 실시간 statnId(10자리) 규칙: subwayId(4) + ? + 끝 3자리 → 외부코드?
pos = load("rt_realtimePosition")
arr = load("rt_realtimeStationArrival")
rt_ids = {(r["statnId"], r["statnNm"], r["subwayId"]) for r in pos + arr}
by_name_fr = defaultdict(set)
for r in line_info:
    by_name_fr[norm_name(r["STATION_NM"])].add(re.sub(r"\D", "", r["FR_CODE"])[-3:])
ok = sum(1 for sid, nm, _ in rt_ids if sid[-3:] in by_name_fr.get(norm_name(nm), ()))
R["실시간 statnId 끝3자리 == 같은 이름 역의 외부코드 숫자"] = {"unique": len(rt_ids), "matched": ok}
print(f"  실시간 statnId 끝3자리 == 같은 이름 역 외부코드 숫자          {ok}/{len(rt_ids)}")
rate("실시간 statnNm → 역명(정규화)", [norm_name(n) for _, n, _ in rt_ids], names)
print("    statnId 앞자리 패턴:", Counter(sid[:4] + "|" + sid[4:7] for sid, _, _ in rt_ids).most_common(8))

# 엘리베이터 · 리프트 · 지하도의 SBWY_STN_CD
for svc in ("tbTraficElvtr", "tbTraficEntrcLft", "tbTraficUndpass"):
    rows = load(svc)
    rate(f"{svc} SBWY_STN_CD → STATION_CD", [r["SBWY_STN_CD"].zfill(4) for r in rows], st_cd)
    rate(f"{svc} SBWY_STN_CD → FR_CODE", [r["SBWY_STN_CD"] for r in rows], fr_cd)
    rate(f"{svc} SBWY_STN_NM → 역명(정규화)", [norm_name(r["SBWY_STN_NM"]) for r in rows], names)

rate("승하차 통계 역명 → 역명(정규화)", [norm_name(r["SBWY_STNS_NM"]) for r in load("CardSubwayStatsNew")], names)
rate("역주소 역명 → 역명(정규화)", [norm_name(r["SBWY_STNS_NM"]) for r in load("StationAdresTelno")], names)
rate("역 마스터 역명 → 역명(정규화)", [norm_name(r["BLDN_NM"]) for r in load("subwayStationMaster")], names)

# ---------------- 버스 ----------------
print("\n# 버스")
stops = load("busStopLocationXyInfo")
rte = load("busRteInfo")
card = load("CardBusStatisticsServiceNew")
rate("노선경유 NODE_ID → 정류장위치 STOPS_NO", [r["NODE_ID"] for r in rte], {r["STOPS_NO"] for r in stops})
rate("노선경유 NODE_ID → 정류장위치 NODE_ID", [r["NODE_ID"] for r in rte], {r["NODE_ID"] for r in stops})
rate("노선경유 ARS_ID → 정류장위치 NODE_ID", [r["ARS_ID"] for r in rte], {r["NODE_ID"] for r in stops})
rate("노선경유 ROUTE_ID → 노선목록 RTE_ID", [r["ROUTE_ID"] for r in rte], {r["RTE_ID"] for r in load("busRoute")})
rate("승하차 STOPS_ID → 노선경유 NODE_ID", [r["STOPS_ID"] for r in card], {r["NODE_ID"] for r in rte})
rate("승하차 STOPS_ARS_NO → 노선경유 ARS_ID", [r["STOPS_ARS_NO"] for r in card], {r["ARS_ID"] for r in rte})
rate("승하차 RTE_ID → 노선목록 RTE_ID", [r["RTE_ID"] for r in card], {r["RTE_ID"] for r in load("busRoute")})
rate("승하차 RTE_NO → 노선목록 RTE_NM", [r["RTE_NO"] for r in card], {r["RTE_NM"] for r in load("busRoute")})
print("  정류장위치 STOPS_TYPE:", Counter(r["STOPS_TYPE"] for r in stops).most_common())

# ---------------- 도로 ----------------
print("\n# 도로 링크")
lwl = {r["link_id"] for r in load("LinkWithLoad")}
svc = load("trafficSvcLinkInfo")
svc_ids = {r["LINK_ID"] for r in svc if r.get("LINK_ID")}
mlrd = {r["SRVC_LINK_ID"] for r in load("trafficMlrdLinkInfo")}
rate("도로별링크 link_id → 보간점 LINK_ID", lwl, svc_ids)
rate("보간점 LINK_ID → 도로별링크 link_id", svc_ids, lwl)
rate("표준링크매핑 SRVC_LINK_ID → 보간점 LINK_ID", mlrd, svc_ids)
rate("실시간소통(200개) link_id → 보간점", [r["link_id"] for r in load("rt_TrafficInfo")], svc_ids)
rate("실시간돌발 link_id → 보간점", [r["link_id"] for r in load("rt_AccInfo")], svc_ids)
empty_idx = [i for i, r in enumerate(svc) if not r.get("LINK_ID")]
blocks = Counter(i // 1000 for i in empty_idx)
print(f"  보간점 빈 행 {len(empty_idx)}개, 1000행 묶음별 분포(앞 10):", sorted(blocks.items())[:10])
pts = Counter(r["LINK_ID"] for r in svc if r.get("LINK_ID"))
print("  링크당 보간점 수: 최소", min(pts.values()), "중앙", sorted(pts.values())[len(pts) // 2], "최대", max(pts.values()))

# ---------------- 교차: 역 ↔ 버스 정류장 거리 ----------------
print("\n# 역 반경 300m 안 버스 정류장")


def hav(a, b, c, d):
    p = math.pi / 180
    x = math.sin((c - a) * p / 2) ** 2 + math.cos(a * p) * math.cos(c * p) * math.sin((d - b) * p / 2) ** 2
    return 12742000 * math.asin(math.sqrt(x))


grid = defaultdict(list)
for s in stops:
    la, lo = float(s["YCRD"]), float(s["XCRD"])
    grid[(round(la, 2), round(lo, 2))].append((la, lo))
counts = []
for st in load("subwayStationMaster"):
    la, lo = float(st["LAT"]), float(st["LOT"])
    n = 0
    for dla in (-0.01, 0, 0.01):
        for dlo in (-0.01, 0, 0.01):
            for (a, b) in grid.get((round(la + dla, 2), round(lo + dlo, 2)), []):
                if hav(la, lo, a, b) <= 300:
                    n += 1
    counts.append((n, st["BLDN_NM"], st["ROUTE"]))
counts.sort()
zero = sum(1 for c in counts if c[0] == 0)
R["역 300m 정류장"] = {"stations": len(counts), "zero": zero, "median": counts[len(counts) // 2][0],
                    "top": counts[-5:]}
print(f"  역 {len(counts)}개, 0곳인 역 {zero}개(대부분 서울 밖일 것), 중앙값 {counts[len(counts)//2][0]}, 최다 {counts[-5:]}")

(ROOT / "data" / "joins.json").write_text(json.dumps(R, ensure_ascii=False, indent=1), encoding="utf-8")
