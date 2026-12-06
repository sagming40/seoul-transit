"""data/raw/*.json 마다 행 수 · 필드별 빈 값 비율 · 고유값 수 · 예시값을 data/profile.json 으로."""
import json

from seoulapi import ROOT

RAW = ROOT / "data" / "raw"
out = {}
for p in sorted(RAW.glob("*.json")):
    d = json.loads(p.read_text(encoding="utf-8"))
    rows = d["rows"] if isinstance(d, dict) else d
    n = len(rows)
    fields = {}
    keys = list(dict.fromkeys(k for r in rows[:2000] for k in r))
    for k in keys:
        vals = [r.get(k) for r in rows]
        empty = sum(1 for v in vals if v is None or str(v).strip() in ("", "null", "None"))
        uniq = len({str(v) for v in vals})
        ex = next((str(v)[:40] for v in vals if v not in (None, "") and str(v).strip()), "")
        fields[k] = {"empty_pct": round(100 * empty / n, 1) if n else None, "unique": uniq, "example": ex}
    out[p.stem] = {"rows": n, "fields": fields}
    print(f"\n## {p.stem}  rows={n}")
    for k, f in fields.items():
        flag = " <-- 빈값" if f["empty_pct"] and f["empty_pct"] > 20 else ""
        print(f"  {k:28} empty={f['empty_pct']:>5}% uniq={f['unique']:>6} ex={f['example']}{flag}")
(ROOT / "data" / "profile.json").write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")
