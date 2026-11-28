# 소규모 매장 예약 서비스 — 첫 버전 기획·설계 (PRD)

> 작성 상태: AI 초안 검수 완료, 기준 요구사항은 `SPEC.md`.

---

## 1. 문제 정의

### 누구의 어떤 문제인가

| 대상 | 문제 |
|---|---|
| **사장님** (직원 1~5명 미용실·네일숍·필라테스) | 시술 중에는 전화·메신저에 바로 답할 수 없다. 예약이 전화, 카카오톡, 인스타그램 DM 등 여러 곳으로 들어와 한 장부로 모이지 않고, 옮겨 적는 과정에서 **중복 예약**이 생긴다. 연락 없이 안 오는 손님(**노쇼**)이 생기면 그 시간 매출이 그대로 사라진다. 직원이 적어 대신 메울 사람도 없다. |
| **손님** | 영업시간 외에는 예약할 수 없고, 메시지를 보내도 답을 기다려야 한다. 빈 시간을 모르니 몇 번씩 시간을 주고받는다. 취소·변경도 다시 연락해야 해서 번거롭고, 그 번거로움이 연락 없는 불참으로 이어진다. |



**취소·노쇼 정의**

| 구분 | 정의 | 상태값 |
|---|---|---|
| 취소 | 매장의 **취소 기준 시각 전에** 손님 또는 사장님이 취소 | `CANCELLED` |
| 당일취소 | 취소 기준 시각부터 예약 시작 시각 전 사이에 취소 | `SAME_DAY_CANCELLED` |
| 노쇼 | 취소하지 않았고, **예약 시작 시각이 지났는데도** 나타나지 않음 | `NO_SHOW` |

- **취소 기준 시각은 매장마다 정한다.** 두 방식 중 하나를 고른다.
  - `당일 0시` (기본값): 예약일 0시(매장 시간대)부터 당일취소. 예) 11/30 14:00 예약 → 11/30 00:00부터 당일취소
  - `N시간 전`: 예약 시작 N시간 전부터 당일취소 (1~72시간). 예) 24시간 전 설정, 11/30 14:00 예약 → 11/29 14:00부터 당일취소
- 상태는 위 세 가지로 고정한다. 기준 시각이 바뀌어도 어느 시점부터 `SAME_DAY_CANCELLED`가 되는지만 달라질 뿐 상태 종류는 늘지 않는다.
- 기준 시각은 **예약을 만들 때 계산해 예약에 저장**한다. 매장이 나중에 설정을 바꿔도 이미 잡힌 예약의 기준은 바뀌지 않는다 (손님이 예약할 때 안내받은 조건 유지).
- 예약 시작 시각이 지나면 손님은 더 이상 취소할 수 없다. 그때부터 결과는 방문(`COMPLETED`) 아니면 노쇼(`NO_SHOW`) 둘 중 하나다.
- 당일취소는 노쇼가 아니다. 다만 그 시간을 다시 채우기 어려우므로 손님별 이력에는 따로 센다.
- 취소·당일취소 판정은 **확정 전 대기 상태(입금 대기·승인 대기)에서 손님이 취소한 경우에도 똑같이** 적용한다. 대기 중에도 그 시간을 점유하고 있었기 때문이다.
- **매장 사정으로 사장님이 취소하면** 기준 시각과 관계없이 항상 `CANCELLED`다. 손님이 전화 등으로 취소를 요청해 사장님이 대신 처리하면 상태는 손님 취소와 같은 기준으로 판정한다.
- **손님별 당일취소 횟수에는 손님이 링크로 직접 취소한 건만 센다.** 사장님(또는 직원)이 처리한 취소는 이유와 상태에 관계없이 세지 않는다 (`reservation_event.actor = OWNER`).

### 지금은 어떻게 해결하고 있나

- 예약 접수: 전화, 카카오톡, 인스타그램 DM
- 예약 관리: 종이 장부, 휴대폰 캘린더, 메모 앱
- 노쇼 대응: 전날 사장님이 직접 문자·카톡으로 확인, 일부 매장은 계좌이체로 예약금을 받음
- 범용 예약 플랫폼을 쓰는 매장도 있지만, 이번 의뢰 대상은 "전화와 메신저로 받는" 매장이므로 아직 전용 도구를 쓰지 않는 매장을 주 대상으로 본다.

### 핵심 원인

**예약이 들어오는 경로는 여러 개인데, 시간을 확정하는 단일 장부가 없다.** 그래서 해법의 중심은 "손님 온라인 예약"이 아니라 **온라인·전화·방문 예약이 모두 같은 장부에 기록되고, 그 장부가 겹침을 원천적으로 막는 것**이다.

---

## 2. 첫 버전 범위

### 넣을 기능

| 기능 | 이유 |
|---|---|
| 매장·직원·시술 설정 (영업시간, 직원별 근무시간, 휴무일, 시술별 소요시간·정리시간) | 예약 가능 시간 계산의 입력값. 없으면 서비스가 동작하지 않음 |
| 손님 웹 예약 (예약 링크·QR) | 의뢰 핵심 요구. 앱 설치 없이 카카오톡 채널·인스타 프로필에 링크만 걸면 됨 |
| 사장님 수동 예약 등록 (전화·방문 예약) | 전화 예약이 장부 밖에 있으면 중복 예약이 계속 생김. 단일 장부의 전제 조건 |
| 사장님 예약 캘린더 (일·주 단위, 직원별) | 하루 일정 파악이 사장님의 가장 잦은 행동 |
| 예약 변경·취소 (손님은 링크로, 사장님은 캘린더에서) | 취소를 쉽게 만들어야 연락 없는 불참이 줄어듦. 못 오게 된 손님이 취소 대신 다른 시간으로 옮기면 매장은 손님을 잃지 않음 |
| **변경 가능 시간 설정** (매장별: 당일 0시 전까지 / 예약 시작 N시간 전까지) | 직전 변경은 사실상 취소와 같아 빈 시간을 다시 채우기 어려움. 그 시간 안에서는 **횟수 제한 없이** 변경 가능 |
| 알림: 예약 확정, 전날 리마인드, 취소 확인 | 노쇼 감소의 핵심 장치 (6.3 참고) |
| 취소 기준 시각 설정 (매장별: 당일 0시 / N시간 전) | 취소와 당일취소를 가르는 기준. 시술 특성상 전날 준비가 필요한 매장도 있어 매장이 정함 (1장 정의 참고) |
| 예약금 (매장 선택, 계좌이체 + 사장님 입금 확인) | 노쇼 비용이 큰 시술용. PG 연동 없이 현재 매장 관행을 그대로 옮김 |
| 방문 완료·노쇼 처리, 손님별 노쇼 이력 | 노쇼 대책의 효과를 검증할 데이터의 출처 |
| **손님 1인당 예약 개수 제한** (인증된 휴대폰 기준, 매장 설정, 기본 2건) | 한 사람이 여러 시간을 "일단 잡아두고" 안 오는 것을 막음. 노쇼 방지 (6.3 ⑤) |
| **최대 예약 가능 기간** (오늘부터 N주, 매장 설정, 기본 4주) | 먼 미래 예약일수록 잊거나 일정이 바뀌어 노쇼가 되기 쉬움. 노쇼 방지 (6.3 ⑥) |
| **노쇼 이력 기반 확정 조건** (노쇼 N회 이상 손님 → 예약금 필수 또는 매장 승인 후 확정, 매장 설정) | 반복 노쇼 손님에게만 부담을 주고, 일반 손님은 지금처럼 바로 확정. 노쇼 방지 (6.3 ⑦) |

### 뺄 기능

| 기능 | 뺀 이유 |
|---|---|
| 네이티브 앱 | 2명·3개월에 iOS·Android·웹을 모두 하면 핵심 품질이 떨어짐. 모바일 웹으로 손님·사장님 모두 커버 |
| PG 자동결제 예약금 | 결제·부분환불·정산·심사까지 범위가 큼. 1차는 계좌이체 확인 방식으로 수요 검증 후 2차 |
| 그룹 수업 (필라테스 1:N 정원제) | 1:1 시술과 데이터 모델이 다름(정원, 대기). 1차는 1:1 레슨·시술만. 미해결 질문으로 의뢰인 확인 |
| 수강권·회원권 차감 | 그룹 수업과 함께 2차 |
| 손님 회원가입·로그인 | 가입 단계가 있으면 예약 이탈이 늘고, 예약이 다시 DM·전화로 새어 나감. 노쇼 방지에 필요한 건 인증된 휴대폰 번호뿐이라 휴대폰 인증 + 예약별 링크로 충분. 단골 재예약 불편이나 수강권 도입 시 카카오 로그인으로 2차 검토 |
| 직원 개별 로그인·권한 | 1~5명 매장은 사장님 계정 하나로 운영 가능. 2차 |
| 예약 변경 이력·변경 상태·변경 횟수 제한 | 1차는 변경 가능 시간만으로 통제. 변경은 같은 예약의 시간·직원을 바꾸는 것으로만 다루고, 별도 상태나 이력 테이블을 두지 않음. 잦은 변경이 문제가 되는지 운영 후 판단해 2차 검토 |
| 매출·정산, 리뷰, 마케팅, 다매장 | 의뢰 문제(중복·노쇼)와 직접 관련 없음 |

