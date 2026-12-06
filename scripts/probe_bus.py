"""버스정보시스템 API 오퍼레이션을 한 번씩 불러 data/raw/bus_<오퍼레이션>.json 과
data/probe_bus.json(요약)을 남긴다. 인자는 이미 받은 원본(busRteInfo)에서 고른다.

호출 수: 오퍼레이션 수만큼(20회 안팎). 공공데이터포털 개발계정은 서비스마다 일일 한도가 있다.
"""
import json
import time

from busapi import call
from seoulapi import ROOT

RAW = ROOT / "data" / "raw"
rte = json.loads((RAW / "busRteInfo.json").read_text(encoding="utf-8"))
# 서울역 근처를 지나는 노선 하나 · 그 노선의 정류장 하나
stop = next(r for r in rte if "서울역" in r["STATION_NM"])
route_id, node_id, ars_id, ord_ = stop["ROUTE_ID"], stop["NODE_ID"], stop["ARS_ID"], stop["SN"]
x, y = stop["XCRD"], stop["YCRD"]
print(f"인자: 노선 {stop['RTE_NM']}({route_id}) 정류장 {stop['STATION_NM']} node={node_id} ars={ars_id} ord={ord_}")

OPS = [
    ("arrive/getArrInfoByRouteAll", {"busRouteId": route_id}),
    ("arrive/getArrInfoByRoute", {"stId": node_id, "busRouteId": route_id, "ord": ord_}),
    ("arrive/getLowArrInfoByStId", {"stId": node_id}),
    ("buspos/getBusPosByRtid", {"busRouteId": route_id}),
    ("buspos/getLowBusPosByRtid", {"busRouteId": route_id}),
    ("stationinfo/getStationByUid", {"arsId": ars_id}),
    ("stationinfo/getRouteByStation", {"arsId": ars_id}),
    ("stationinfo/getStationByName", {"stSrch": "서울역"}),
    ("stationinfo/getStationByPos", {"tmX": x, "tmY": y, "radius": 300}),
    ("busRouteInfo/getBusRouteList", {"strSrch": "740"}),
    ("busRouteInfo/getRouteInfo", {"busRouteId": route_id}),
    ("busRouteInfo/getStaionByRoute", {"busRouteId": route_id}),
    ("busRouteInfo/getRoutePath", {"busRouteId": route_id}),
    ("pathinfo/getLocationInfo", {"stSrch": "서울역"}),
    ("pathinfo/getPathInfoByBusNSub", {"startX": "126.9707", "startY": "37.5547", "endX": "127.0276", "endY": "37.4979"}),
    ("pathinfo/getPathInfoByBus", {"startX": "126.9707", "startY": "37.5547", "endX": "127.0276", "endY": "37.4979"}),
    ("pathinfo/getPathInfoBySubway", {"startX": "126.9707", "startY": "37.5547", "endX": "127.0276", "endY": "37.4979"}),
]

summary = []
veh = None
for op, params in OPS:
    r = call(op, **params)
    rec = {"op": op, "params": params, "http": r["http"], "code": r["code"], "message": r["message"],
           "rows": len(r["rows"]), "fields": list(r["rows"][0].keys()) if r["rows"] else [], "sample": r["rows"][:2]}
    summary.append(rec)
    (RAW / f"bus_{op.replace('/', '_')}.json").write_text(json.dumps(r["rows"], ensure_ascii=False), encoding="utf-8")
    if op == "buspos/getBusPosByRtid" and r["rows"]:
        veh = r["rows"][0].get("vehId")
    print(f"{op:38} http={r['http']} code={r['code']} rows={len(r['rows'])} fields={len(rec['fields'])} {str(r['message'])[:40]}")
    time.sleep(0.2)

if veh:
    r = call("buspos/getBusPosByVehId", vehId=veh)
    summary.append({"op": "buspos/getBusPosByVehId", "params": {"vehId": veh}, "http": r["http"], "code": r["code"],
                    "rows": len(r["rows"]), "fields": list(r["rows"][0].keys()) if r["rows"] else [], "sample": r["rows"][:1]})
    print(f"{'buspos/getBusPosByVehId':38} http={r['http']} code={r['code']} rows={len(r['rows'])}")

(ROOT / "data" / "probe_bus.json").write_text(json.dumps(summary, ensure_ascii=False, indent=1), encoding="utf-8")
