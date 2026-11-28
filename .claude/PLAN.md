# 개발 계획 — 소규모 매장 예약 서비스 1차

> 기준 문서: `docs/PRD.md` (요구사항·설계), `docs/SPEC.md` (과제 조건)
> 진행 상태: `.claude/STATUS.md` · 단계별 상세: `.claude/plan/M0.md` ~ `M9.md`
> 작성일: 2026-11-28

---

## 1. 목표

PRD 2장 "넣을 기능"을 개발자 2명(A: 백엔드 중심, B: 프론트 중심)이 12주 안에 출시 가능한 품질로 구현한다.
우선순위는 PRD 1장 그대로 **① 중복 예약 방지 → ② 노쇼 방지**다. 일정이 밀리면 노쇼 방지 기능 중 뒤쪽(M8)부터 줄이고, 중복 방지(M1·M4)는 줄이지 않는다.

---

## 2. 구현 원칙 (PRD에서 나온 불변 조건)

모든 단계에서 지킨다. 어기는 구현은 리뷰에서 반려한다.

| # | 원칙 | 근거 |
|---|---|---|
| P1 | **시간 겹침의 최종 보장은 DB 배제 제약(`no_overlap`)이다.** 애플리케이션의 사전 확인은 안내용일 뿐이다 | PRD 4장, 6.1 |
| P2 | **1인당 예약 개수는 `customer` 행 upsert → `FOR UPDATE` 잠금 → 개수 세기** 순서로, READ COMMITTED 트랜잭션 안에서 판정한다 | PRD 4장 |
| P3 | **취소 결과 상태는 `CANCELLED` / `SAME_DAY_CANCELLED` / `NO_SHOW` 세 가지로 고정**하고, 어느 것인지는 항상 서버가 판정한다. 클라이언트는 상태를 보내지 않는다 | PRD 1장, 5장 |
| P4 | 취소·변경 마감 시각은 **예약 생성 시 계산해 예약에 저장**한다. 예약 변경 시에만 새 시작 시각 기준으로 다시 계산한다 | PRD 1장, 5장 14·15번 |
| P5 | 상태 전이는 **조건부 UPDATE(`WHERE status = :from`)** 로 하고, 전이마다 `reservation_event`를 남긴다. 예약 변경(시간·직원)은 이력을 남기지 않는다 | PRD 4장, 5장, 6.3 |
| P6 | 오류 응답은 **`@ControllerAdvice` + `ResponseEntityExceptionHandler` 상속 클래스 한 곳**에서 만든다. 컨트롤러·서비스에 try-catch로 응답을 만들지 않는다 | PRD 10장 오류 처리 |
| P7 | 시각은 DB `timestamptz`, 서버 UTC, 계산·표시는 `shop.timezone`. **현재 시각은 주입한 `Clock`으로만** 얻는다 (테스트에서 고정) | PRD 6.2, 10장 |
| P8 | 알림은 예약과 같은 트랜잭션에서 `notification_log`에 PENDING으로 쌓고, 발송은 워커가 한다 (트랜잭셔널 아웃박스) | PRD 10장 |
| P9 | DB 관련 테스트는 **Testcontainers PostgreSQL 16**으로만 한다. H2 금지 | PRD 9장 |
| P10 | 사장님 수동 등록(7번)·사장님 변경(15번)에는 1인당 개수·최대 예약 기간·노쇼 기준·변경 마감을 적용하지 않는다. 시간 겹침과 영업·근무시간은 똑같이 막는다 | PRD 5장 |
| P11 | 사장님·직원이 처리한 취소는 손님의 당일취소 횟수에 세지 않는다 | PRD 1장 |
| P12 | **외부로 나가는 권한 토큰(예약 접근 토큰, 링크 토큰)은 평문으로 저장·기록하지 않는다.** 조회는 SHA-256 해시로, 링크 재생성은 AES-256-GCM 암호문 복호화로만 한다. 키는 DB 밖에 두고, DB·로그·응답 캐시·알림 payload 어디에도 원문을 남기지 않는다 | PLAN S15 |

---

## 3. 프로젝트 구조