### 일정 (개발자 2명 × 12주)

두 명 모두 풀스택. A는 백엔드 중심, B는 프론트 중심으로 나누되 서로 리뷰.

| 주차 | A (백엔드) | B (프론트) |
|---|---|---|
| 1 | 요구사항 확정, ERD·API 설계 | 화면 흐름·와이어프레임 |
| 2~3 | 인증, 매장·직원·시술·근무시간 API | 사장님 매장 설정 화면 |
| 4~6 | 예약 가능 시간 계산, 예약 생성·변경·취소, **중복 방지 제약과 동시성 테스트** | 손님 예약 흐름 (시술 → 시간 → 연락처 → 확정) |
| 7~8 | 수동 예약 등록, 예약금 상태, 취소 기준 시각 설정·판정, 1인당 예약 개수·최대 예약 기간 제한 | 사장님 캘린더, 수동 등록 화면, 예약 정책 설정 화면 |
| 9 | 알림 발송 (확정·리마인드·취소), 발송 이력 | 손님 예약 확인·취소 페이지 |
| 10 | 노쇼 처리·이력, 노쇼 이력 기반 확정 조건(예약금 필수·승인 대기), 지표용 이벤트 기록 | 노쇼 처리 UI, 손님 이력 표시, 승인 대기 목록·승인/거절 |
| 11 | 통합 테스트, 보안 점검, 부하 확인 | 모바일 브라우저 호환, 사용성 수정 |
| 12 | 베타 매장 3~5곳 운영, 버그 수정, 출시 | 동일 |

---

## 3. 사용자 흐름과 화면

### 사장님

```mermaid
flowchart LR
  A[가입] --> B[매장 설정<br/>영업시간·휴무]
  B --> C[직원·근무시간 등록]
  C --> D[시술 등록<br/>소요·정리시간·예약금]
  D --> E[예약 링크·QR 공유]
  E --> F[캘린더에서 예약 확인]
  F --> G[전화 예약 수동 등록]
  F --> H[입금 확인]
  F --> K[승인 대기 예약<br/>승인 / 거절]
  F --> I[방문 완료 /노쇼 처리]
```

### 손님

```mermaid
flowchart LR
  A[예약 링크 접속] --> B[시술 선택]
  B --> C[직원 선택<br/>또는 상관없음]
  C --> D[날짜·시간 선택]
  D --> E[이름·휴대폰 입력<br/>인증번호 확인]
  E --> L{1인당 개수·<br/>예약 기간 초과?}
  L -- 예 --> Y[예약 불가 안내]
  L -- 아니오 --> M{노쇼 N회 이상?}
  M -- 예 / 승인 방식 --> N[승인 대기<br/>매장 확인 중 안내]
  N -- 매장 승인 --> G
  N -- 거절·기한 초과 --> Z[예약 불가 알림]
  M -- 예 / 예약금 방식 --> H
  M -- 아니오 --> F{예약금 필요?}
  F -- 아니오 --> G[예약 확정 알림]
  F -- 예 --> H[입금 대기<br/>계좌 안내]
  H -- 사장님 입금 확인 --> G
  H -- 기한 내 미입금 --> X[자동 취소]
  G --> I[전날 리마인드]
  I --> J[방문 / 링크로 취소·변경]
```

### 화면 목록

| 구분 | 화면 |
|---|---|
| 손님 (5) | 매장 첫 화면·시술 목록 / 직원·날짜·시간 선택 / 연락처 입력·인증 / 예약 완료(예약금 안내 포함) / 예약 확인·취소·변경 |
| 사장님 (9) | 로그인·가입 / 오늘·주간 캘린더 / 예약 상세(상태 변경, 시간·직원 변경) / 수동 예약 등록 / **승인 대기 목록**(손님 노쇼 이력과 함께 표시, 승인·거절) / 매장·영업시간·휴무 설정 / **예약 정책 설정**(취소 기준 시각, 변경 가능 시간, 1인당 예약 개수, 최대 예약 기간, 노쇼 기준 횟수·조치) / 직원·근무시간 설정 / 시술 설정 |

### 화면별 경로

React SPA의 클라이언트 라우트다. API 경로는 5장 참고.

| 구분 | 화면 | 경로 | 목적 |
|---|---|---|---|
| 손님 | 매장 첫 화면·시술 목록 | `/s/:slug` | 예약 링크·QR의 도착지. 매장 정보를 보고 시술을 고른다 |
| 손님 | 직원·날짜·시간 선택 | `/s/:slug/book?serviceId=` | 직원(또는 상관없음), 날짜, 가능한 시작 시각을 고른다 |
| 손님 | 연락처 입력·인증 | `/s/:slug/book/verify?serviceId=&staffId=&startAt=` | 이름·휴대폰 입력과 인증번호 확인 후 예약을 요청한다 |
| 손님 | 예약 완료 | `/r/:accessToken/complete` | 확정·입금 대기·승인 대기 결과와 다음 행동(입금 계좌 등)을 안내한다 |
| 손님 | 예약 확인·취소·변경 | `/r/:accessToken` | 알림 메시지 링크의 도착지. 상태와 취소·변경 마감 시각을 보고 취소한다 |
| 손님 | └ 변경 단계 | `/r/:accessToken/change` | 같은 시술로 새 시간·직원을 고른다 (변경 마감 전만) |
| 사장님 | 로그인·가입 | `/owner/login`, `/owner/signup` | 사장님 계정으로 로그인하거나 매장을 새로 등록한다 |
| 사장님 | 오늘·주간 캘린더 | `/owner/calendar?view=day\|week&date=&staffId=` | 직원별 하루·주간 일정과 "방문/노쇼 확인 필요" 예약을 본다 (`/owner` 진입 시 기본 화면) |
| 사장님 | 예약 상세 | `/owner/reservations/:id` | 입금 확인, 방문·노쇼·취소 처리, 시간·직원 변경을 한다 |
| 사장님 | 수동 예약 등록 | `/owner/reservations/new?date=&staffId=` | 전화·방문 예약을 같은 장부에 등록한다 |
| 사장님 | 승인 대기 목록 | `/owner/approvals` | 노쇼 기준에 걸린 예약을 손님 이력과 함께 보고 승인·거절한다 |
| 사장님 | 매장·영업시간·휴무 설정 | `/owner/settings/shop` | 매장 정보, 요일별 영업시간, 휴무일을 관리하고 예약 링크·QR을 받는다 |
| 사장님 | 예약 정책 설정 | `/owner/settings/policy` | 취소 기준, 변경 마감, 1인당 개수, 최대 예약 기간, 노쇼 기준을 정한다 |
| 사장님 | 직원·근무시간 설정 | `/owner/settings/staff` | 직원 등록과 직원별 근무시간·휴무를 관리한다 |
| 사장님 | 시술 설정 | `/owner/settings/services` | 시술별 소요·정리시간, 예약금, 가능 직원을 관리한다 |

- `/owner/**`는 로그인이 필요하다. 로그인하지 않았으면 `/owner/login?next=<원래 경로>`로 보낸다.
- `/r/:accessToken`은 토큰 자체가 권한이다. 검색 노출과 유출을 막으려고 `noindex`와 `Referrer-Policy: no-referrer`를 건다.
- 예약 진행 중 선택값(시술·직원·시각)은 쿼리스트링에 둔다. 새로고침하거나 인앱 브라우저가 페이지를 다시 열어도 선택이 유지된다.
- 손님 화면은 카카오톡·인스타그램 **인앱 브라우저**에서 열리는 경우가 대부분이므로 이 환경을 기준으로 검증한다 (11장).

---

## 4. 데이터 모델

