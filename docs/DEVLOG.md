# 개발 일지

> 겪은 일 · 막힌 일 · 그때 배운 것을 적는다. **최신이 위.**
> 진행 상황은 [PLAN.md](PLAN.md), 데이터 조사 결과는 [research/data-inventory.md](research/data-inventory.md).

## 현재 상태
| 항목 | 내용 |
|---|---|
| 단계 | M1 · 만들 것 정하기 |
| 진행 중 | M1 작업 끝(출퇴근 판 + 대안, [decisions/0002](decisions/0002-commute-board.md)), M1 닫기 점검 전 |
| 다음에 할 일 | **회사 PC에서**: stack-research `stacks/mobile.md` 깊은 조사 → 스택 고르기([research/stack-candidates.md](research/stack-candidates.md), 제안 Kotlin + Compose + Glance) → M1 닫기 점검 → M2 설계 |
| 기기별로 할 일 | 회사 PC: 처음 여는 기기라 CLAUDE.md "기기" 표 채우기, `.env`에 키 3개 + `PGPASSWORD`, Docker로 DB 띄우고 `db.py load` → `run sql/10 ~ 40`, Android SDK 없음(DEVTOOLS) |

---

## 2026-12-06 (12) · 세션 마무리 — 이후 작업은 회사 PC로 (집 PC)

### 한 일
- 사용자 결정: 스택은 회사 PC에서 모바일 스택 깊은 조사를 마친 뒤 정하고, 그 뒤 작업도 회사 PC에서 한다(사용량 · 판단이 많이 드는 일은 회사 PC로 — 전역 "이 기기와 계정").
- 이 세션(M0 닫은 뒤): DB 비밀번호를 `.env`에 맞춤(HeidiSQL 연결됨), M1 후보 비교 → 출퇴근 판 + 대안 결정, 열차 위치 · 연착 계산 가능 여부 확인, 스택 후보 정리.

### 막힌 것
- 증상: `.env`의 `PGPASSWORD`를 바꾼 뒤 HeidiSQL · `db.py` 모두 `password authentication failed`. 원인: `POSTGRES_PASSWORD`는 볼륨을 처음 만들 때만 DB에 들어간다. 해결: 컨테이너 안(로컬 trust)에서 `ALTER USER transit PASSWORD`, 값은 stdin으로 넘김. `db.py`로 `clean.subway_station` 799행 읽힘. 배운 것: CLAUDE.md "시작할 때"에 적어 둠.

### 이번 세션 커밋
- `2fcab66` docs: M0 닫기 (✅ 2026-12-06)
- `caf174c` docs: PGPASSWORD를 바꿨을 때 DB 비밀번호 맞추는 법
- `1a3585a` docs: M1 후보 비교 (라이브 맵 · 역세권 분석 · 출퇴근 판)
- `d69c6d0` docs: M1 후보 더 보기
- `8c27884` docs: M1 후보 D — 내 경로 열차 위치 · 도착 예정 가능 여부
- `89ff093` docs: M1 결정 — 출퇴근 판 + 대안 (decisions/0002)
- `54e7f14` docs: 출퇴근 판 스택 후보 (안드로이드 · 위젯)
- stack-research `34af327` docs: 모바일 스택 짧은 판

### 다음에 할 일 (회사 PC)
- stack-research `stacks/mobile.md`를 다른 층과 같은 절로 채우기(후보 더: Compose Multiplatform · KMP · MAUI · Capacitor 등) → 이 저장소 스택 결정 `decisions/0003`
- M1 닫기 점검(`milestone-close`) → M2 설계: 디자인 방향 · 목업, 포그라운드 서비스 · 알림 방식, 정적 데이터 내보내기, 출퇴근 경로 받기(커밋 안 함), 평일 출퇴근 시간에 연착 계산 실제로 돌려 보기

## 2026-12-06 (11) · 출퇴근 판 스택 후보 (집 PC)

### 한 일
- 사용자: 이번엔 폰 화면이 주라 스택부터 정하자, 참고는 개인 개발자의 모바일 앱 '실시간지하철'(느낌만 참고, 화면을 따라 만들지 않는다). 폰은 **안드로이드**, 위젯 · 알림은 **있으면 좋음**, 모바일 스택 조사는 **필요한 것만 짧게, 깊이는 회사 PC**.
- stack-research에 모바일 층이 없어서 `stacks/mobile.md` 짧은 판을 넣었다(stack-research `34af327`): Kotlin + Compose · Flutter · React Native · PWA, 버전은 Google Maven · GitHub · Flutter 릴리스 JSON · pub.dev · npm으로 확인.
- 이 프로젝트 비교 → `docs/research/stack-candidates.md`. 제안: Kotlin + Jetpack Compose + Glance.