```
quest1/
├── backend/                     Spring Boot 3.x, Java 21, Gradle(Kotlin DSL)
│   ├── src/main/java/com/shopbooking/
│   │   ├── common/              ErrorCode, BusinessException, GlobalExceptionHandler, Clock·시간 유틸
│   │   ├── auth/                사장님 가입·로그인(세션), 휴대폰 인증
│   │   ├── shop/                매장·직원·시술·영업/근무시간·휴무
│   │   ├── availability/        가능 시간 계산, 단일 시각 검증
│   │   ├── policy/              취소·변경 마감 계산, 예약 기간·1인당 개수·노쇼 기준 판정
│   │   ├── customer/            손님 upsert·잠금, 이력
│   │   ├── reservation/         생성·조회·취소·변경·상태 전이, 멱등 키
│   │   ├── notification/        아웃박스, 워커, 템플릿, 대행사 어댑터
│   │   └── scheduler/           리마인드, 기한 만료, 정리 작업
│   ├── src/main/resources/db/migration/   Flyway SQL
│   └── src/test/java/...        단위 + Testcontainers 통합·동시성 테스트
├── frontend/                    React + TypeScript + Vite
│   └── src/
│       ├── app/                 라우터, QueryClient, 레이아웃
│       ├── api/                 fetch 래퍼(ErrorResponse 파싱, CSRF), API별 훅
│       ├── pages/customer/      /s/*, /r/*
│       ├── pages/owner/         /owner/*
│       └── components/          시간 선택기, 캘린더 그리드, 모달 등 공용
├── infra/                       docker-compose(로컬), nginx 설정, k6 스크립트
└── docs/                        PRD.md, SPEC.md
```

---

## 4. 마일스톤

| ID | 이름 | 목표 (완료 시 가능해지는 것) | 주차 | 주 담당 | 선행 | 상세 |
|---|---|---|---|---|---|---|
| M0 | 개발 기반 | 백엔드·프론트가 빌드되고, 공통 오류 처리와 Testcontainers 테스트가 CI에서 돈다 | 1 | A+B | - | [M0](plan/M0.md) |
| M1 | 데이터 모델 | PRD 4장 스키마·제약이 마이그레이션으로 생성되고, 겹침 제약이 테스트로 증명된다 | 1~2 | A | M0 | [M1](plan/M1.md) |
| M2 | 사장님 인증·매장 설정 | 사장님이 가입·로그인하고 영업시간·직원·근무시간·시술·휴무를 설정한다 | 2~3 | A+B | M1 | [M2](plan/M2.md) |
| M3 | 가능 시간 계산 | 손님이 매장 링크로 들어와 시술·직원·날짜를 고르면 가능한 시각이 보인다 | 4 | A+B | M2 | [M3](plan/M3.md) |
| M4 | 예약 생성·동시성 | 손님이 휴대폰 인증 후 예약하고, 사장님이 수동 등록한다. 동시 요청에도 중복 0건 | 4~6 | A+B | M3 | [M4](plan/M4.md) |
| M5 | 예약 조회·취소·변경 | 손님이 링크로 조회·취소·변경하고, 사장님이 취소·변경한다. 취소 상태 판정이 정확하다 | 6~7 | A+B | M4 | [M5](plan/M5.md) |
| M6 | 사장님 운영 화면 | 캘린더, 예약 상세, 수동 등록 화면, 입금 확인, 예약 정책 설정을 쓴다 | 7~8 | B+A | M4, M5 | [M6](plan/M6.md) |
| M7 | 알림·스케줄러 | 확정·리마인드·취소 알림이 실제로 나가고, 입금·승인 기한이 지나면 자동 만료된다 | 9 | A | M4 | [M7](plan/M7.md) |
| M8 | 노쇼 처리·확정 조건 | 방문·노쇼를 처리하고, 노쇼 N회 이상 손님은 승인 대기 또는 예약금 필수로 바뀐다 | 10 | A+B | M5, M6, M7 | [M8](plan/M8.md) |
| M9 | 품질·출시 | 보안·성능·호환성·접근성 기준을 통과하고, 운영 환경에 배포해 베타 매장이 쓴다 | 11~12 | A+B | 전체 | [M9](plan/M9.md) |

### 의존 관계

```mermaid
flowchart LR
  M0 --> M1 --> M2 --> M3 --> M4
  M4 --> M5 --> M6
  M4 --> M7
  M5 --> M8
  M6 --> M8
  M7 --> M8
  M8 --> M9
  M6 --> M9
```

- M7(알림)은 M4가 끝나면 M5·M6와 병행할 수 있다. M4부터 알림은 `notification_log`에 쌓이기만 하고, M7에서 실제 발송이 붙는다.
- B(프론트)는 각 단계 백엔드 API 계약(요청·응답 DTO)이 확정되면 목 데이터로 먼저 화면을 만들고, API가 나오면 붙인다.