> **테이블·컬럼·타입·기본값·제약의 정의는 [`docs/db_schema.sql`](db_schema.sql)이 기준이다.** 모든 테이블과 컬럼에 한국어 설명(COMMENT)이 있고, 시각화는 [`docs/ERD.html`](ERD.html)에서 본다.
> 이 장은 테이블 간 관계, 예약 상태, 핵심 제약을 **왜 그렇게 두었는지**만 다룬다. 컬럼을 바꿀 때는 `db_schema.sql`을 먼저 고치고 이 장은 설명이 달라질 때만 고친다.

```mermaid
erDiagram
  SHOP ||--|| OWNER_ACCOUNT : "운영"
  SHOP ||--o{ STAFF : "소속"
  SHOP ||--o{ SERVICE : "판매"
  SHOP ||--o{ BUSINESS_HOURS : "영업시간"
  SHOP ||--o{ SCHEDULE_EXCEPTION : "휴무·단축"
  STAFF ||--o{ SCHEDULE_EXCEPTION : "직원 휴무"
  STAFF ||--o{ STAFF_WORKING_HOURS : "근무시간"
  STAFF ||--o{ STAFF_SERVICE : "가능 시술"
  SERVICE ||--o{ STAFF_SERVICE : "담당 직원"
  SHOP ||--o{ CUSTOMER : "손님(매장별)"
  SHOP ||--o{ RESERVATION : "장부"
  CUSTOMER ||--o{ RESERVATION : "예약"
  STAFF ||--o{ RESERVATION : "시간 점유"
  SERVICE ||--o{ RESERVATION : "시술"
  RESERVATION ||--o{ RESERVATION_EVENT : "상태 이력"
  RESERVATION ||--o{ NOTIFICATION_LOG : "알림"
  SHOP ||--o{ IDEMPOTENCY_KEY : "중복 요청 방지"
  IDEMPOTENCY_KEY }o--|| RESERVATION : "첫 처리 결과"
  SHOP ||--o{ PHONE_VERIFICATION : "휴대폰 인증"
```

| 묶음 | 테이블 | 역할 |
|---|---|---|
| 매장 설정 | shop, owner_account, staff, service, staff_service, business_hours, staff_working_hours, schedule_exception | 예약 가능 시간 계산의 입력과 매장별 정책 (취소·변경 기준, 노쇼 방지 설정 포함) |
| 장부 | customer, reservation | 온라인·전화·방문 예약이 모두 기록되는 단일 장부와 매장별 손님 이력 |
| 이력·알림 | reservation_event, notification_log | 상태 변경 이력, 알림 발송 대기열·결과 (6.3 검증 데이터) |
| 보조 | idempotency_key, phone_verification | 중복 요청 방지, 회원가입 없는 손님 식별 |
| 프레임워크 | spring_session, spring_session_attributes, shedlock | 사장님 세션, 스케줄러 중복 실행 방지 (9장) |

### 예약 상태

```mermaid
stateDiagram-v2
  [*] --> PENDING_DEPOSIT: 예약금 있음
  [*] --> PENDING_APPROVAL: 노쇼 N회 이상 + 승인 방식
  [*] --> CONFIRMED: 예약금 없음 / 수동 등록
  PENDING_DEPOSIT --> CONFIRMED: 입금 확인
  PENDING_DEPOSIT --> EXPIRED: 기한 내 미입금
  PENDING_APPROVAL --> CONFIRMED: 매장 승인
  PENDING_APPROVAL --> REJECTED: 매장 거절
  PENDING_APPROVAL --> EXPIRED: 승인 기한 초과
  PENDING_DEPOSIT --> CANCELLED: 손님 취소 (기준 시각 전)
  PENDING_DEPOSIT --> SAME_DAY_CANCELLED: 손님 취소 (기준 시각 이후 ~ 시작 전)
  PENDING_APPROVAL --> CANCELLED: 손님 취소 (기준 시각 전)
  PENDING_APPROVAL --> SAME_DAY_CANCELLED: 손님 취소 (기준 시각 이후 ~ 시작 전)
  CONFIRMED --> CANCELLED: 기준 시각 전 취소 / 매장 사정 취소
  CONFIRMED --> SAME_DAY_CANCELLED: 기준 시각 이후 ~ 시작 전 손님 취소
  CONFIRMED --> COMPLETED: 방문
  CONFIRMED --> NO_SHOW: 취소 없이 시작 시각 경과 후 불참
```

- **유효 상태**(시간을 점유): PENDING_DEPOSIT, PENDING_APPROVAL, CONFIRMED
- **종료 상태**: CANCELLED, SAME_DAY_CANCELLED, NO_SHOW, COMPLETED, EXPIRED, REJECTED
- 모든 상태 전이는 `reservation_event`에 한 행씩 남긴다. 시간·직원 변경(5장 14·15번)은 상태 변경이 아니므로 남기지 않는다.

### 주요 제약 조건

제약 이름은 `db_schema.sql`과 같다.

- **같은 직원의 유효 예약은 시간이 겹칠 수 없다** (`no_overlap`, 6.1의 핵심)
  - PostgreSQL 배제 제약으로 직원별 `[start_at, occupied_until)` 구간 겹침을 막는다. `occupied_until`은 시술 종료 + 정리시간이다.
  - 반열린 구간이라 10:00~11:00 예약 다음 11:00 시작 예약은 허용한다.
  - 유효 상태만 대상이다. 취소·만료·노쇼 등 종료 상태가 되면 그 시간이 다시 열린다.
  - 입금 대기·승인 대기도 시간을 점유한다. 입금하거나 승인을 기다리는 사이 다른 사람이 가져가면 안 되기 때문이다.
  - 위반 시 SQLState `23P01` → API 409 SLOT_TAKEN (10장 오류 처리).
- **매장 간 데이터가 섞이지 않는다** (`fk_reservation_*`, `fk_staff_service_*`)
  - 예약은 `(직원·시술·손님 id, shop_id)` 복합 FK로, 직원-시술 매핑은 `(직원·시술 id, shop_id)` 복합 FK로 참조한다. 애플리케이션 버그가 있어도 다른 매장의 직원·시술·손님으로 예약하거나 매핑할 수 없다.
- **1인당 예약 개수**: 같은 매장·같은 손님의 `start_at > 현재`인 유효 예약 수 < `max_active_per_customer`. 같은 손님이 동시에 **서로 다른 시간**으로 예약을 보내면 시간 겹침 제약에는 걸리지 않으므로, 개수 제한은 손님 단위 잠금으로 직렬화한다.
  - **문제:** 첫 예약 손님은 `customer` 행이 아직 없다. 이때 `SELECT ... FOR UPDATE`는 잠글 행이 없어 아무것도 잠그지 못하고, 동시에 들어온 요청들이 모두 "0건"으로 세어 제한을 넘겨 예약이 만들어질 수 있다.
  - **해결:** 예약 생성 트랜잭션 안에서 `customer` 행을 먼저 만들고(이미 있으면 아무것도 안 함), 그 행을 잠근 뒤 센다.
  ```sql
  BEGIN;  -- READ COMMITTED
  -- ① 행이 없으면 만든다. 동시에 같은 번호로 INSERT하면 뒤 요청은 앞 트랜잭션이 끝날 때까지 유니크 인덱스에서 기다린 뒤 DO NOTHING
  INSERT INTO customer (shop_id, phone, name)
  VALUES (:shopId, :phone, :name)
  ON CONFLICT (shop_id, phone) DO NOTHING;
  -- ② 이제 행이 반드시 있으므로 잠금을 획득. 같은 손님의 다른 예약 요청은 여기서 줄을 선다
  SELECT id, no_show_count, policy_exempt FROM customer
  WHERE shop_id = :shopId AND phone = :phone
  FOR UPDATE;
  -- ③ 잠금을 쥔 상태에서 유효 예약 수를 센다 (앞 요청이 커밋한 예약까지 보임)
  SELECT count(*) FROM reservation
  WHERE customer_id = :customerId AND start_at > now()
    AND status IN ('PENDING_DEPOSIT', 'PENDING_APPROVAL', 'CONFIRMED');
  -- ④ count >= max_active_per_customer 이면 ROLLBACK → 409 RESERVATION_LIMIT_EXCEEDED
  -- ⑤ 아니면 노쇼 기준 판정 후 reservation INSERT (시간 겹침은 배제 제약이 판정)
  COMMIT;  -- 여기서 잠금 해제
  ```
  - 격리 수준은 **READ COMMITTED**여야 한다. 문장마다 새 스냅샷을 쓰므로 ③이 잠금을 기다리는 동안 앞 트랜잭션이 커밋한 예약을 볼 수 있다. REPEATABLE READ 이상이면 트랜잭션 시작 시점 스냅샷으로 세거나 직렬화 오류가 나므로 쓰지 않는다.
  - 잠금은 `(shop_id, phone)` 하나에만 걸리므로 다른 손님의 예약은 기다리지 않는다. 직원·시간 겹침 판정(배제 제약)과는 독립적으로 동작한다.
  - 노쇼 기준 판정(②에서 읽은 `no_show_count`)도 같은 잠금 안에서 읽어, 판정 도중 노쇼 처리가 끼어드는 경우를 막는다.
