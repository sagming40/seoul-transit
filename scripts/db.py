"""정제 DB(compose.yaml, decisions/0001)를 psql로 다룬다. 표준 라이브러리만 쓴다.

    python scripts/db.py load            # data/raw → data/work/*.csv → raw 스키마에 다시 넣기
    python scripts/db.py run sql/10_subway.sql [더 많은 .sql]
    python scripts/db.py check subway         # sql/check_subway.sql → data/checks/subway.txt
    python scripts/db.py sql "select 1"

- 접속값은 고정(127.0.0.1:5441, transit/transit), 비밀번호만 .env 의 PGPASSWORD. 값은 출력하지 않는다.
- raw 스키마는 원본을 손대지 않고 옮긴 것이다. 모든 열이 text, 이름만 소문자 · 영숫자/한글/_ 로 바꾼다.
- 단계 경계는 data/work/*.csv 다(git 제외). 넣기는 psql \\copy.
"""
import csv
import json
import os
import re
import subprocess
import sys

from seoulapi import ROOT, load_keys

RAW = ROOT / "data" / "raw"
WORK = ROOT / "data" / "work"


def env():
    pw = load_keys().get("PGPASSWORD")
    if not pw:
        sys.exit(".env 에 PGPASSWORD 가 없다 (compose.yaml 참고)")
    return {**os.environ, "PGHOST": "127.0.0.1", "PGPORT": "5441", "PGUSER": "transit",
            "PGDATABASE": "transit", "PGPASSWORD": pw, "PGCLIENTENCODING": "UTF8"}


def psql(*args, capture=False):
    cmd = ["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1", *args]
    r = subprocess.run(cmd, env=env(), cwd=ROOT, capture_output=capture, text=True, encoding="utf-8", errors="replace")
    if r.returncode:
        if capture:
            sys.stderr.write(r.stderr or "")
        sys.exit(f"psql 실패: {' '.join(args)[:120]}")
    return r.stdout if capture else None


def ident(s):
    s = re.sub(r"[^0-9A-Za-z가-힣_]+", "_", s.strip()).strip("_").lower()
    return s if s and not s[0].isdigit() else "c_" + s


def table_name(stem):
    return ident(stem)


# T-Data 파일 → raw 표 이름. Windows psql이 한글 파일 경로를 못 열어서 표 · csv 이름은 영문으로 둔다.
TDATA_NAMES = {
    "대표노선정보": "tdata_rep_route", "지하철역_GEOM": "tdata_subway_geom", "노선별좌표정보": "tdata_route_screen_xy",
    "노선링크": "tdata_route_link", "노선정보": "tdata_route", "노드정보": "tdata_node", "정류장정보": "tdata_stop",
    "구간정보": "tdata_section", "노선별경유노드": "tdata_route_node", "구간링크": "tdata_section_link",
    "1시간소통정보_구간별": "tdata_link_speed_1h", "재차인원_노선_구간": "tdata_bus_load",
    "노선구간속도_시간": "tdata_bus_section_speed",
}


def export():
    """원본 → data/work/<표>.csv. 반환: [(표, 열 목록, csv 경로)]"""
    WORK.mkdir(parents=True, exist_ok=True)
    out = []
    for p in sorted(RAW.glob("*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        rows = d["rows"] if isinstance(d, dict) and "rows" in d else d
        if not isinstance(rows, list) or not rows or not isinstance(rows[0], dict):
            continue
        cols = []
        for r in rows:
            cols += [k for k in r if k not in cols]
        name = table_name(p.stem)
        dst = WORK / f"{name}.csv"
        with dst.open("w", encoding="utf-8", newline="") as f:
            w = csv.writer(f)
            w.writerow([ident(c) for c in cols])
            for r in rows:
                w.writerow(["" if r.get(c) is None else str(r.get(c)) for c in cols])
        out.append((name, [ident(c) for c in cols], dst))
    for p in sorted((RAW / "files").glob("TDATA_*.csv")):
        # T-Data csv는 칸마다 BOM이 끼어 있는 파일이 있다 → 지운다
        text = p.read_bytes().decode("utf-8-sig").replace("﻿", "")
        rows = list(csv.reader(text.splitlines()))
        cols = [ident(c) for c in rows[0]]
        stem = p.stem[len("TDATA_"):]
        if stem not in TDATA_NAMES:
            sys.exit(f"db.py TDATA_NAMES 에 {stem} 이름을 더해야 한다")
        name = TDATA_NAMES[stem]
        dst = WORK / f"{name}.csv"
        with dst.open("w", encoding="utf-8", newline="") as f:
            csv.writer(f).writerows([cols] + rows[1:])
        out.append((name, cols, dst))
    return out


def load():
    tables = export()
    lines = ["DROP SCHEMA IF EXISTS raw CASCADE;", "CREATE SCHEMA raw;"]
    for name, cols, path in tables:
        lines.append(f"CREATE TABLE raw.{name} ({', '.join(f'{c} text' for c in cols)});")
        rel = path.relative_to(ROOT).as_posix()
        lines.append(f"\\copy raw.{name} FROM '{rel}' WITH (FORMAT csv, HEADER true, NULL '')")
    script = WORK / "_load.sql"
    script.write_text("\n".join(lines) + "\n", encoding="utf-8")
    psql("-1", "-f", script.relative_to(ROOT).as_posix())
    counts = psql("-At", "-c", " UNION ALL ".join(
        f"SELECT '{n}', count(*) FROM raw.{n}" for n, _, _ in tables), capture=True)
    print(counts.strip().replace("|", "\t"))


if __name__ == "__main__":
    cmd, *rest = sys.argv[1:] or ["help"]
    if cmd == "load":
        load()
    elif cmd == "run":
        for f in rest:
            psql("-f", f)
    elif cmd == "check":
        # sql/check_<이름>.sql 결과를 data/checks/<이름>.txt 로 남긴다(커밋 대상)
        out_dir = ROOT / "data" / "checks"
        out_dir.mkdir(parents=True, exist_ok=True)
        for name in rest:
            text = psql("-P", "pager=off", "-f", f"sql/check_{name}.sql", capture=True)
            (out_dir / f"{name}.txt").write_text(text, encoding="utf-8")
            print(text)
    elif cmd == "sql":
        print(psql("-c", rest[0], capture=True))
    else:
        print(__doc__)
