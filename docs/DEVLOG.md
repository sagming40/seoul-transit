# 개발 일지

> 겪은 일 · 막힌 일 · 그때 배운 것을 적는다. **최신이 위.**
> 진행 상황은 [PLAN.md](PLAN.md), 데이터 조사 결과는 [research/data-inventory.md](research/data-inventory.md).

## 현재 상태
| 항목 | 내용 |
|---|---|
| 단계 | M0 · 데이터 조사 · 정제 |
| 진행 중 | 조사 끝(서울 · 공공데이터포털 · T-Data). 정제 시작 전 |
| 다음에 할 일 | 역 연결표 정제 (DB 컨테이너는 떠 있음) |
| 기기별로 할 일 | 다른 기기는 `.env`에 키 3개 + `PGPASSWORD`(아무 값)를 넣어야 함 |

---

## 2026-12-06 (3) · T-Data 훑기 · 정제 DB 결정 (집 PC)

### 한 일
- T-Data(서울교통빅데이터플랫폼) 목록 381개를 긁어 `data/tdata_catalog.json`으로 남겼다(`scripts/tdata_catalog.py`).
- 지금 데이터와 겹치거나 메워 주는 파일 12개를 받고(약 270MB, `download_files.py` `TDATA` 표) 연결 비율을 쟀다(`scripts/tdata_joins.py` → `data/tdata_joins.txt`). 정리는 [data-inventory 4.3](research/data-inventory.md).
- 쓸모가 큰 것: 정류장 정보(서울 키 정류장 ID 99.9% · ARS 100%), 노선별 경유노드 + 노드정보(노선 선 모양), 재차인원(구간 × 시간대), 1시간 소통정보(도로 링크 99.3%, 5일 × 24시간 속도).
- 지하철역_GEOM은 서울 키 `subwayStationMaster`와 784행이 완전히 같았다.
- 정제 저장소를 PostgreSQL + PostGIS(Docker `postgis/postgis:18-3.7`, 포트 5441)로 정했다. 파이썬은 CSV로 풀기까지, 넣기 · 정제는 `psql` + `.sql`(표준 라이브러리 규칙 유지) — [decisions/0001](decisions/0001-postgres-postgis.md). `compose.yaml` 추가, `.env`에 `PGPASSWORD`.
- 사용자가 `docker compose up -d`로 띄움. 확인: PostgreSQL 18.7 · PostGIS 3.7.0, `spatial_ref_sys`에 5181 있음, TM 원점 (200000, 500000) → (127, 38)으로 변환됨.

### 막힌 것
- **브라우저 JS 결과가 길면 잘림** — 목록을 브라우저에서 뽑다가 막혔다. 목록 페이지가 서버에서 그려지는 걸 확인하고 curl · Python으로 바꿨다.
- 배운 것: 버스 노선링크 · 구간링크의 링크ID는 BIS 자체 링크라 도로 서비스링크와 1.9%만 맞는다. 버스와 도로 소통은 링크 ID로 바로 안 이어지고, 좌표로 붙여야 한다 *(판단)*.
- 배운 것: T-Data OpenAPI는 별도 키(서울시 통합로그인 + 활용신청, 하루 1,000회)지만 같은 데이터가 파일로 있어서 지금은 필요 없다.

### 이번 세션 커밋
- `e91ba3b` data: T-Data 목록 훑기 · 파일 12개 연결 비율
- 이 블록과 함께: decisions/0001 · compose.yaml

### 다음에 할 일
- 역 연결표
- T-Data 지하철 출도착 · 교통카드 이용(하루 0.5 ~ 0.9GB)은 만들 것을 정한 뒤에 받을지 결정

## 2026-12-06 (2) · 서울 키로 못 받던 7개 보완 (집 PC)

### 한 일
- 그룹의 나머지 7개를 브라우저로 열어 정체를 확인했다: 버스 실시간 API 4개(공공데이터포털) · 파일 2개(서울) · TOPIS 링크 1개. 정리는 [data-inventory 4장](research/data-inventory.md).
- 파일 15개를 받았다(`data/raw/files/`, 다시 받기 `scripts/download_files.py`): 버스노선 기본정보 엑셀, TOPIS 운행노선 현황 · 2026년 1 ~ 10월 교통량 엑셀, 교통량 PDF(2024), T-Data 대표 노선, 포털 버스운행순서.
- 엑셀은 의존성 없이 읽는 `scripts/xlsx.py`를 만들었다(zip + XML).
- 연결: 버스노선 기본정보 노선번호 ↔ `busRoute` 100%, 교통량 지점번호 ↔ `SpotInfo` 100%, 대표 노선 표가 분기 노선(110A · 110B)을 묶는 열쇠임을 확인.
- 버스 실시간 API 호출 모듈 `busapi.py` · 탐색 `probe_bus.py`를 만들어 돌렸으나 전부 401.
- 프로젝트 CLAUDE.md 추가(`73f4b28`).