- **손님은 매장별로 하나** (`uq_customer_shop_phone`): 같은 매장의 같은 휴대폰 번호는 한 손님으로 묶여야 노쇼·당일취소 이력이 쌓인다. 다른 매장 이력은 공유하지 않는다 (8장 질문 3).
- **상태와 값이 어긋나지 않는다** (CHECK)
  - 시각 순서: `start_at < end_at <= occupied_until`
  - 취소 이유(`cancel_reason`)는 취소 상태일 때만 있고, 매장 사정(SHOP) 취소는 당일취소가 될 수 없다 (1장, 5장 8번)
  - 입금 대기면 입금 기한이 있고, 노쇼 기준 승인 방식이면 승인 기한이 있다
  - 매장 정책 값의 범위(마감 1~72시간, 기준 횟수 1 이상 등)와 방식별 필수 값
- **권한 토큰은 평문으로 저장하지 않는다**
  - 예약 접근 토큰(`/r/{토큰}`)과 알림 링크 토큰(`/api/l/{토큰}`)은 그 자체가 예약 조회·취소·변경 권한이다.
  - 조회용 SHA-256 해시(유니크)와, 알림 링크를 다시 만들 때만 복호화하는 AES-256-GCM 암호문만 저장한다. 키는 DB 밖에 둔다. DB만 유출돼서는 토큰을 복원할 수 없다.
  - 같은 이유로 멱등 키는 응답 본문(토큰 포함)을 저장하지 않고 처음 만든 예약 ID만 저장한다.

---

## 5. API

공통 오류 형식: `{ "code": "SLOT_TAKEN", "message": "..." }`

| # | 메서드·경로 | 요청 요약 | 응답 요약 | 주요 오류 |
|---|---|---|---|---|
| 1 | `GET /api/shops/{slug}/services` | - | 시술 목록(이름, 소요시간, 예약금), 가능 직원 | 404 SHOP_NOT_FOUND |
| 2 | `GET /api/shops/{slug}/availability?serviceId&date&staffId?` | staffId 생략 시 "상관없음" | 가능한 시작 시각 목록(직원별) | 400 INVALID_DATE, 404 |
| 3 | `POST /api/shops/{slug}/reservations` | serviceId, staffId, startAt, 이름, 휴대폰, 인증토큰 / 헤더 `Idempotency-Key` | 201 예약 id, 상태(CONFIRMED/PENDING_DEPOSIT/PENDING_APPROVAL), access_token, 예약금·승인 대기 안내 | **409 SLOT_TAKEN**, 409 RESERVATION_LIMIT_EXCEEDED, 422 OUTSIDE_BOOKING_WINDOW, 422 OUTSIDE_HOURS, 401 PHONE_NOT_VERIFIED |
| 4 | `GET /api/reservations/{accessToken}` | - | 예약 상세(대기 상태 포함), 취소 가능 여부, 취소 기준 시각(cancel_cutoff_at), 지금 취소 시 당일취소 여부, 변경 가능 여부·변경 마감 시각(change_cutoff_at) | 404 |
| 5 | `POST /api/reservations/{accessToken}/cancel` | 사유(선택) | 200 상태(CANCELLED/SAME_DAY_CANCELLED) | 409 ALREADY_CLOSED (예약 시작 시각 경과) |
| 6 | `GET /api/owner/reservations?from&to&staffId?` | 기간 | 캘린더용 예약 목록 | 401, 403 |
| 7 | `POST /api/owner/reservations` | 3과 동일 + source(PHONE/WALK_IN), 인증 불필요 | 201 | 409 SLOT_TAKEN |
| 8 | `PATCH /api/owner/reservations/{id}/status` | toStatus(CONFIRMED/COMPLETED/NO_SHOW/CANCELLED), CANCELLED일 때 cancelReason(CUSTOMER/SHOP) 필수, 사유 메모 | 200 변경 후 상태 | **409 INVALID_TRANSITION** |
| 9 | `PUT /api/owner/staff/{id}/working-hours` | 요일별 근무시간 | 200 | 409 CONFLICTS_WITH_RESERVATIONS(기존 예약과 충돌 시 목록 반환) |
| 10 | `POST /api/owner/schedule-exceptions` | 날짜, 직원(선택), CLOSED/CUSTOM | 201 | 409 CONFLICTS_WITH_RESERVATIONS |
| 11 | `PUT /api/owner/shop/booking-policy` | bookingLeadMinutes, slotIntervalMinutes, depositWaitHours, cancelCutoffType, cancelCutoffHours, changeCutoffType, changeCutoffHours, maxActivePerCustomer, bookingWindowDays, noShowThreshold, noShowAction, riskDepositAmount, approvalWaitHours | 200 저장된 설정 | 422 INVALID_POLICY |
| 12 | `POST /api/owner/reservations/{id}/approve` · `/reject` | 사유(거절 시 선택) | 200 CONFIRMED / REJECTED | 409 INVALID_TRANSITION (승인 대기가 아님·기한 초과) |
| 13 | `PATCH /api/owner/customers/{id}` | policyExempt | 200 | 404 |
| 14 | `PATCH /api/reservations/{accessToken}` | startAt, staffId(선택, 생략 시 기존 직원) | 200 변경된 예약(시작·종료 시각, 직원, 상태 그대로), 새 취소·변경 마감 시각 | **409 CHANGE_CLOSED**(변경 마감 시각 경과), **409 SLOT_TAKEN**, 409 NOT_CHANGEABLE(취소·완료 등 종료된 예약), 422 OUTSIDE_BOOKING_WINDOW, 422 OUTSIDE_HOURS |
| 15 | `PATCH /api/owner/reservations/{id}` | startAt, staffId(선택) | 200 변경된 예약 | **409 SLOT_TAKEN**, 409 NOT_CHANGEABLE, 422 OUTSIDE_HOURS |

- 모든 오류 응답은 전역 예외 처리기 한 곳에서 만든다 (10장 오류 처리).
- 3·7·14·15번의 SLOT_TAKEN은 4장의 배제 제약 위반을 전역 예외 처리기가 잡아 변환한 것. 손님 화면은 409를 받으면 최신 가능 시간을 다시 불러와 보여준다.
- 3번 `Idempotency-Key`: 손님이 버튼을 두 번 누르거나 네트워크 재시도로 같은 요청이 두 번 와도 예약은 하나만 만든다.
- 5번: CONFIRMED뿐 아니라 **PENDING_DEPOSIT·PENDING_APPROVAL 상태에서도 손님이 취소할 수 있다.** 서버가 `현재 시각 < cancel_cutoff_at`이면 CANCELLED, `cancel_cutoff_at ≤ 현재 시각 < start_at`이면 SAME_DAY_CANCELLED로 판정한다. 클라이언트가 상태를 보내지 않는다. `cancel_reason=CUSTOMER`로 저장. 입금 대기 중 취소되면 입금 확인 대기 목록에서도 빠지고, 승인 대기 중 취소되면 승인 대기 목록에서 빠진다. 사장님에게 취소 알림이 간다.
- 11번: 바꾼 설정은 이후 새로 만드는 예약부터 적용된다.
- 14·15번 (예약 변경) 공통:
  - 바꿀 수 있는 것은 **시작 시각과 직원**뿐이다. 시술을 바꾸려면 취소 후 다시 예약한다 (소요시간·예약금이 달라져 판정이 복잡해짐).
  - 변경할 수 있는 상태는 PENDING_DEPOSIT·PENDING_APPROVAL·CONFIRMED이고, **상태는 그대로 유지**한다. 승인 대기 예약을 바꾸면 사장님은 바뀐 시간으로 승인 여부를 판단한다.
  - 같은 예약 행의 `start_at`·`end_at`·`occupied_until`·`staff_id`를 한 번의 UPDATE로 바꾼다. 새 시간이 다른 예약과 겹치면 배제 제약이 거부해 409 SLOT_TAKEN (기존 시간은 그대로 유지). 자기 자신의 기존 시간과 겹치는 것은 같은 행이므로 문제없다 (예: 10:00 → 10:30).
  - 변경 후 `cancel_cutoff_at`·`change_cutoff_at`을 **새 시작 시각 기준으로 다시 계산**한다 (계산 규칙은 그 시점의 매장 설정).
  - **변경 이력과 변경 상태는 남기지 않는다.** `reservation_event`에 기록하지 않고, 횟수도 세지 않는다. 1인당 예약 개수도 변하지 않으므로 손님 잠금이 필요 없다.
  - 변경되면 손님에게 새 시간으로 확정 알림(CONFIRM)을 다시 보낸다. 손님이 변경했으면 사장님에게도 알린다. 리마인드는 발송 시점의 `start_at`으로 계산하므로 자동으로 새 시간에 맞춰진다.