### 주차별 배치

| 주차 | A (백엔드) | B (프론트) |
|---|---|---|
| 1 | M0 백엔드 기반, M1 스키마·제약 | M0 프론트 기반, 라우트 골격, 와이어프레임 |
| 2~3 | M1 마무리, M2 인증·매장 설정 API | M2 로그인·가입, 매장·직원·시술 설정 화면 |
| 4 | M3 가능 시간 계산, M4 휴대폰 인증·정책 모듈 | M3 매장 첫 화면, 시간 선택 |
| 5~6 | M4 예약 생성·멱등·동시성 테스트, M5 시작 | M4 인증·완료 화면, 오류 흐름 |
| 7 | M5 취소·변경 API | M5 예약 확인·취소·변경 화면 |
| 8 | M6 캘린더·정책·입금 확인 API | M6 캘린더, 예약 상세, 수동 등록, 정책 설정 |
| 9 | M7 알림 워커·스케줄러 | M6 마무리, M8 화면 선작업 |
| 10 | M8 노쇼 처리·확정 조건·승인 | M8 승인 대기, 방문/노쇼, 이력 표시 |
| 11 | M9 보안·부하·관측성·배포 | M9 호환성·접근성 |
| 12 | M9 베타 운영·버그 수정·출시 | 동일 |

---

## 5. PRD 보완 사항 (계획 중 결정)

PRD에 없거나 모호해서 이 계획에서 정한 것이다. PRD에 반영할지 검토가 필요하다.

| # | 항목 | 결정 | 단계 |
|---|---|---|---|
| S1 | 사장님 계정 테이블 | `owner_account(id, shop_id, email, password_hash, phone, created_at)` 추가. `phone`은 사장님 알림 수신용 | M1 |
| S2 | 예약금 입금 계좌 | `shop.deposit_bank_name / deposit_account_no / deposit_account_holder` 추가 (입금 대기 안내에 필요) | M1, M2 |
| S3 | 예약 후보 간격 | `shop.slot_interval_minutes`(기본 30) 추가. PRD 6.2는 "매장 설정 가능"이라 했지만 컬럼이 없음 | M1, M3 |
| S4 | 입금 기한 | `reservation.deposit_due_at` 추가. `생성 시각 + deposit_wait_hours`와 `시작 - 최소 리드타임` 중 이른 시각 | M1, M4 |
| S5 | 알림 아웃박스 컬럼 | `notification_log`에 `recipient_type(CUSTOMER/OWNER)`, `recipient_phone`, `payload`, `attempt_count`, `next_attempt_at`, `dedupe_key`(유니크) 추가 | M1, M7 |
| S6 | 멱등 키 저장 | `idempotency_key(shop_id, idem_key, request_hash, reservation_id, created_at)`, `(shop_id, idem_key)` PK, 24시간 보관. 응답 본문에 예약 토큰이 들어가므로 응답을 저장하지 않고 `reservation_id`로 다시 만든다(S15) | M1, M4 |
| S7 | 휴대폰 인증 | `phone_verification` 테이블과 API 2개 추가: `POST /api/shops/{slug}/phone-verifications`, `POST /api/shops/{slug}/phone-verifications/confirm`. 오류 코드 `VERIFICATION_FAILED`(422), `VERIFICATION_RATE_LIMITED`(429) 추가 | M1, M4 |
| S8 | 손님 조회 | `GET /api/owner/customers?phone=` 추가. 수동 등록 화면의 노쇼 이력 경고에 사용 | M6 |
| S9 | 근무시간·휴무 충돌 | 9·10번은 충돌이 있으면 저장하지 않고 409 + 목록 반환. 사장님이 확인 후 `confirm=true`로 다시 보내면 저장 (예약은 건드리지 않음) | M2 |
| S10 | 링크 클릭 추적 | 링크 전용 무작위 토큰(128비트) 추가, 저장은 S15 방식(`link_token_hash`·`link_token_enc`). `GET /api/l/{linkToken}` → `clicked_at` 기록 후 `/r/:accessToken`으로 리다이렉트 (6.3 검증 데이터). 순차 번호인 `notification_log.id`를 경로에 쓰면 차례로 호출해 모든 예약의 `access_token`을 얻을 수 있으므로 금지 | M1, M7 |
| S11 | 리마인드 시각 | 전날 리마인드는 **전날 19:00(매장 시간대)**. 예약 생성이 그 이후면 생략. 3시간 전 리마인드는 생성~시작이 3시간 미만이면 생략 | M7 |
| S12 | 도입 전 노쇼 기준선 | `shop.baseline_monthly_no_show` 추가, 가입 화면에서 입력 (6.3 기준선 설문) | M1, M2 |
| S13 | 승인 대기 목록 | 별도 API 없이 6번에 `status` 필터 추가 (`?status=PENDING_APPROVAL`) | M8 |
| S15 | 토큰 저장 방식 | `reservation.access_token` → `access_token_hash`(SHA-256, 유니크, 조회용) + `access_token_enc`(AES-256-GCM, 링크 재생성용). `notification_log.link_token`도 같은 방식. 키는 환경변수(운영은 KMS·비밀 관리자)로 주입하고 키 버전을 암호문 앞에 붙여 교체에 대비 (P12) | M0, M1, M4, M5, M7, M9 |
| S14 | 시작 임박 예약의 승인 대기 | 보정한 승인 기한(`시작 - 최소 리드타임`)이 이미 지났으면 승인할 시간이 없으므로 예약을 받지 않고 422 `OUTSIDE_BOOKING_WINDOW` | M8 |

