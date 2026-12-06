"""T-Data(서울교통빅데이터플랫폼, t-data.seoul.go.kr) 목록을 긁어 data/tdata_catalog.json 으로 남긴다.

목록 페이지는 서버에서 그려져서 키 없이 GET으로 읽힌다(2026-12-06 확인).
  /dataprovide/trafficdatalist.do?categoryLargeList=CATE_N1_{n}&detailSearchYn=Y&pageIndex={p}
카드 하나 = 데이터 하나. 같은 데이터가 파일(trafficdataviewfile.do)과 OpenAPI(trafficdataviewopenapi.do)로
따로 올라 있으면 카드가 둘이다.
"""
import html
import json
import re
import time
import urllib.request

from seoulapi import ROOT

BASE = "https://t-data.seoul.go.kr/dataprovide/trafficdatalist.do"
CATS = {1: "C-ITS", 2: "교통위반", 3: "기타", 4: "녹색교통지역", 5: "대중교통", 6: "도로", 7: "버스",
        8: "보도", 9: "시설물", 10: "자동차", 11: "자전거", 12: "주차", 13: "지하철", 14: "환경"}

CARD = re.compile(r'<a href="/dataprovide/trafficdataview(file|openapi)\.do\?data_id=(\d+)"(.*?)</a>', re.S)


def text(cls, block, all_=False):
    found = re.findall(rf'class="{cls}[^"]*"[^>]*>(.*?)</', block, re.S)
    found = [html.unescape(re.sub(r"\s+", " ", f)).strip() for f in found]
    return found if all_ else (found[0] if found else "")


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "seoul-data-inventory"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8", "replace")


def parse(page):
    out = []
    for kind, did, block in CARD.findall(page):
        info = dict(zip(text("document_information_title", block, True),
                        text("document_information_text", block, True)))
        out.append({
            "kind": "file" if kind == "file" else "api",
            "id": did,
            "labels": text("data_slider_label", block, True),
            "title": text("result_card_title", block),
            "desc": text("result_card_maintext", block),
            "org": info.get("제공기관", ""),
            "updated": info.get("수정", ""),
            "views": info.get("조회", ""),
            "downloads": info.get("다운로드", ""),
            "tags": text("sharp_word", block),
        })
    return out


if __name__ == "__main__":
    rows, seen = [], set()
    for n, cat in CATS.items():
        p = 1
        while True:
            items = parse(get(f"{BASE}?categoryLargeList=CATE_N1_{n}&detailSearchYn=Y&pageIndex={p}"))
            new = [i for i in items if (i["kind"], i["id"], cat) not in seen]
            if not new:
                break
            for i in new:
                seen.add((i["kind"], i["id"], cat))
                rows.append({"category": cat, **i})
            p += 1
            time.sleep(0.3)
        print(f"{cat:8} {sum(1 for r in rows if r['category'] == cat):>4}")
    (ROOT / "data" / "tdata_catalog.json").write_text(json.dumps(rows, ensure_ascii=False, indent=1), encoding="utf-8")
    print("합계", len(rows))