- 14번 (손님 변경): `현재 시각 < change_cutoff_at`일 때만 가능하고, 그 안에서는 **횟수 제한 없이** 몇 번이든 바꿀 수 있다. 새 시간도 손님 예약과 같은 규칙(영업·근무시간, 최소 리드타임, 최대 예약 기간)을 따른다. 변경 마감이 지나면 취소만 가능하다.
- 15번 (사장님 변경): 변경 마감 시각과 최대 예약 기간을 적용하지 않는다. 손님과 통화로 합의한 경우 등 사장님이 판단한다. 시간 겹침과 영업·근무시간은 똑같이 막는다.
- 3번 판정 순서: 휴대폰 인증 → 최대 예약 기간 → 1인당 개수 → 노쇼 기준(N회 이상이면 승인 대기 또는 예약금 필수) → 시술 예약금 → 시간 점유(배제 제약).
- 7번(사장님 수동 등록)은 1인당 개수·최대 예약 기간·노쇼 기준을 적용하지 않는다. 사장님이 직접 판단해 잡는 예약이므로. 다만 노쇼 N회 이상 손님이면 등록 화면에 경고를 보여준다.
- 8번 CANCELLED: 사장님이 캘린더에서 취소할 때 쓴다. 예약 시작 전의 CONFIRMED·PENDING_DEPOSIT·PENDING_APPROVAL 예약만 취소할 수 있고, 시작 시각이 지난 예약은 409 INVALID_TRANSITION. 사장님은 취소 이유를 고른다.
  - `cancelReason=CUSTOMER` (손님이 전화·메신저로 취소 요청): 5번과 같은 기준으로 서버가 CANCELLED 또는 SAME_DAY_CANCELLED로 판정한다. 당일취소로 판정돼도 손님의 당일취소 횟수에는 세지 않는다 (통계용 상태만 남김).
  - `cancelReason=SHOP` (매장 사정: 직원 병가, 설비 고장 등): 항상 CANCELLED. 역시 손님 이력에 세지 않는다.
  - 응답에는 실제로 저장된 상태를 돌려준다. 사장님 화면은 저장 전에 "당일취소로 기록됩니다" 미리보기를 보여준다.
  - 취소되면 시간이 다시 열리고 손님에게 취소 알림(CANCEL)이 간다. `reservation_event.actor`가 OWNER로 남아 손님 취소와 구분된다.
- 12번: 승인 대기가 생기면 사장님에게 알림(APPROVAL_REQUEST). 결과는 손님에게 알림(APPROVED/REJECTED). 직원 개별 로그인은 2차이므로 1차에서는 사장님 계정으로 승인한다.
- 9·10번: 휴무를 추가할 때 이미 잡힌 예약이 있으면 자동 취소하지 않고 사장님에게 충돌 목록을 보여준다. 손님에게 연락할지는 사장님이 판단.

---

## 6. 설계 질문

### 6.1 같은 직원·같은 시간 동시 예약 → 한 건만 성공

**선택: DB에서 막는다** (4장의 배제 제약). 두 요청이 동시에 들어와도 DB가 겹치는 두 번째 INSERT를 거부하고, 애플리케이션은 이를 409 SLOT_TAKEN으로 바꿔 응답한다.

선택 이유:
- 예약은 **손님 온라인, 사장님 수동 등록, 변경** 세 경로로 들어온다. 규칙을 DB에 두면 어느 경로든, 앞으로 추가될 코드든 빠짐없이 적용된다.
- 서버가 몇 대든, 재시작되든 보장이 유지된다.
- 시술마다 길이가 달라 "같은 시작 시각"만 막아서는 부족하다(10:00~11:30 예약과 11:00 예약이 겹침). 배제 제약은 **구간 겹침**을 직접 표현한다.

| 버린 대안 | 버린 이유 |
|---|---|
| 애플리케이션 메모리 락 (`synchronized` 등) | 서버가 2대 이상이면 서로의 락을 모름. 재시작 시 사라짐 |
| Redis 분산 락 | 인프라가 하나 늘고, 락 만료 시간과 처리 시간이 어긋나면 뚫림. 결국 최종 보장은 DB에 있어야 함 |

### 6.2 "예약 가능한 시간" 계산과 저장

**저장하는 것: 규칙만.** 영업시간, 직원 근무시간, 날짜별 예외(휴무·단축영업), 시술 소요시간·정리시간.
**저장하지 않는 것: 가능한 시간 목록.** 조회할 때마다 계산한다.

계산 순서 (직원 1명, 하루 기준):
1. 그날 직원 근무시간 ∩ 매장 영업시간
2. 매장 휴무·직원 휴무 예외 제외
3. 유효 예약(PENDING_DEPOSIT·PENDING_APPROVAL·CONFIRMED)의 `start_at ~ occupied_until` 구간 제외
4. 현재 시각 + 최소 리드타임(`booking_lead_minutes`) 이전 제외, 오늘 + 최대 예약 기간(`booking_window_days`) 이후 날짜 제외
5. 남은 빈 구간에서 30분 간격 후보 시작 시각마다 `시술 소요 + 정리시간`이 통째로 들어가는지 확인
6. "직원 상관없음"이면 가능한 직원별 결과를 합침

선택 이유:
- 시술마다 길이가 달라, 미리 저장한 슬롯은 시술별로 따로 만들어야 하고 규칙이 바뀌면 전부 재생성해야 한다.
- 규모가 작다. 직원 1~5명, 하루 예약 수십 건이라 매번 계산해도 쿼리 2~3번이면 끝난다.
- 간격 30분. 매장 설정으로 바꿀 수 있게 둔다.
- 모든 시각은 `timestamptz`로 저장하고 매장 시간대(Asia/Seoul)로 계산.

**주의: 계산 결과는 "안내"일 뿐 보장이 아니다.** 손님이 시간을 고르는 사이 다른 사람이 가져갈 수 있다. 최종 보장은 6.1의 DB 제약이 한다.

`버린 대안:` 날짜별 슬롯을 미리 생성해 저장 → 규칙 변경 시 재생성·불일치 관리 비용이 큼. 규모가 커져 계산이 느려지면 저장이 아니라 **캐시**(규칙·예약 변경 시 무효화)로 해결한다.

### 6.3 노쇼 줄이는 장치와 검증 데이터

| 장치 | 내용 | 노리는 효과 |
|---|---|---|
| ① 리마인드 알림 | 전날 + 당일 3시간 전, 메시지에 "취소하기" 링크 | 잊어서 못 오는 경우 방지, 못 올 사람이 연락 없이 빠지지 않고 취소하게 함 |
| ② 취소 기준 시각 | 매장이 정한 기준 시각 전은 취소, 이후는 당일취소로 기록. 예약 완료·리마인드 메시지와 취소 화면에 "OO일 OO시 이후 취소는 당일취소로 기록됩니다" 안내 | 손님이 미리 취소할 이유를 만들고, 사장님이 빈 시간을 다시 열 기회 확보 |
| ③ 예약금 (선택) | 시술별로 설정. 계좌이체 후 사장님 입금 확인 시 확정, 기한 내 미입금 시 자동 취소 | 금전 손실이 큰 시술에서 노쇼 억제 |
| ④ 노쇼 이력 | 사장님만 보는 손님별 노쇼·당일취소 횟수 | 사장님 판단 근거, ⑦의 자동 조치 기준 |
| ⑤ 1인당 예약 개수 제한 | 인증된 휴대폰 기준, 앞으로 남은 유효 예약(대기 포함)이 매장 설정 개수(기본 2건)에 도달하면 추가 예약 불가. "기존 예약을 확인하거나 취소한 뒤 예약해 주세요"와 기존 예약 링크 안내 | 여러 시간을 잡아두고 하나만 오는 "보험성 예약" 차단 |
| ⑥ 최대 예약 가능 기간 | 오늘부터 매장 설정 기간(기본 4주) 안의 날짜만 선택 가능. 날짜 선택 화면에서 이후 날짜는 비활성 | 일정이 확실하지 않은 먼 미래 예약을 줄임 |
| ⑦ 노쇼 이력 기반 확정 조건 | 해당 매장 노쇼가 기준 횟수(기본 2회) 이상인 손님은 매장이 고른 방식 적용. **예약금 필수**: 시술에 예약금이 없어도 `risk_deposit_amount`를 받고 입금 확인 후 확정. **승인 필요**: 승인 대기로 시간을 잡아두고, 기한(기본 12시간) 안에 사장님이 승인해야 확정 | 반복 노쇼 손님만 확정 문턱을 높이고, 일반 손님 경험은 그대로 유지 |

