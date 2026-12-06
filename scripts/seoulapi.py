"""서울 열린데이터 광장 OpenAPI 호출 공통 모듈.

- 키는 .env 의 SEOUL_KEY / SEOUL_SUBWAY_KEY 에서 읽는다. 키 값은 출력하지 않는다.
- 일부 서비스(TrafficInfo 등)는 json을 거부하고 xml만 받는다 → json 실패 시 xml로 다시 부른다.
- 한 번에 최대 1,000행.
"""
import json
import re
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GENERAL_HOST = "http://openapi.seoul.go.kr:8088"
SUBWAY_HOST = "http://swopenapi.seoul.go.kr/api/subway"


def load_keys():
    keys = {}
    env = ROOT / ".env"
    if env.exists():
        for line in env.read_text(encoding="utf-8").splitlines():
            m = re.match(r"^\s*([A-Z_]+)\s*=\s*(.*?)\s*$", line)
            if m and m.group(2):
                keys[m.group(1)] = m.group(2)
    return keys


def _get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "seoul-data-inventory"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8", "replace")


def _xml_to_dict(text):
    root = ET.fromstring(text)
    out = {"rows": []}
    tc = root.find("list_total_count")
    if tc is not None:
        out["total"] = int(tc.text)
    res = root.find("RESULT")
    if res is not None:
        out["code"] = res.findtext("CODE")
        out["message"] = res.findtext("MESSAGE")
    for row in root.findall("row"):
        out["rows"].append({c.tag: (c.text or "") for c in row})
    if root.tag == "RESULT":
        out["code"] = root.findtext("CODE")
        out["message"] = root.findtext("MESSAGE")
    return out


def _json_general(text, service):
    d = json.loads(text)
    if service in d:
        body = d[service]
        res = body.get("RESULT", {})
        return {"total": body.get("list_total_count"), "code": res.get("CODE"),
                "message": res.get("MESSAGE"), "rows": body.get("row", [])}
    # 이름이 다른 최상위 키(bikeList → rentBikeStatus 등)
    for k, body in d.items():
        if isinstance(body, dict) and "row" in body:
            res = body.get("RESULT", {})
            return {"total": body.get("list_total_count"), "code": res.get("CODE"),
                    "message": res.get("MESSAGE"), "rows": body.get("row", []), "root_key": k}
    res = d.get("RESULT", {})
    return {"code": res.get("CODE"), "message": res.get("MESSAGE"), "rows": []}


def call_general(key, service, start, end, tail=""):
    tail = "/".join(urllib.parse.quote(p) for p in tail.strip("/").split("/")) if tail else ""
    base = f"{GENERAL_HOST}/{key}/{{fmt}}/{service}/{start}/{end}/{tail}"
    text = _get(base.format(fmt="json"))
    try:
        r = _json_general(text, service)
        r["format"] = "json"
    except json.JSONDecodeError:
        r = {"code": "NOT_JSON", "rows": []}
    if r.get("code") == "ERROR-301" or r.get("code") == "NOT_JSON":
        r = _xml_to_dict(_get(base.format(fmt="xml")))
        r["format"] = "xml"
    return r


def call_subway(key, service, start, end, tail=""):
    tail = urllib.parse.quote(tail.strip("/")) if tail else ""
    d = json.loads(_get(f"{SUBWAY_HOST}/{key}/json/{service}/{start}/{end}/{tail}"))
    em = d.get("errorMessage") or {}
    rows = next((v for k, v in d.items() if isinstance(v, list)), [])
    return {"total": em.get("total"), "code": em.get("code") or d.get("code"),
            "message": em.get("message") or d.get("message"), "rows": rows, "format": "json"}


def fetch_all(key, service, tail="", page=1000, limit=None, pause=0.1):
    """전체 행을 1,000행씩 나눠 받는다. limit 을 주면 그만큼만."""
    first = call_general(key, service, 1, page, tail)
    rows = list(first["rows"])
    total = first.get("total") or len(rows)
    want = min(total, limit) if limit else total
    s = page + 1
    while len(rows) < want and first.get("code", "").startswith("INFO-000"):
        r = call_general(key, service, s, min(s + page - 1, want), tail)
        if not r["rows"]:
            break
        rows.extend(r["rows"])
        s += page
        time.sleep(pause)
    first["rows"] = rows
    return first