### [설계]
- 위젯 화면은 Flutter든 RN이든 결국 안드로이드 쪽 코드다(Flutter `home_widget` 문서 "Setup Android" = Glance 또는 XML).
- 위젯은 30분(`updatePeriodMillis`) · 15분(WorkManager)보다 자주 스스로 갱신되지 않는다(공식 문서) → 출퇴근 중 실시간 표시는 포그라운드 서비스 + 계속 갱신되는 알림으로 *(판단)*.
- 서울 API가 `http://`라 안드로이드 평문 HTTP 허용 설정이 두 호스트에 필요하다. 키는 빌드 설정에서 읽고 커밋하지 않는다.

### 다음에 할 일
- 사용자가 스택을 고르면 `decisions/0003` → M1 닫기 점검 → M2 설계

## 2026-12-06 (10) · M1 결정: 출퇴근 판 + 대안 (집 PC)

### 한 일
- 사용자 답: 역세권 분석은 남기고 후보를 더 보자, 원래 출퇴근 때 쓰려던 것 → 후보 D ~ H를 더 뽑았고(m1-candidates 6장), **D 출퇴근 판 + 대안**으로 정했다 → `decisions/0002`.
- "내 경로 열차가 지금 어디 있고 언제 오나": 스냅샷 한 장으로 필드 확인. 위치는 역 단위, 도착 남은 초는 1,045행 중 378행만, 위치 ↔ 도착은 열차번호로 잇는다. 30초 ~ 1분 갱신이면 하루 약 480회로 실시간 키 한도 안.
- "몇 분 연착 예정인가": 시간표와 열차번호를 맞춰 잰다(일반 키 50회). 2호선 7/8 · 7호선 8/8 맞음, 시간표보다 0.1 ~ 6.4분 늦음(일요일 17:40대). 1호선은 5/9 — m1-candidates 7장.

### 막힌 것
- 증상: 2호선 실시간 열차번호가 시간표에 없음(8대 중 5대). 원인: 실시간 `8282` = 시간표 `2282`처럼 앞자리가 다르다. 해결: 뒤 3자리로 맞추니 7/8. 배운 것: 7호선은 번호가 그대로 같고 1호선 코레일 구간은 또 다르다 — 노선마다 맞추는 규칙을 따로 둬야 한다.
- 뒤 3자리만 보면 하루 중 다른 열차와도 맞는다(1호선 509분 차이). 가까운 시각 하나로 골라야 한다.

### 다음에 할 일
- M1 닫기 점검(`milestone-close`) → M2 설계: 화면을 어디에 띄울지(휴대폰), 스택(stack-research), 출퇴근 경로 받기, 평일 출퇴근 시간에 연착 계산 실제로 돌려 보기

## 2026-12-06 (9) · M1 후보 비교 (집 PC)

### 한 일
- 후보 셋(라이브 맵 · 역세권 분석 · 출퇴근 판)을 정제 데이터와 호출 한도로 비교했다 → `docs/research/m1-candidates.md`.
- 라이브 맵: 열차 위치는 노선마다 1회라 실시간 키 하루 1,000회로 약 28분마다, 도착(`ALL` 3회)만 쓰면 약 4.3분마다. 버스 720개 노선은 개발계정으로 하루 한 바퀴 남짓. 상시 수집기도 필요.
- 역세권 분석 실측(12/1 하루치): 서울 범위 역 단지 415, 지하철 승차 붙음 370, 300m 안 정류장 있음 354, 단지당 정류장 중앙 7 · 노선 11. 버스 ÷ 지하철 승차는 미아사거리 1.09 · 홍제 1.02가 높고, 부평 · 부천 같은 서울 밖 역은 0에 가깝다.
- 출퇴근 판: 경로 하나 1분 갱신 2시간이면 서비스마다 하루 약 120회.

### 막힌 것
- 증상: 승하차 합계에서 `invalid input syntax for type integer: "155.0"`. 원인: 버스 승하차 인원이 `155.0`처럼 소수 문자열로 온다. 해결: `numeric`으로 바꾼다. 배운 것: 승하차 인원 열은 `::int`가 아니라 `::numeric`.
- 사전 검증에서 발견: 정류장 · 승하차가 서울 버스만 담아서 서울 밖 역은 버스 쪽이 비어 보인다. 역세권 분석 범위는 서울 안 역으로 잡아야 한다.

### 다음에 할 일
- 사용자 선택 → `decisions/0002` · PLAN M1 체크 → M2 단계 설계

## M0 · 데이터 조사 · 정제 (2026-12-06, 집 PC) — ✅
서울 교통 데이터 40개 조사 · 연결 열쇠 실측, PostgreSQL + PostGIS에 역 · 버스 · 도로 · 역 시설 정제(`sql/10 ~ 40`), 닫기 점검 구현됨 15 · 다름 1 · 빠짐 0. 날짜 블록 (1) ~ (8)은 [archive/DEVLOG_M0.md](archive/DEVLOG_M0.md).