- ⑦의 노쇼 횟수는 매장별 누적. 다른 매장의 이력은 보지 않는다(8장 질문 3). 사장님은 손님별로 `policy_exempt`를 켜서 ⑤·⑦을 해제할 수 있다(오해로 기록된 노쇼, 단골 등).
- 손님에게는 노쇼 횟수를 직접 말하지 않는다. "이 예약은 매장 확인 후 확정됩니다" / "이 예약은 예약금 입금 후 확정됩니다"로만 안내해 불필요한 마찰을 피한다.
- 승인 기한이 예약 시작 시각보다 늦으면 기한을 `예약 시작 - 최소 리드타임`으로 당긴다.
- 알림 수단은 카카오 알림톡(국내 도달률·확인율이 높다고 판단), 실패 시 SMS로 대체. 업체·비용은 확인 필요.
- 예약금 100% 선결제는 손님 이탈이 커서 기본으로 두지 않음. 금액은 매장이 시술별로 정함.

**처음부터 남겨야 할 데이터** (나중에 추가하면 이전 기간과 비교할 수 없음):
- 예약의 **모든 상태 변경 이력**: 언제, 누가(손님/사장님/시스템), 무엇에서 무엇으로 → `reservation_event`
- **최종 결과**: COMPLETED / NO_SHOW / SAME_DAY_CANCELLED / CANCELLED
- 예약 **생성 시각과 방문 예정 시각의 간격**(리드타임), **유입 경로**(ONLINE/PHONE/WALK_IN)
- **리마인드 발송·도달·링크 클릭 시각** → `notification_log`
- **예약금 요구 여부·금액·입금 여부**, 확정 조건 사유(`confirm_reason`: 일반 / 노쇼 기준 예약금 / 노쇼 기준 승인)
- **제한에 걸려 막힌 시도**: 1인당 개수 초과(409), 예약 기간 초과(422) 건수 → 제한이 너무 빡빡해 손님을 놓치는지 확인
- 매장 가입 시 **도입 전 월평균 노쇼 건수**(설문) → 기준선

이 데이터로 비교할 것: 리마인드 클릭 vs 미클릭 노쇼율, 예약금 있음 vs 없음 노쇼율, 노쇼 기준 조치 대상 손님의 조치 전 vs 후 노쇼율, 예약 리드타임 구간별 노쇼율(최대 예약 기간 설정의 근거), 도입 전(설문) vs 도입 후 노쇼율.

---

## 7. 출시 후 지표

| 지표 | 정의 | 수집 방법 | 판단 기준 |
|---|---|---|---|
| ① 노쇼율 | NO_SHOW ÷ 방문 예정 시각이 지난 확정 예약 | `reservation` 최종 상태 집계 (주간, 매장별) | 매장별 도입 전 기준선 대비 감소 |
| ② 중복 예약 발생 | 사장님이 신고한 실제 중복 건수 (목표 0) + 제약으로 막힌 409 건수 | 앱 내 "문제 신고" + 서버 로그·지표 | 실제 중복 0건 유지. 409 건수는 "막아낸 충돌"로 효과를 보여줌 |
| ③ 온라인 예약 비중 | source=ONLINE ÷ 전체 예약 | `reservation.source` 집계 | 증가할수록 전화·메신저 응대 부담 감소 |

- 노쇼 처리는 사장님이 직접 누른다. 누락을 막기 위해 방문 예정 시각이 지난 예약은 다음 날 "방문/노쇼 확인 필요"로 표시한다. (누락되면 ①이 부정확해짐)

---

## 8. 가정과 미해결 질문

### 세운 가정

- 대상은 전용 예약 도구를 아직 쓰지 않는 1~5인 매장, 예약은 1:1(손님 1명 – 직원 1명)
- 손님은 회원가입 없이 휴대폰 인증만으로 예약
- 사장님 계정 하나로 매장 운영, 직원 개별 로그인 없음
- 알림은 카카오 알림톡 우선, 실패 시 SMS
- 예약금은 계좌이체 + 사장님 확인, 기본 입금 기한 3시간
- 노쇼 방지 정책 기본값: 1인당 유효 예약 2건, 최대 예약 기간 4주, 노쇼 2회 이상이면 조치(기본 조치는 승인 필요), 승인 기한 12시간 (모두 매장 설정 가능, 사장님 수동 등록에는 미적용)
- 취소 기준 시각·변경 마감 시각 기본값은 모두 예약일 0시(매장 시간대), 예약 후보 간격 30분, 최소 리드타임 1시간 (모두 매장 설정 가능)
- DB는 PostgreSQL (구간 배제 제약 사용)
- 기술 스택: React SPA(모바일 웹) + Spring Boot 모듈형 모놀리스 + PostgreSQL, 서버 1대로 시작 (9·10장)

### 의뢰인에게 확인할 질문

1. **필라테스 그룹 수업(정원제)도 첫 버전에 필요한가?** 필요하면 데이터 모델과 일정이 크게 달라짐
2. 매장들이 이미 예약금을 받고 있나? 받는다면 금액·환불 기준은 보통 어떤가?
3. 노쇼 손님에 대한 매장 간 정보 공유를 원하나? (개인정보·분쟁 문제로 1차는 매장 안에서만 가정)
4. 알림 발송 비용(알림톡·SMS)은 누가 부담하나? 무료 제공 범위가 있나?
5. 직원이 각자 휴대폰으로 자기 일정을 봐야 하나? (1차는 사장님 계정만 가정)
6. 노쇼 기준 조치로 매장들이 예약금과 승인 중 어느 쪽을 선호하나? 기준 횟수 2회가 적당한가?
7. 출시 시점에 함께할 베타 매장이 있나? 지표 기준선 설문에 협조해줄 수 있나?

---

## 9. 기술 스택

SPEC의 기술 조건(Java 17 이상, Spring Boot 3.x, JPA 또는 MyBatis, 관계형 DB)을 따르고, 정해지지 않은 부분은 아래처럼 정했다.

| 영역 | 기술 | 선택 이유 |
|---|---|---|
| 프론트엔드 | React + TypeScript, Vite, React Router, TanStack Query | 손님·사장님 화면을 하나의 모바일 웹 SPA로 만든다. 409를 받으면 가능 시간을 다시 불러오는 동작을 TanStack Query의 재조회로 단순하게 처리. 나중에 앱이 생겨도 같은 API를 쓴다 |
| 백엔드 | Java 21 (LTS), Spring Boot 3.x (Web, Validation, Security, Scheduling) | SPEC 조건 충족. 21은 17 이상 조건을 만족하는 최신 LTS |
| 영속성 | Spring Data JPA + QueryDSL, 동시성 핵심 쿼리는 네이티브 SQL | 일반 CRUD와 캘린더 조회는 JPA·QueryDSL로 빠르게 작성. `INSERT ... ON CONFLICT DO NOTHING`, `SELECT ... FOR UPDATE`, 배제 제약 위반 처리처럼 4장의 동시성 쿼리는 SQL을 그대로 드러내야 검증하기 쉬워 네이티브로 둔다 |
| 데이터베이스 | PostgreSQL 16 (`btree_gist` 확장) | 4장의 구간 배제 제약(`EXCLUDE USING gist`)이 중복 예약 방지의 최종 보장. 다른 관계형 DB에는 같은 기능이 없다 |
| DB 마이그레이션 | Flyway | 배제 제약·부분 인덱스는 JPA 자동 DDL로 만들 수 없어 SQL 마이그레이션으로 관리 |
| 캐시 | 1차 없음 | 6.2의 결정대로 가능 시간은 매번 계산. 규모가 커지면 캐시 도입 (규칙·예약 변경 시 무효화) |
| 인증 (사장님) | Spring Security, 세션 쿠키(HttpOnly, Secure, SameSite=Lax) + Spring Session JDBC, BCrypt | SPA와 API를 같은 도메인으로 서비스하므로 JWT보다 세션이 단순하고 즉시 로그아웃·강제 만료가 쉽다. 세션을 DB에 두어 서버 재시작·증설에도 유지 |
| 인증 (손님) | 휴대폰 인증번호(SMS) → 10분짜리 서명 토큰, 예약별 접근 토큰(무작위 256비트, DB에는 해시·암호문만 저장) | 회원가입 없이 예약 (2장 뺄 기능). 예약 조회·취소·변경은 접근 토큰이 권한 (4장 주요 제약) |
| 알림 | 카카오 알림톡 + SMS 대체 발송 (발송 대행사 API) | 국내 도달·확인율 |
| 배치·스케줄러 | Spring `@Scheduled` + ShedLock | 리마인드 발송, 입금·승인 기한 만료, "방문/노쇼 확인 필요" 표시. 서버가 2대 이상이 돼도 한 번만 실행되게 ShedLock으로 잠금 |
| 인프라 | Docker, 클라우드 서울 리전 VM 1대 + 관리형 PostgreSQL, Nginx | 2명이 운영할 수 있는 최소 구성. Nginx가 HTTPS 종료, SPA 정적 파일, `/api` 프록시를 맡는다 |
| CI/CD | GitHub Actions | 테스트(Testcontainers 포함) 통과 시 이미지 빌드·배포 |
| 테스트 | JUnit 5, Testcontainers(PostgreSQL), Vitest·Testing Library | 배제 제약·잠금은 H2로 검증할 수 없어 실제 PostgreSQL 컨테이너로 테스트 |
| 예외 처리 | `@ControllerAdvice` + `ResponseEntityExceptionHandler` 상속 클래스 하나에서 `@ExceptionHandler`로 중앙 처리 | 모든 오류를 5장 공통 형식 하나로 응답. 컨트롤러·서비스에는 try-catch를 두지 않음 (10장 오류 처리) |
| 모니터링 | Spring Boot Actuator + Micrometer, 오류 추적(Sentry), JSON 구조화 로그 | 409 SLOT_TAKEN 건수(7장 지표 ②), 알림 실패율, 스케줄러 지연을 지표로 수집 |

