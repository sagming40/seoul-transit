"""파일로만 주는 데이터를 data/raw/files/ 로 받는다(키 필요 없음).

출처 세 곳의 다운로드 방식(브라우저에서 확인, 2026-12-06):
- 서울 열린데이터 광장: POST https://datafile.seoul.go.kr/bigfile/iot/inf/nio_download.do?useCache=false
  (infId=OA-…, seq=파일 번호, infSeq=1). seq는 데이터셋 파일 탭의 downloadFile('번호').
- TOPIS 자료실: POST https://topis.seoul.go.kr/downloadFileRefRoom.do
  (apndFileNm, apndFilePathNm, bdwrSeq, blbdDivCd — 페이지의 fn_refRoomFileDown 인자 그대로).
- T-Data(서울교통빅데이터플랫폼): GET https://t-data.seoul.go.kr/dataprovide/download.do?id=파일ID

공공데이터포털 파일 중 직접 받는 것(버스운행순서 15134532)은 다운로드 버튼으로만 받았다
(캡차가 붙을 수 있어 스크립트로 돌리지 않는다). 나머지 포털 파일은 위 세 곳으로 연결된다.
새 달 파일은 seq · 파일 경로가 바뀌므로 페이지에서 다시 찾아 아래 표를 고친다.
"""
import urllib.parse
import urllib.request

from seoulapi import ROOT

OUT = ROOT / "data" / "raw" / "files"
OUT.mkdir(parents=True, exist_ok=True)

SEOUL = [  # (저장 이름, infId, seq)
    ("OA-15066_버스노선기본정보_20261102.xlsx", "OA-15066", "75"),
    ("OA-15064_2024_교통량조사자료.pdf", "OA-15064", "20"),
]
TOPIS = [  # (저장 이름, apndFileNm, apndFilePathNm, bdwrSeq, blbdDivCd)
    ("TOPIS_버스운행노선현황_202610.xlsx", "2026.10월 인가현황(TOPIS).xlsx", "179422362554575618488070812713.xlsx", "6305", "09"),
    ("TOPIS_교통량_202601.xlsx", "01월 서울시 교통량 조사자료(2026).xlsx", "177190928508253307893746335885.xlsx", "5609", "08"),
    ("TOPIS_교통량_202602.xlsx", "02월 서울시 교통량 조사자료(2026).xlsx", "177520057663356599185297373501.xlsx", "5663", "08"),
    ("TOPIS_교통량_202603.xlsx", "03월 서울시 교통량 조사자료(2026).xlsx", "177698699794458381860469048095.xlsx", "5707", "08"),
    ("TOPIS_교통량_202604.xlsx", "04월 서울시 교통량 조사자료(2026).xlsx", "177925154884860650157513161658.xlsx", "5763", "08"),
    ("TOPIS_교통량_202605.xlsx", "05월 서울시 교통량 조사자료(2026).xlsx", "178236402013863762628802881200.xlsx", "5997", "08"),
    ("TOPIS_교통량_202606.xlsx", "06월 서울시 교통량 조사자료(2026).xlsx", "178461890821166013770736871554.xlsx", "6055", "08"),
    ("TOPIS_교통량_202607.xlsx", "07월 서울시 교통량 조사자료(2026).xlsx", "178761876764469013630169431442.xlsx", "6114", "08"),
    ("TOPIS_교통량_202608.xlsx", "08월 서울시 교통량 조사자료(2026).xlsx", "178962351810471018380629399354.xlsx", "6184", "08"),
    ("TOPIS_교통량_202609.xlsx", "09월 서울시 교통량 조사자료(2026).xlsx", "179196448990373363098567641048.xlsx", "6230", "08"),
    ("TOPIS_교통량_202610.xlsx", "10월 서울시 교통량 조사자료(2026).xlsx", "179454567926875940541793492247.xlsx", "6319", "08"),
]
TDATA = [  # (저장 이름, 파일 ID) — 파일 ID는 trafficdataviewfile.do?data_id= 페이지의 filedata_selectbox option 값
    ("TDATA_대표노선정보.csv", "10252"),
    ("TDATA_지하철역_GEOM.csv", "10229"),      # data_id 36
    ("TDATA_노선별좌표정보.csv", "10249"),      # 56
    ("TDATA_노선링크.csv", "10250"),            # 57
    ("TDATA_노선정보.csv", "10246"),            # 53
    ("TDATA_노드정보.csv", "10206"),            # 13
    ("TDATA_정류장정보.csv", "10257"),          # 64
    ("TDATA_구간정보.csv", "10254"),            # 61
    ("TDATA_노선별경유노드.csv", "10251"),      # 58
    ("TDATA_구간링크.csv", "10255"),            # 62 (61MB)
    ("TDATA_1시간소통정보_구간별.csv", "10208"),  # 15 (77MB)
    ("TDATA_재차인원_노선_구간.csv", "10218"),   # 25
    ("TDATA_노선구간속도_시간.csv", "10232"),    # 39
]
# 일 단위 zip(지하철 출도착 data_id 20007 · 교통카드 이용 20006)은 하루치가 0.5 ~ 0.9GB라 받지 않았다.


def fetch(name, url, data=None):
    body = urllib.parse.urlencode(data).encode() if data else None
    req = urllib.request.Request(url, data=body, headers={"User-Agent": "seoul-data-inventory"})
    with urllib.request.urlopen(req, timeout=180) as r:
        b = r.read()
    (OUT / name).write_bytes(b)
    print(f"{name:45} {len(b):>10} bytes")


if __name__ == "__main__":
    for name, inf, seq in SEOUL:
        fetch(name, "https://datafile.seoul.go.kr/bigfile/iot/inf/nio_download.do?useCache=false",
              {"infId": inf, "seq": seq, "infSeq": "1", "seqNo": ""})
    for name, nm, path, bdwr, div in TOPIS:
        fetch(name, "https://topis.seoul.go.kr/downloadFileRefRoom.do",
              {"apndFileNm": nm, "apndFilePathNm": path, "bdwrSeq": bdwr, "blbdDivCd": div})
    for name, fid in TDATA:
        fetch(name, f"https://t-data.seoul.go.kr/dataprovide/download.do?id={fid}")
