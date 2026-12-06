"""서울 열린데이터 광장 4개 인기그룹(버스 · 도로소통 · 지하철 운행 · 지하철역)의
데이터셋별 OpenAPI 명세를 받아 data/catalog.json 으로 저장한다.

명세 페이지(openApiView.do)는 POST로만 응답한다(GET은 404).
"""
import html
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE = "https://data.seoul.go.kr"
GROUPS = {19: "버스운행정보", 27: "실시간도로소통정보", 31: "지하철 운행정보", 32: "지하철역정보"}
UA = {"User-Agent": "Mozilla/5.0 (data-inventory script)"}


def get(url, data=None):
    body = urllib.parse.urlencode(data).encode() if data else None
    req = urllib.request.Request(url, data=body, headers=UA)
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read().decode("utf-8", "replace")


def text_of(h):
    h = re.sub(r"<script.*?</script>", " ", h, flags=re.S)
    h = re.sub(r"<[^>]+>", " ", h)
    return re.sub(r"\s+", " ", html.unescape(h)).strip()


def parse_spec(h):
    t = text_of(h)
    spec = {}
    m = re.search(r"8088/\(인증키\)/(\w+)/(\w+)/1/5/?([^\s\"']*)", h)
    if m:
        spec["service"] = m.group(2)
        spec["sample_tail"] = m.group(3)
    host = re.search(r"https?://([a-zA-Z.]+(?::\d+)?)/[^\s\"']*\(인증키\)", h)
    spec["host"] = host.group(1) if host else None
    if "service" not in spec:
        m = re.search(r"\(인증키\)/(\w+)/(\w+)/\d+/\d+/?([^\s\"'<]*)", h)
        if m:
            spec["service"] = m.group(2)
            spec["sample_tail"] = m.group(3)
    # 요청인자: "변수명 타입 설명" 반복. 공통 5개(KEY TYPE SERVICE START END) 뒤의 선택/필수 인자
    req = re.search(r"요청인자 변수명 타입 변수설명 값설명 (.*?) 출력값", t)
    params = []
    if req:
        for name, typ, desc in re.findall(r"([A-Za-z_][A-Za-z0-9_]*) ((?:STRING|String|INTEGER|Integer)\((?:필수|선택)\)) (\S+(?: \S+){0,3})", req.group(1)):
            if name.upper() in {"KEY", "TYPE", "SERVICE", "START_INDEX", "END_INDEX"}:
                continue
            params.append({"name": name, "type": typ, "desc": desc})
    spec["params"] = params
    out = re.search(r"출력값 No 출력명 출력설명 (.*?)(?:메세지 설명|메시지 설명|$)", t)
    fields = []
    if out:
        for no, name, desc in re.findall(r"(\d+) ([A-Za-z_][A-Za-z0-9_.]*) (.+?)(?= \d+ [A-Za-z_]|$)", out.group(1)):
            fields.append({"name": name, "desc": desc.strip()[:60]})
    spec["fields"] = fields
    return spec


def main():
    seen = {}
    for gid, gname in GROUPS.items():
        h = get(f"{BASE}/dataList/{gid}/literacyView.do")
        for oa, title in re.findall(r"(OA-\d+)[^>]*>\s*([^<]+?)(?:&nbsp;|\s)*&gt;", h):
            if oa in seen:
                continue
            seen[oa] = {"oa": oa, "title": html.unescape(title).strip(), "group": gname}
    for oa, d in seen.items():
        page = get(f"{BASE}/dataList/datasetView.do?infId={oa}&serviceKind=1")
        # 제공 형태: 탭 버튼 존재 여부로 판단
        d["has_api"] = "openApiView" in page and ("srvType" in page)
        d["has_file"] = "fileView.do" in page
        link = re.search(r'href="(https?://www\.data\.go\.kr[^"]+)"', page)
        d["external_link"] = link.group(1) if link else None
        try:
            spec_html = get(f"{BASE}/dataList/openApiView.do", {"infId": oa, "srvType": "A", "serviceKind": "1"})
            d.update(parse_spec(spec_html))
        except Exception as e:  # 명세 없는 데이터셋(파일 전용 등)
            d["spec_error"] = str(e)
        print(oa, d.get("service"), d.get("host"), len(d.get("fields", [])), d["title"], file=sys.stderr)
        time.sleep(0.3)
    out = ROOT / "data" / "catalog.json"
    out.write_text(json.dumps(list(seen.values()), ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(seen)} datasets -> {out}", file=sys.stderr)


if __name__ == "__main__":
    main()