---

## 10. 아키텍처 개요

**모듈형 모놀리스**: Spring Boot 애플리케이션 하나 안에 기능별 모듈을 나눈다. 개발자 2명·12주에 서비스를 여러 개로 나누면 배포·트랜잭션·장애 지점만 늘어난다. 특히 예약 생성은 손님 잠금, 정책 판정, 시간 점유, 알림 등록이 **한 DB 트랜잭션** 안에서 끝나야 하므로 한 프로세스가 유리하다.

```mermaid
flowchart LR
  subgraph Client["모바일 브라우저 (카카오톡·인스타 인앱 포함)"]
    C[손님 화면<br/>/s/*, /r/*]
    O[사장님 화면<br/>/owner/*]
  end
  C & O -->|HTTPS| N[Nginx<br/>TLS · SPA 정적 파일 · /api 프록시]
  N --> API

  subgraph API["Spring Boot (모듈형 모놀리스)"]
    direction TB
    AUTH[auth<br/>사장님 로그인 · 휴대폰 인증]
    SHOP[shop<br/>매장 · 직원 · 시술 · 근무시간 · 휴무]
    AVAIL[availability<br/>가능 시간 계산]
    RES[reservation<br/>생성 · 변경 · 취소 · 상태 전이]
    POL[policy<br/>취소·변경 마감 · 1인당 개수 · 노쇼 기준]
    NOTI[notification<br/>발송 대기열 · 재시도]
    JOB[scheduler<br/>리마인드 · 기한 만료 · 노쇼 확인 표시]
  end

  API --> DB[(PostgreSQL<br/>배제 제약 · 세션 · 발송 대기열)]
  NOTI -->|REST| VENDOR[알림 발송 대행사]
  VENDOR --> KAKAO[카카오 알림톡]
  VENDOR --> SMS[SMS]
```

### 구성 요소의 역할

| 모듈 | 역할 | 주로 쓰는 API (5장) |
|---|---|---|
| auth | 사장님 세션 로그인, 손님 휴대폰 인증번호 발송·확인과 인증 토큰 발급 | 인증, 3번의 인증토큰 |
| shop | 매장 설정 데이터 관리. 근무시간·휴무 변경 시 기존 예약과의 충돌 목록 반환 | 1, 9, 10 |
| availability | 6.2의 순서대로 가능 시간 계산. 저장하지 않고 조회마다 계산 | 2 |
| reservation | 예약 생성·변경·취소와 상태 전이. 배제 제약 위반은 그대로 던지고 전역 예외 처리기가 409 SLOT_TAKEN으로 변환 | 3, 4, 5, 6, 7, 8, 12, 14, 15 |
| policy | 매장 정책을 읽어 마감 시각 계산, 1인당 개수·노쇼 기준 판정. reservation이 트랜잭션 안에서 호출 | 11, 13 |
| notification | 발송할 알림을 `notification_log`에 PENDING으로 쌓고, 별도 워커가 대행사로 보낸다 | (내부) |
| scheduler | 정해진 시각에 상태를 바꾸거나 알림을 등록 | (내부) |

### 예약 생성 처리 흐름

```mermaid
sequenceDiagram
  participant B as 손님 브라우저
  participant R as reservation
  participant P as policy
  participant D as PostgreSQL
  participant W as 알림 워커
  B->>R: POST /reservations (Idempotency-Key)
  R->>R: 인증 토큰·멱등 키 확인
  R->>D: BEGIN (READ COMMITTED)
  R->>D: customer INSERT ON CONFLICT DO NOTHING → SELECT FOR UPDATE
  R->>P: 예약 기간 · 1인당 개수 · 노쇼 기준 판정
  P-->>R: 확정 / 입금 대기 / 승인 대기 (또는 409·422)
  R->>D: reservation INSERT (배제 제약이 시간 겹침 판정)
  R->>D: notification_log INSERT (PENDING)
  R->>D: COMMIT
  R-->>B: 201 (또는 409 SLOT_TAKEN → 가능 시간 재조회)
  W->>D: PENDING 알림 조회
  W->>W: 알림톡 발송, 실패 시 SMS
  W->>D: 발송 결과 기록
```

- **알림은 트랜잭션 밖에서 보낸다.** 예약과 알림 등록을 같은 트랜잭션에 커밋하고(트랜잭셔널 아웃박스), 실제 발송은 워커가 한다. 대행사가 느리거나 실패해도 예약은 성공하고, 예약이 롤백되면 알림도 나가지 않는다.
- **멱등 키**는 `(shop_id, Idempotency-Key)`를 유니크로 저장하고 처음 만든 예약 ID를 24시간 보관한다. 같은 키로 다시 오면 그 예약으로 첫 응답과 같은 응답을 다시 만들어 돌려준다 (응답에 토큰이 들어가므로 응답 자체는 저장하지 않음).
- **시각 처리:** DB는 `timestamptz`, 서버는 UTC로 동작하고, 영업시간·마감 시각 계산과 화면 표시는 `shop.timezone`(Asia/Seoul)으로 한다.
- **외부 연동은 알림 대행사 하나뿐이다.** 결제(PG)와 소셜 로그인은 2차 (2장 뺄 기능).

### 오류 처리

예외는 **`@ControllerAdvice`를 붙이고 `ResponseEntityExceptionHandler`를 상속한 클래스 하나**(`GlobalExceptionHandler`)에서 `@ExceptionHandler`로 중앙 처리한다. 컨트롤러와 서비스는 예외를 던지기만 하고 응답 형태를 만들지 않는다.

```java
@ControllerAdvice
public class GlobalExceptionHandler extends ResponseEntityExceptionHandler {

    // ① 비즈니스 규칙 위반: 서비스가 던진 BusinessException → ErrorCode의 상태·코드로 응답
    @ExceptionHandler(BusinessException.class)
    public ResponseEntity<ErrorResponse> handleBusiness(BusinessException e) {
        ErrorCode code = e.getErrorCode();
        return ResponseEntity.status(code.getStatus()).body(ErrorResponse.of(code, e.getDetails()));
    }

    // ② DB 제약 위반: 배제 제약(no_overlap, SQLState 23P01) → 409 SLOT_TAKEN
    @ExceptionHandler(DataIntegrityViolationException.class)
    public ResponseEntity<ErrorResponse> handleDataIntegrity(DataIntegrityViolationException e) {
        if (isExclusionViolation(e, "no_overlap")) {
            return ResponseEntity.status(HttpStatus.CONFLICT).body(ErrorResponse.of(ErrorCode.SLOT_TAKEN));
        }
        log.error("Unexpected integrity violation", e);
        return ResponseEntity.internalServerError().body(ErrorResponse.of(ErrorCode.INTERNAL_ERROR));
    }

    // ③ Spring MVC 표준 예외(@Valid 실패, JSON 파싱 실패, 405 등)도 공통 형식으로 맞춘다
    @Override
    protected ResponseEntity<Object> handleExceptionInternal(
            Exception ex, Object body, HttpHeaders headers, HttpStatusCode status, WebRequest request) {
        return ResponseEntity.status(status).headers(headers).body(ErrorResponse.fromStandard(ex, status));
    }

    // ④ 그 밖의 모든 예외: 내부 정보는 숨기고 500, 로그·오류 추적에 기록
    @ExceptionHandler(Exception.class)
    public ResponseEntity<ErrorResponse> handleUnexpected(Exception e) {
        log.error("Unhandled exception", e);
        return ResponseEntity.internalServerError().body(ErrorResponse.of(ErrorCode.INTERNAL_ERROR));
    }
}
```

