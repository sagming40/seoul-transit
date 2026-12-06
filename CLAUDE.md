# CLAUDE.md

이 저장소에서 일하는 Claude가 지키는 공통 규칙이다.
세션끼리는 기억을 공유하지 않고 기기 · 계정도 여럿이라서 **저장소가 공용 노트**다. 이 파일과 `docs/`가 기억 역할을 한다. 기기와 상관없이 지킬 규칙은 Claude 메모리가 아니라 전부 이 파일에 적는다.
전역 설정은 모든 기기 `~/.claude/CLAUDE.md`. 여기에는 이 프로젝트에만 해당하는 세부만 적는다.

**seoul-transit**: 서울 열린데이터 광장의 교통 데이터(버스 · 도로소통 · 지하철 운행 · 지하철역)를 모아 서로 연결된 정제 데이터로 만든다. 처음 만들 것은 사용자 혼자 쓰는 **출퇴근 판 + 대안**이다 — [decisions/0002](docs/decisions/0002-commute-board.md). 출퇴근 경로(역 · 정류장 · 노선)는 개인 정보라 커밋하지 않는다.

## 확정된 것
- 정제 데이터는 PostgreSQL + PostGIS(Docker, `compose.yaml`, 포트 5441)에 둔다. 파이썬은 CSV로 풀기까지, 넣기 · 정제는 `psql` + `.sql` — [decisions/0001](docs/decisions/0001-postgres-postgis.md).
- 역 기준 키(역명 + 호선)는 아직 **제안** 단계다. 정제(`clean.subway_station`)는 `STATION_CD`를 행 키로, (역명, 호선)을 찾는 열쇠로 썼다(799개 모두 둘 다 겹치지 않음, 2026-12-06).
- 데이터 수집 · 분석 스크립트는 Python 표준 라이브러리만 쓴다(2026-12-06 시작부터, 새 의존성 없음).

- **제안을 확정으로 적지 않는다.** Claude가 추천한 것은 사용자가 OK할 때까지 decisions에 적지 않는다. PLAN에 적을 땐 "제안"으로 표시한다.
- 스택을 고를 때는 stack-research를 먼저 본다(전역 "스택 고를 때").

## 데이터 다루는 규칙
- **키는 `.env`에만** 둔다(`SEOUL_KEY` 일반 · `SEOUL_SUBWAY_KEY` 지하철 실시간 · `DATA_GO_KR_KEY` 공공데이터포털). 스크립트는 `scripts/seoulapi.py`의 `load_keys()`로 읽고, **키 값을 화면 · 파일 · 커밋 · URL 로그에 찍지 않는다.** 확인은 길이만 본다. 앱이 세션 폴더를 옮길 때 `.env`는 복사하지 않는다 — 기기마다 사용자가 직접 넣는다.
- 원본 `data/raw/`는 git에 넣지 않는다(`.gitignore`). 다시 받으려면 `scripts/download.py` → `snapshot.py`. 명세 · 프로필 · 연결 비율(`data/*.json` · `*.txt`)은 커밋한다.
- 지하철 실시간 키는 **하루 1,000회**. 실시간을 여러 번 부르는 작업 전에 몇 회 쓸지 먼저 말한다.
- 서울 API 함정(호출 모듈이 처리하는 것 · 아닌 것)은 [data-inventory 5장](docs/research/data-inventory.md). 새로 겪으면 거기와 DEVLOG에 적는다.
- 숫자는 실측으로 적는다(행 수 · 연결 비율 · 찍어 본 좌표). 조사 날짜를 같이 남긴다.

## 문서 지도 (질문 하나 = 문서 하나)
| 질문 | 문서 |
|---|---|
| 지금 어디까지 왔고 바로 다음에 뭘 해? | [`docs/DEVLOG.md`](docs/DEVLOG.md) "현재 상태" |
| 무엇을 어떤 순서로? 완료 기준은? | [`docs/PLAN.md`](docs/PLAN.md) (진행 현황 2장, 단계 3장) |
| 어떤 데이터가 있고 서로 어떻게 이어져? 못 받는 건? | [`docs/research/data-inventory.md`](docs/research/data-inventory.md) |
| 서비스별 명세 · 필드 빈 값 · 연결 비율 원본 숫자는? | `data/catalog.json` · `data/profile.txt` · `data/joins.txt` · `data/tdata_joins.txt` |
| 정제 결과가 맞게 붙었나? (연결 비율 · 안 붙은 것) | `data/checks/*.txt` — 다시 만들기 `python scripts/db.py load` → `run sql/10_subway.sql sql/20_bus.sql sql/30_road.sql sql/40_facility.sql` → `check subway bus road facility m0` (M0 완료 기준 한눈에: `data/checks/m0.txt`) |
| 왜 이렇게 정했어? | [`docs/decisions/`](docs/decisions/README.md) |

**문서 규칙** — 기본은 전역 설정의 "문서 체계" 절이다. 이 저장소에서 전역과 다르게 둔 것은 없다(`docs/research/`는 전역 "스택 고를 때"가 정한 조사 메모 자리다).

## 작업 방식
기본은 전역 설정의 "작업 방식" 절이다. 이 저장소에서 다르게 둔 것은 없다.

## 시작할 때
```powershell
git status              # 커밋 안 된 변경이 있으면 먼저 사용자에게 알린다
git pull --ff-only      # 다른 기기에서 push한 것 받기. 실패하면 멈추고 원인 보고
```
그다음 DEVLOG "현재 상태"를 읽는다. `.env`가 없거나 키가 비어 있으면 사용자에게 넣어 달라고 한다(`PGPASSWORD`는 로컬 DB용이라 아무 값이나 된다). 정제 작업이면 Docker Desktop을 켜고 `docker compose up -d`. `PGPASSWORD`는 볼륨을 처음 만들 때만 DB에 들어간다 — 나중에 `.env`를 바꾸면 컨테이너 안에서 `ALTER USER transit PASSWORD ...`로 맞춘다(값은 stdin으로 넘기고 찍지 않는다). 이 기기가 아래 "기기" 표에서 비어 있으면 경로 · 도구를 물어 채운다.

## 끝날 때
- DEVLOG: 맨 위에 날짜 블록을 더하고 "현재 상태"를 고친다(형식은 전역 "PLAN · DEVLOG").
- PLAN: 끝낸 항목에 체크하고 2장 진행 현황 표를 고친다.
- 커밋하고 **push까지** 한다. 원격은 GitHub `sagming40/seoul-transit`, 브랜치 `main`.

## 기기
| 기기 | 계정 | 경로 | 메모 |
|---|---|---|---|
| 집 PC | 개인(Pro) | `D:\_dev\seoul-transit` | 2026-12-06 시작. Python 3.13(PATH) |
| 회사 PC | 회사(Ultra) | ⬜ | |
| 노트북 | 개인(Pro) | ⬜ | |

기기별 도구 현황은 `~/.claude/DEVTOOLS.md`.

## 말투
대화 말투는 전역 설정을 따른다. 문서 · 주석은 "~한다" 평서문.