### 막힌 것
- **버스 실시간 API 17개 오퍼레이션 전부 HTTP 401 "등록되지 않은 서비스키"** — 원인은 활용신청 전. 사용자가 5개 서비스를 신청하자 포털 안내("1 ~ 2시간 뒤")와 달리 바로 통했다. 18개 중 15개 정상, 결과 없음 3개(저상버스 2 · 지하철 경로 1). 버스 ID는 서울 키 데이터와 같은 체계(27/27), `posX/posY`는 EPSG:5181인데 `tm.py` 변환값이 `gps`와 늘 5.3m 차이.
- **서울 데이터셋 페이지가 curl로는 기본 페이지만 옴**(`datasetView.do?infId=` 는 302 → 세션 붙은 주소). 브라우저 안에서 `fetch('/dataList/OA-…/F/1/datasetView.do')`로 읽었다. 파일 다운로드는 `datafile.seoul.go.kr/.../nio_download.do`에 POST(infId · seq).
- **다운로드 파일 이름이 EUC-KR이라 깨짐** — 저장할 때 이름을 직접 정했다.
- **T-Data csv는 칸마다 BOM이 끼어 있음** — 읽을 때 `﻿`를 지운다.
- 배운 것: 공공데이터포털 파일 대부분은 "기관 사이트 바로가기"라 결국 서울 · TOPIS · T-Data로 돌아온다. 교통 전용 플랫폼 T-Data가 따로 있다.

### 이번 세션 커밋
- `73f4b28` docs: 프로젝트 CLAUDE.md 추가
- 이 블록과 함께: 파일 데이터 · 버스 API 탐색, data-inventory 4장

### 다음에 할 일
- 버스 실시간을 쓸 거면 운영계정 트래픽 신청 여부(개발계정 하루 1,000회 = 720개 노선 한 바퀴 남짓)
- T-Data 목록 훑기

## 2026-12-06 (1) · 데이터 조사와 문서 세트 시작 (집 PC)

### 한 일
- 서울 열린데이터 광장 인기그룹 4개(버스운행 · 실시간도로소통 · 지하철 운행 · 지하철역)에서 데이터셋 40개를 찾고, 서울 키로 부를 수 있는 33개를 전부 받았다. 결과와 연결 비율은 [data-inventory](research/data-inventory.md).
- 그룹 밖이지만 필요해서 `subwayStationMaster`(역 좌표) · 일별 승하차(지하철 · 버스)도 받았다.
- 의존성 없이 표준 라이브러리만 쓴다: 호출 모듈 `scripts/seoulapi.py`, TM → 위경도 변환 `scripts/tm.py`.
- 원본(`data/raw/`)과 `.env`는 git에서 뺐다. 다시 받으려면 `scripts/download.py` → `snapshot.py`.

### 막힌 것
- **사이트 검색 결과가 curl로 안 나옴** — 목록이 화면 스크립트로 그려진다. 그룹 페이지(`/dataList/{번호}/literacyView.do`)는 서버에서 그려져서 거기서 OA 번호를 뽑았고, 명세(`openApiView.do`)는 GET이면 404, **POST로 부르면 나온다**.
- **도로 서비스 대부분이 json을 거부**(ERROR-301) — xml만 받는다. 호출 모듈이 json 실패 시 xml로 다시 부르게 했다.
- **첫차 · 막차 ERROR-300(필수 값 누락)** — 명세 표에 없는 세 번째 인자 요일(1 평일 · 2 토 · 3 휴일)이 필수였다. sample URL `01호선/1/1`에서 찾았다.
- **도로 보간점 끝 10,895행이 빈 행** — 다시 불러도 같아서 서버 원본 문제. 보간점이 없는 링크 244개는 `LinkVerInfo`(돌발 링크 Vertex)로 채워 5,337개 전부 선 모양을 얻었다.
- **버스 정류장 위치의 필드 이름이 뒤바뀜** — `STOPS_NO`가 노드 ID, `NODE_ID`가 ARS 번호. 이름대로 붙이면 0%, 바꿔 붙이면 85%.
- 배운 것: 지하철은 코드 체계가 4개(4자리 역코드 · 외부코드 · 실시간 10자리 · 시설 코드)라 숫자보다 **역 이름이 99% 이상 맞는 실질 공통 열쇠**다. 도로 좌표는 EPSG:5181로 보면 금화터널 · 안국역 · 대한문이 제자리에 찍힌다(기준점 대조로 정밀 오차는 안 봄).

### 이번 세션 커밋
- `be18be9` init: 서울 열린데이터광장 데이터 수집 (사용자가 직접)
- `2f7b306` docs: PLAN · DEVLOG 시작
- 프로젝트 CLAUDE.md 추가(데이터 다루는 규칙: 키는 `.env`에만 · 원본 git 제외 · 지하철 실시간 1,000회)

### 다음에 할 일
- 정제 저장 형식 정하기(제안: SQLite 파일 하나, 표준 라이브러리로 됨)
- 역 연결표 → 버스 → 도로 링크 → 역 시설 순으로 정제