- **응답 형식:** 5장의 `{ "code": "...", "message": "..." }` 하나로 통일한다. 409 CONFLICTS_WITH_RESERVATIONS처럼 추가 정보가 필요한 오류는 `details`에 충돌 예약 목록을 담는다.
- **`ResponseEntityExceptionHandler`를 상속하는 이유:** `@Valid` 검증 실패(`MethodArgumentNotValidException`), 잘못된 JSON, 지원하지 않는 메서드 같은 Spring MVC 표준 예외를 이 클래스가 이미 처리해 준다. 다만 기본 응답이 `ProblemDetail` 형식이라 `handleExceptionInternal`을 재정의해 공통 형식으로 바꾼다. 검증 실패는 400 `INVALID_INPUT`과 필드별 오류를 `details`에 담는다.
- **`ErrorCode` enum 하나에 HTTP 상태·코드·기본 메시지를 모은다.** 5장의 오류 코드가 모두 여기 있어야 한다.

  | HTTP 상태 | 코드 |
  |---|---|
  | 400 | INVALID_INPUT, INVALID_DATE |
  | 401 | UNAUTHENTICATED, PHONE_NOT_VERIFIED |
  | 403 | FORBIDDEN (다른 매장 데이터 접근) |
  | 404 | NOT_FOUND, SHOP_NOT_FOUND, RESERVATION_NOT_FOUND |
  | 405 · 415 | METHOD_NOT_ALLOWED, UNSUPPORTED_MEDIA_TYPE (Spring MVC 표준 예외) |
  | 409 | SLOT_TAKEN, RESERVATION_LIMIT_EXCEEDED, ALREADY_CLOSED, CHANGE_CLOSED, NOT_CHANGEABLE, INVALID_TRANSITION, CONFLICTS_WITH_RESERVATIONS |
  | 422 | OUTSIDE_HOURS, OUTSIDE_BOOKING_WINDOW, INVALID_POLICY, VERIFICATION_FAILED |
  | 429 | VERIFICATION_RATE_LIMITED (휴대폰 인증 남용 한도) |
  | 500 | INTERNAL_ERROR |

- **배제 제약 위반은 트랜잭션 안에서 터지게 한다.** JPA는 INSERT를 커밋 시점까지 미룰 수 있어, 그러면 예외가 다른 형태(`TransactionSystemException` 등)로 감싸져 나온다. 예약 저장은 네이티브 INSERT나 `saveAndFlush`로 즉시 실행해 `DataIntegrityViolationException`으로 올라오게 한다. 판별은 SQLState `23P01`과 제약 이름 `no_overlap`을 함께 확인한다.
- **인증·인가 오류(401·403)는 Spring Security 필터 단계에서 나므로** `@ControllerAdvice`까지 오지 않는다. `AuthenticationEntryPoint`·`AccessDeniedHandler`에서 같은 `ErrorResponse`를 쓰도록 맞춘다.
- **500 응답에는 스택 트레이스나 SQL을 담지 않는다.** 원인은 로그와 오류 추적(Sentry)에만 남긴다.

`버린 대안:` 마이크로서비스 → 예약·정책·잠금이 한 트랜잭션이어야 하는데 서비스를 나누면 분산 트랜잭션이나 보상 로직이 필요하다. 2명이 감당할 운영 부담이 아니다.
`버린 대안:` 메시지 큐(Kafka·RabbitMQ)로 알림 발송 → 하루 발송량이 매장당 수십 건 수준이라 DB 테이블 대기열로 충분하다. 운영할 인프라가 하나 줄어든다.

---

## 11. 비기능 요구사항

| 항목 | 요구사항 | 확인 방법 |
|---|---|---|
| **데이터 정합성** | 같은 직원의 유효 예약 시간 겹침 **0건** (DB 배제 제약이 보장). 1인당 예약 개수 초과 0건. 같은 멱등 키 요청은 예약 1건만 생성 | 동시성 테스트를 CI에 포함: ① 같은 슬롯 동시 100건 → 성공 1건·409 99건 ② 같은 손님(첫 예약)이 서로 다른 시간으로 동시 10건, 제한 2건 → 성공 2건 ③ 같은 멱등 키 동시 5건 → 예약 1건 |
| **성능** | 가능 시간 조회(2번) p95 300ms 이하, 예약 생성(3번) p95 500ms 이하 (알림 발송 시간 제외) | 11주차 부하 테스트(k6)로 확인 |
| **가용성** | 월 가용성 99.5% 이상. 배포는 예약이 적은 새벽에 하고 짧은 중단을 허용 (1차는 서버 1대) | 외부 헬스체크(`/actuator/health`) 1분 간격 감시 |
| **백업·복구** | 관리형 DB 자동 백업 일 1회 + 시점 복구 7일. 복구 목표: 데이터 손실 5분 이내(RPO), 서비스 복구 4시간 이내(RTO) | 출시 전 복구 리허설 1회 |
| **알림 신뢰성** | 알림 실패가 예약 처리에 영향 없음. 알림톡 실패 시 SMS로 대체, 일시 오류는 최대 3회 재시도. 리마인드는 예정 시각 10분 이내 발송 | `notification_log`의 발송 상태·지연 시간 지표, 실패율 5% 초과 시 경보 |
| **보안** | HTTPS 전용(HSTS). 사장님 API는 세션 + CSRF 토큰. 비밀번호 BCrypt. 모든 `/api/owner/**`는 대상 데이터가 로그인한 매장 소유인지 확인 (아니면 403). 예약 접근 토큰·링크 토큰은 추측 불가한 무작위 값이고 DB에는 해시·암호문만 저장(암호화 키는 DB 밖). 입력값은 Bean Validation으로 검증 | 매장 간 접근 차단 테스트, 출시 전 OWASP Top 10 기준 점검 (11주차) |
| **휴대폰 인증 남용 방지** | 인증번호 3분 유효, 5회 틀리면 해당 번호 10분 잠금. 발송은 번호당 시간당 5회, IP당 시간당 20회까지 | 발송 건수 지표, 한도 초과 시 경보 (SMS 비용 폭주 방지) |
| **개인정보** | 수집 항목은 이름·휴대폰 번호뿐. 예약 시 수집·이용 동의. 사장님 외에는 손님 연락처를 보지 못함. 로그·오류 추적에는 번호를 마스킹(010-****-1234). DB 저장 시 암호화(관리형 DB 기본 암호화) | 로그 샘플 점검 |
| **확장성** | API 서버는 상태를 두지 않음(세션은 DB). 스케줄러는 ShedLock으로 중복 실행 방지. 서버를 2대 이상으로 늘려도 코드 변경 없음 | 로컬에서 2대 띄워 스케줄러 중복 실행 없음 확인 |
| **호환성** | 모바일 우선, 화면 폭 360px 이상. iOS Safari·Android Chrome 최근 2개 버전, **카카오톡·인스타그램 인앱 브라우저**에서 예약 흐름 전체 동작. 사장님 화면은 PC 브라우저도 지원 | 11주차 실기기 점검표 |
| **접근성** | WCAG 2.1 AA 지향: 터치 영역 44px 이상, 텍스트 대비 4.5:1 이상, 시간 선택 버튼에 텍스트 라벨, 폼 오류는 색상 외에 문구로도 안내 | 출시 전 자동 점검(axe) + 수동 확인 |
| **관측성** | 요청·오류·지연 지표, 409 SLOT_TAKEN·RESERVATION_LIMIT_EXCEEDED 건수, 알림 실패율, 스케줄러 마지막 실행 시각 수집. 서버 오류는 즉시 알림 | Actuator·Micrometer 대시보드, Sentry |
