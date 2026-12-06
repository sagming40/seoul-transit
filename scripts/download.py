"""기준 데이터 전부 + 이력 샘플을 data/raw/<서비스>.json 으로 받는다.

    python scripts/download.py            # 전부
    python scripts/download.py busRoute   # 이름 준 것만

필수 인자가 있는 서비스는 상위 코드 목록을 먼저 받아 돌린다
(RoadInfo ← RoadDivInfo, LinkWithLoad ← RoadInfo, 첫차·막차 ← 호선 목록).
"""
import json
import sys
import time
from datetime import datetime, timedelta

from seoulapi import ROOT, fetch_all, load_keys

RAW = ROOT / "data" / "raw"
RAW.mkdir(parents=True, exist_ok=True)
KEY = load_keys()["SEOUL_KEY"]
LOG = ROOT / "data" / "download_log.json"
log = json.loads(LOG.read_text(encoding="utf-8")) if LOG.exists() else {}


def save(name, rows, meta):
    (RAW / f"{name}.json").write_text(json.dumps(rows, ensure_ascii=False), encoding="utf-8")
    log[name] = {**meta, "saved_rows": len(rows), "at": datetime.now().isoformat(timespec="seconds")}
    LOG.write_text(json.dumps(log, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{name:42} {meta.get('code')} total={meta.get('total')} saved={len(rows)}", flush=True)


def simple(service, tail="", limit=None, name=None):
    r = fetch_all(KEY, service, tail, limit=limit)
    save(name or service, r["rows"], {"service": service, "tail": tail, "total": r.get("total"),
                                      "code": r.get("code"), "format": r.get("format")})
    return r["rows"]


def looped(service, tails, name=None):
    rows, codes = [], set()
    for t in tails:
        r = fetch_all(KEY, service, t)
        codes.add(r.get("code"))
        for x in r["rows"]:
            x["_arg"] = t
        rows.extend(r["rows"])
        time.sleep(0.05)
    save(name or service, rows, {"service": service, "tail": f"{len(tails)} args", "total": len(rows),
                                 "code": ",".join(sorted(c for c in codes if c)), "format": "looped"})
    return rows


def recent_day(service, back=5):
    """일별 통계는 며칠 늦게 올라온다 → 오늘에서 거꾸로 찾아 처음 나오는 날 하루치."""
    for i in range(back, back + 10):
        d = (datetime.now() - timedelta(days=i)).strftime("%Y%m%d")
        r = fetch_all(KEY, service, d, limit=1)
        if r.get("rows"):
            return simple(service, d)
    print(f"{service}: 최근 날짜 못 찾음")


JOBS = {}


def job(f):
    JOBS[f.__name__] = f
    return f


# ---- 버스 ----
@job
def busRoute(): simple("busRoute")
@job
def busStopLocationXyInfo(): simple("busStopLocationXyInfo")
@job
def busRteInfo(): simple("busRteInfo")
@job
def CardBusStatisticsServiceNew(): recent_day("CardBusStatisticsServiceNew")

# ---- 도로소통 (코드 · 기준) ----
@job
def RegionInfo(): simple("RegionInfo")
@job
def RoadDivInfo(): simple("RoadDivInfo")
@job
def roadFuncTypeInfo(): simple("roadFuncTypeInfo")
@job
def AccMainCode(): simple("AccMainCode")
@job
def AccSubCode(): simple("AccSubCode")
@job
def SpotInfo(): simple("SpotInfo")
@job
def trafficSvcLinkInfo(): simple("trafficSvcLinkInfo")
@job
def trafficMlrdLinkInfo(): simple("trafficMlrdLinkInfo")


@job
def RoadInfo():
    divs = json.loads((RAW / "RoadDivInfo.json").read_text(encoding="utf-8"))
    looped("RoadInfo", [d["road_div_cd"] for d in divs])


@job
def LinkWithLoad():
    roads = json.loads((RAW / "RoadInfo.json").read_text(encoding="utf-8"))
    looped("LinkWithLoad", sorted({r["axis_cd"] for r in roads}))


# ---- 지하철역 ----
@job
def subwayStationMaster(): simple("subwayStationMaster")
@job
def SearchSTNBySubwayLineInfo(): simple("SearchSTNBySubwayLineInfo")
@job
def SearchInfoBySubwayNameService(): simple("SearchInfoBySubwayNameService")
@job
def tbTraficElvtr(): simple("tbTraficElvtr")
@job
def tbTraficUndpass(): simple("tbTraficUndpass")
@job
def tbTraficEntrcLft(): simple("tbTraficEntrcLft")
@job
def TbSeoulmetroStOrigin(): simple("TbSeoulmetroStOrigin")
@job
def StationAdresTelno(): simple("StationAdresTelno")
@job
def CardSubwayStatsNew(): recent_day("CardSubwayStatsNew")


@job
def SearchFirstAndLastTrainbyLineServiceNew():
    lines = ["01호선", "02호선", "03호선", "04호선", "05호선", "06호선", "07호선", "08호선", "09호선"]
    # 인자: 호선/상하행(1·2)/요일(1 평일 · 2 토 · 3 휴일) — 명세 표에는 요일이 안 보였고 sample URL에서 찾음
    looped("SearchFirstAndLastTrainbyLineServiceNew",
           [f"{l}/{ud}/{dow}" for l in lines for ud in (1, 2) for dow in (1, 2, 3)])


if __name__ == "__main__":
    names = sys.argv[1:] or list(JOBS)
    for n in names:
        try:
            JOBS[n]()
        except Exception as e:
            print(f"{n:42} FAIL {type(e).__name__}: {str(e)[:150]}", flush=True)
