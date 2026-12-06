"""서울 버스정보시스템 API(ws.bus.go.kr) — 공공데이터포털 키(.env DATA_GO_KR_KEY)로 부른다.

서울 열린데이터 광장의 OA-1091(도착) · OA-1092(환승경로) · OA-1093(위치) · OA-1094(정류소)가
여기로 연결된다. 공공데이터포털에서 서비스마다 활용신청이 따로 필요하다.
키는 Decoding 값을 넣고, 여기서 URL 인코딩한다. 키 값은 출력하지 않는다.
"""
import json
import urllib.error
import urllib.parse
import urllib.request

from seoulapi import load_keys

BASE = "http://ws.bus.go.kr/api/rest"


def call(op, **params):
    key = load_keys().get("DATA_GO_KR_KEY", "")
    q = urllib.parse.urlencode({"serviceKey": key, "resultType": "json", **params})
    req = urllib.request.Request(f"{BASE}/{op}?{q}", headers={"User-Agent": "seoul-data-inventory"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            status, text = r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        status, text = e.code, e.read().decode("utf-8", "replace")
    try:
        d = json.loads(text)
    except json.JSONDecodeError:
        return {"http": status, "code": "NOT_JSON", "message": text[:200], "rows": []}
    head = d.get("msgHeader") or {}
    body = d.get("msgBody") or {}
    rows = body.get("itemList") or []
    if isinstance(rows, dict):
        rows = [rows]
    return {"http": status, "code": head.get("headerCd", d.get("error")), "message": head.get("headerMsg", d.get("message")),
            "total": head.get("itemCount"), "rows": rows}
