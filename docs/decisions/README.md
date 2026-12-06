# decisions — 결정 기록

> "왜 이렇게 정했나"를 남긴다. 결정 하나 = 파일 하나.
> 진행 상황은 [PLAN.md](../PLAN.md).

- 파일 이름: `NNNN-영문-slug.md` (4자리 번호, 순서대로)
- 지난 결정은 고치지 않는다. 뒤집으면 새 파일을 만들고 옛 파일 상태만 `대체됨 → NNNN`으로 바꾼다.

| 번호 | 결정 | 상태 |
|---|---|---|
| [0001](0001-postgres-postgis.md) | 정제 데이터는 PostgreSQL + PostGIS(Docker), 파이썬은 psql을 거쳐 넣는다 | 채택 |
