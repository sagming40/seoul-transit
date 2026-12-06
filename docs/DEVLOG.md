# 개발 일지

> 겪은 일 · 막힌 일 · 그때 배운 것을 적는다. **최신이 위.**
> 진행 상황은 [PLAN.md](PLAN.md), 데이터 조사 결과는 [research/data-inventory.md](research/data-inventory.md).

## 현재 상태
| 항목 | 내용 |
|---|---|
| 단계 | M1 · 만들 것 정하기 |
| 진행 중 | 없음 (M0 ✅ 2026-12-06) |
| 다음에 할 일 | PLAN 1장 후보 셋 중 고르기 → `decisions/`. 역 기준 키(`STATION_CD` 행 키 + (역명, 호선))를 확정할지도 같이 |
| 기기별로 할 일 | 다른 기기는 `.env`에 키 3개 + `PGPASSWORD`(아무 값)를 넣어야 함 |

---

## M0 · 데이터 조사 · 정제 (2026-12-06, 집 PC) — ✅
서울 교통 데이터 40개 조사 · 연결 열쇠 실측, PostgreSQL + PostGIS에 역 · 버스 · 도로 · 역 시설 정제(`sql/10 ~ 40`), 닫기 점검 구현됨 15 · 다름 1 · 빠짐 0. 날짜 블록 (1) ~ (8)은 [archive/DEVLOG_M0.md](archive/DEVLOG_M0.md).
