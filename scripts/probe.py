"""catalog.json 의 서비스를 sample 키로 1~5행씩 불러 data/probe.json 에 남긴다."""
import json
import sys
import time

from seoulapi import ROOT, call_general, call_subway

cat = json.loads((ROOT / "data" / "catalog.json").read_text(encoding="utf-8"))
out = []
for d in cat:
    svc = d.get("service")
    if not svc:
        continue
    tail = d.get("sample_tail") or ""
    try:
        if "swopen" in (d.get("host") or "").lower():
            r = call_subway("sample", svc, 0, 5, tail)
        else:
            r = call_general("sample", svc, 1, 5, tail)
    except Exception as e:
        r = {"code": "EXC", "message": str(e)[:200], "rows": []}
    rec = {"oa": d["oa"], "title": d["title"], "group": d["group"], "service": svc, "tail": tail,
           "format": r.get("format"), "code": r.get("code"), "message": r.get("message"),
           "total": r.get("total"), "fields": list(r["rows"][0].keys()) if r["rows"] else [],
           "rows": r["rows"][:3]}
    out.append(rec)
    print(f'{d["oa"]:9} {svc:42} {rec["format"]} {rec["code"]} total={rec["total"]} fields={len(rec["fields"])}')
    time.sleep(0.2)
(ROOT / "data" / "probe.json").write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
