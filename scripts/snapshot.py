"""실시간 서비스를 한 번씩 찍어 data/raw/rt_<서비스>.json 으로 남긴다.

지하철 실시간 키는 하루 1,000회 → 여기서는 호선 수 + 역 몇 곳 만큼만 쓴다(약 30회).
도로 소통(TrafficInfo)은 링크 하나씩만 받으므로 LinkWithLoad 링크 중 앞 200개만 본다.
"""
import json
import time
from datetime import datetime

from seoulapi import ROOT, call_general, call_subway, fetch_all, load_keys

RAW = ROOT / "data" / "raw"
K = load_keys()
now = datetime.now().isoformat(timespec="seconds")


def dump(name, rows, meta):
    (RAW / f"rt_{name}.json").write_text(json.dumps({"at": now, **meta, "rows": rows}, ensure_ascii=False), encoding="utf-8")
    print(f"rt_{name:30} rows={len(rows)} {meta}", flush=True)


# 실시간 돌발 (일반 키, 전체)
r = fetch_all(K["SEOUL_KEY"], "AccInfo")
dump("AccInfo", r["rows"], {"code": r.get("code"), "total": r.get("total")})

# 도로 소통: 링크 200개
links = [x["link_id"] for x in json.loads((RAW / "LinkWithLoad.json").read_text(encoding="utf-8"))]
links = list(dict.fromkeys(links))
rows, codes = [], {}
for lid in links[:200]:
    r = call_general(K["SEOUL_KEY"], "TrafficInfo", 1, 5, lid)
    codes[r.get("code")] = codes.get(r.get("code"), 0) + 1
    rows.extend(r["rows"])
    time.sleep(0.05)
dump("TrafficInfo", rows, {"links_total": len(links), "asked": 200, "codes": codes})

# 지하철 실시간 위치: 호선별
LINES = ["1호선", "2호선", "3호선", "4호선", "5호선", "6호선", "7호선", "8호선", "9호선",
         "중앙선", "경의중앙선", "공항철도", "경춘선", "수인분당선", "신분당선", "우이신설선", "서해선", "경강선", "GTX-A"]
rows, codes = [], {}
for ln in LINES:
    try:
        r = call_subway(K["SEOUL_SUBWAY_KEY"], "realtimePosition", 0, 300, ln)
    except Exception as e:
        r = {"code": f"EXC {e}", "rows": []}
    codes[ln] = (r.get("code"), len(r["rows"]))
    rows.extend(r["rows"])
    time.sleep(0.1)
dump("realtimePosition", rows, {"per_line": codes})

# 지하철 도착: 일괄(ALL) 한 번 + 역 3곳
rows, codes = [], {}
for st in ["ALL", "서울", "강남", "왕십리"]:
    try:
        r = call_subway(K["SEOUL_SUBWAY_KEY"], "realtimeStationArrival", 0, 999, st)
    except Exception as e:
        r = {"code": f"EXC {e}", "rows": []}
    codes[st] = (r.get("code"), r.get("total"), len(r["rows"]))
    for x in r["rows"]:
        x["_arg"] = st
    rows.extend(r["rows"])
dump("realtimeStationArrival", rows, {"per_arg": codes})