---

## 6. 공통 완료 기준 (Definition of Done)

각 작업은 아래를 모두 만족해야 STATUS.md에서 완료로 표시한다.

1. 기능이 해당 단계 문서의 "완료 조건"을 만족한다.
2. 백엔드: 단위 테스트 + 관련 Testcontainers 통합 테스트가 있고 CI에서 통과한다.
3. 프론트: 타입 오류·린트 오류 없음, 주요 상태(로딩·오류·빈 목록)가 화면에 처리돼 있다.
4. 새 오류 코드는 `ErrorCode`에 추가되고 PRD 5장·10장 표와 일치한다.
5. API 요청·응답이 바뀌면 PRD 5장(또는 이 문서의 보완 사항)에 반영한다.
6. 2장 구현 원칙 P1~P12를 어기지 않는다.

---

## 7. 작업 규칙

- 작업을 시작할 때 `STATUS.md`에서 해당 작업을 `[~]`(진행 중)로, 끝나면 `[x]`로 바꾸고 마일스톤 진행 수를 갱신한다.
- 막힌 작업은 `[!]`로 표시하고 STATUS.md "막힌 일"에 이유와 필요한 결정을 적는다.
- 계획과 다르게 구현해야 하면 먼저 해당 `plan/Mn.md`를 고치고, STATUS.md "결정 기록"에 날짜와 이유를 남긴다.
- 단계 문서의 작업 ID(예: `M4-6`)를 커밋 메시지·PR 제목 앞에 붙인다.

---

## 8. 주요 리스크

| 리스크 | 영향 | 대응 |
|---|---|---|
| 배제 제약 위반이 JPA 지연 flush로 다른 예외에 감싸져 409로 안 바뀜 | 중복 방지 응답 오류 | 예약 INSERT·변경 UPDATE는 네이티브 쿼리나 `saveAndFlush`로 즉시 실행 (M4·M5), 통합 테스트로 확인 |
| 관리형 PostgreSQL에서 `btree_gist` 확장을 못 씀 | P1 붕괴 | M0에서 배포 대상 DB의 확장 지원을 먼저 확인 (M9-7 선행 확인) |
| 알림 대행사 미정·템플릿 사전 심사 지연 (알림톡은 템플릿 승인 필요) | M7 지연 | 어댑터 인터페이스 + Fake로 개발, 대행사·템플릿 신청은 늦어도 6주차에 시작 |
| 카카오톡·인스타 인앱 브라우저의 쿠키·리다이렉트 차이 | 손님 흐름 이탈 | 손님 흐름은 쿠키에 의존하지 않음(토큰은 URL·요청 본문). M4부터 실기기로 수시 확인 |
| 토큰 암호화 키 분실 | 이미 보낸 링크는 해시로 계속 동작하지만, 이후 알림에 링크를 다시 만들 수 없음 | 키를 비밀 관리자에 백업, 키 버전 관리. 분실 시 해당 예약에 새 토큰을 발급해 알림 재발송하는 절차를 M9-8 복구 절차서에 포함 |
| 일정 지연 | 출시 지연 | M8의 예약금 필수 방식 → 승인 방식만 먼저, 정책 설정 화면 단순화 순으로 축소. M1·M4·M5는 축소하지 않음 |
