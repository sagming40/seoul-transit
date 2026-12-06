# 출퇴근 판 스택 후보

> **출퇴근 판([decisions/0002](../decisions/0002-commute-board.md))을 무엇으로 만들지 비교하는 조사 메모다.** 고른 결과는 사용자가 정한 뒤 `decisions/`에 둔다.
> 스택 공통 조사는 stack-research `stacks/mobile.md`(짧은 판, 2026-12-06 이 조사로 넣음)가 원본이고, 여기엔 이 프로젝트 조건에 맞춘 판단만 적는다. 2026-12-06 집 PC.

## 1. 조건 (2026-12-06 사용자 답)

- 폰은 **안드로이드**. 쓰는 사람은 사용자 한 명.
- 앱을 안 열어도 보이는 것(홈 화면 위젯 · 열차 다가오면 알림)이 **있으면 좋다**.
- 운영 서버 없음. 실시간 API는 폰에서 바로 부른다(경로 하나라 한도 안, [m1-candidates](m1-candidates.md) 4 · 6장).
- 이 PC에 이미 있는 것(`~/.claude/DEVTOOLS.md` 집 PC): Android Studio 2025.3 · Android SDK(platform 36 · 37, emulator, AVD Pixel 8) · Flutter 3.47.1 · Node 24 · JDK 25.

## 2. 스택과 상관없이 정해지는 것

- **위젯은 어느 스택이든 안드로이드 쪽 코드다.** Flutter `home_widget`도 위젯 화면은 Kotlin + Jetpack Glance나 XML로 짠다(문서 "Setup Android"). React Native는 커뮤니티 라이브러리로 JS에서 짤 수 있다.
- **위젯은 스스로 자주 갱신되지 않는다**: `updatePeriodMillis`는 30분에 한 번보다 자주 오지 않고(AppWidgetProviderInfo 문서), WorkManager 주기 작업은 최소 15분(PeriodicWorkRequest 문서). → "n분 후 도착"을 30초마다 바꾸려면 출퇴근하는 동안만 도는 **포그라운드 서비스 + 계속 갱신되는 알림**이 필요하다 *(판단)*. 이것도 안드로이드 쪽 코드다. 어떤 서비스 유형 · 권한이 맞는지는 M2에서 확인한다.
- **키**: 앱이 폰에서 바로 부르니 키가 앱 안에 들어간다. 빌드 설정(`local.properties` 등)에서 읽어 넣고 커밋하지 않는다. 내 폰에만 까는 앱이라 이 정도로 둔다 *(판단)*.
- **서울 API는 `http://`다**(`seoulapi.py` 호스트). 안드로이드는 기본으로 평문 HTTP를 막으니 두 호스트만 허용하는 네트워크 보안 설정이 필요하다.
- **정적 데이터**(역 · 정류장 · 노선 · 대안 찾기용 300m 이웃 · 시간표)는 PostGIS에서 뽑아 앱에 넣는다(SQLite 파일 등). 폰은 DB 서버에 붙지 않는다.

## 3. 후보

| | Kotlin + Jetpack Compose + Glance | Flutter (+ home_widget) | React Native + Expo |
|---|---|---|---|
| 앱 화면 | Compose (Kotlin) | Dart 위젯 | React (TS) |
| 홈 화면 위젯 | Glance — Compose와 비슷한 방식, **같은 언어** | Kotlin · Glance로 따로, 앱과 데이터만 공유 | `react-native-android-widget`(커뮤니티) |
| 계속 갱신되는 알림 · 포그라운드 서비스 | 바로 | 플랫폼 채널로 Kotlin 코드 | 네이티브 모듈 또는 라이브러리 |
| 이 PC 준비 | 다 있음(Android Studio · SDK) | Flutter 3.47.1 있음(최신 3.50.2) | Node만, Expo · RN은 프로젝트에서 받음 |
| 새로 배우는 것 | Kotlin · Compose(사용자에게 새 언어) | Dart(설치는 돼 있음) + 위젯용 Kotlin 조금 | 거의 없음(React · TS) + 안드로이드 쪽 조금 |
| iOS로 넓히기 | 안 됨 | 됨 | 됨 |
| 버전(2026-12-06) | Kotlin 2.5.0 · Compose BOM 2026.12.00 · Glance 1.2.0 · AGP 9.5.3 | 3.50.2 · home_widget 0.10.0 | RN 0.88.1 · Expo SDK 58.1.1 · react-native-android-widget 0.26.1 |

- PWA는 위젯이 안 돼서 뺐다.

## 4. 제안 (Claude, 사용자 확인 전)

- **Kotlin + Jetpack Compose + Glance**를 제안한다. 이 앱에서 가장 중요한 "앱을 안 열어도 보이는 것"(위젯 · 계속 갱신되는 알림)이 어느 스택이든 Kotlin 쪽 일이라, 앱까지 Kotlin으로 하면 한 언어 · 한 UI 방식으로 끝난다. 안드로이드만 쓰니 Flutter · RN의 장점(iOS)을 쓸 일이 없다. 이 PC에 도구가 다 있다.
- 감수할 것: Kotlin · Compose가 새로 배우는 것이다. 나중에 아이폰으로 바꾸면 다시 짜야 한다.
- 정하면 그다음(M2 설계): 디자인 방향 → 목업 → DESIGN, 포그라운드 서비스 · 알림 방식 확인, 정적 데이터 내보내기 형식.
