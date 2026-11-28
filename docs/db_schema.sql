-- =============================================================================
-- 소규모 매장 예약 서비스 1차 — DB 스키마 (PostgreSQL 16)
-- =============================================================================
-- 근거: docs/PRD.md 4장(데이터 모델·예약 상태·주요 제약 조건), 5장(API), 6장(설계 질문)
--       .claude/PLAN.md 5장 보완 사항(S1~S14) — 해당 항목은 주석에 [보완 S#]로 표시
-- 용도: M1 Flyway 마이그레이션(V1__init.sql, V2__session_shedlock.sql)의 원본
--
-- 공통 규칙
--   - 모든 시각은 timestamptz(UTC 저장), 계산·표시는 shop.timezone 기준 (PRD 6.2)
--   - 상태·구분 값은 varchar + CHECK 제약으로 관리 (enum 타입 변경 비용 회피)
--   - 금액은 원 단위 정수
--   - 휴대폰 번호는 숫자만 저장 (예: 01012345678)
--   - 매장 간 데이터 섞임을 막기 위해 예약은 (id, shop_id) 복합 FK로 같은 매장의
--     직원·시술·손님만 참조한다
--   - 외부로 나가는 권한 토큰(예약 access_token, 알림 link_token)은 평문으로 저장하지 않는다.
--     *_hash  = SHA-256(토큰) 16진수 64자. 들어온 토큰을 해시해 조회 (유니크)
--     *_enc   = AES-256-GCM 암호문 "{키버전}:{base64url(IV 12바이트 ‖ 암호문 ‖ 태그)}".
--               알림 링크를 다시 만들 때만 복호화. 키는 DB 밖(환경변수·KMS)에 둔다
--     DB만 유출돼서는 토큰을 복원할 수 없다
-- =============================================================================

-- 배제 제약(EXCLUDE USING gist)에서 bigint(=)와 tstzrange(&&)를 함께 쓰기 위한 확장
CREATE EXTENSION IF NOT EXISTS btree_gist;


-- =============================================================================
-- 1. shop — 매장
-- =============================================================================
CREATE TABLE shop (
    id                          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    slug                        varchar(50)  NOT NULL,
    name                        varchar(100) NOT NULL,
    timezone                    varchar(50)  NOT NULL DEFAULT 'Asia/Seoul',

    -- 예약 접수 규칙
    booking_lead_minutes        integer      NOT NULL DEFAULT 60,
    booking_window_days         integer      NOT NULL DEFAULT 28,
    slot_interval_minutes       integer      NOT NULL DEFAULT 30,

    -- 예약금
    deposit_wait_hours          integer      NOT NULL DEFAULT 3,
    deposit_bank_name           varchar(50),
    deposit_account_no          varchar(50),
    deposit_account_holder      varchar(50),

    -- 취소·변경 기준
    cancel_cutoff_type          varchar(20)  NOT NULL DEFAULT 'DAY_START',
    cancel_cutoff_hours         integer,
    change_cutoff_type          varchar(20)  NOT NULL DEFAULT 'DAY_START',
    change_cutoff_hours         integer,

    -- 노쇼 방지 정책
    max_active_per_customer     integer               DEFAULT 2,
    no_show_threshold           integer               DEFAULT 2,
    no_show_action              varchar(20)  NOT NULL DEFAULT 'REQUIRE_APPROVAL',
    risk_deposit_amount         integer      NOT NULL DEFAULT 0,
    approval_wait_hours         integer      NOT NULL DEFAULT 12,

    -- 효과 검증용 기준선
    baseline_monthly_no_show    integer,

    created_at                  timestamptz  NOT NULL DEFAULT now(),
    updated_at                  timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT uq_shop_slug UNIQUE (slug),
    CONSTRAINT chk_shop_slug_format CHECK (slug ~ '^[a-z0-9][a-z0-9-]{1,48}[a-z0-9]$'),
    CONSTRAINT chk_shop_lead CHECK (booking_lead_minutes >= 0),
    CONSTRAINT chk_shop_window CHECK (booking_window_days >= 1),
    CONSTRAINT chk_shop_slot_interval CHECK (slot_interval_minutes BETWEEN 5 AND 120),
    CONSTRAINT chk_shop_deposit_wait CHECK (deposit_wait_hours >= 1),
    CONSTRAINT chk_shop_cancel_cutoff CHECK (
        (cancel_cutoff_type = 'DAY_START'    AND cancel_cutoff_hours IS NULL) OR
        (cancel_cutoff_type = 'HOURS_BEFORE' AND cancel_cutoff_hours BETWEEN 1 AND 72)
    ),
    CONSTRAINT chk_shop_change_cutoff CHECK (
        (change_cutoff_type = 'DAY_START'    AND change_cutoff_hours IS NULL) OR
        (change_cutoff_type = 'HOURS_BEFORE' AND change_cutoff_hours BETWEEN 1 AND 72)
    ),
    CONSTRAINT chk_shop_max_active CHECK (max_active_per_customer IS NULL OR max_active_per_customer >= 1),
    CONSTRAINT chk_shop_no_show_threshold CHECK (no_show_threshold IS NULL OR no_show_threshold >= 1),
    CONSTRAINT chk_shop_no_show_action CHECK (no_show_action IN ('REQUIRE_DEPOSIT', 'REQUIRE_APPROVAL')),
    CONSTRAINT chk_shop_risk_deposit CHECK (
        risk_deposit_amount >= 0 AND
        (no_show_action <> 'REQUIRE_DEPOSIT' OR risk_deposit_amount > 0)
    ),
    CONSTRAINT chk_shop_approval_wait CHECK (approval_wait_hours >= 1),
    CONSTRAINT chk_shop_baseline CHECK (baseline_monthly_no_show IS NULL OR baseline_monthly_no_show >= 0)
);

COMMENT ON TABLE  shop IS '매장. 예약 링크의 단위이자 모든 데이터의 소유 단위. 예약 접수·취소·변경·노쇼 방지 정책을 매장별로 가진다 (PRD 4장)';
COMMENT ON COLUMN shop.id IS '매장 ID (PK)';
COMMENT ON COLUMN shop.slug IS '예약 링크 경로용 식별자. /s/{slug} 로 손님이 접속 (유니크, 소문자·숫자·하이픈)';
COMMENT ON COLUMN shop.name IS '매장 이름 (손님 화면·알림 메시지에 표시)';
COMMENT ON COLUMN shop.timezone IS '매장 시간대. 영업시간·마감 시각 계산과 화면 표시 기준 (기본 Asia/Seoul)';
COMMENT ON COLUMN shop.booking_lead_minutes IS '최소 리드타임(분). 현재 시각 + 이 값 이전의 시각은 예약 불가 (기본 60분, PRD 6.2)';
COMMENT ON COLUMN shop.booking_window_days IS '최대 예약 가능 기간(일). 오늘부터 이 기간 안의 날짜만 손님 예약 가능 (기본 28일 = 4주, PRD 6.3 ⑥)';
COMMENT ON COLUMN shop.slot_interval_minutes IS '예약 후보 시작 시각 간격(분). 영업 시작 시각부터 이 간격으로 후보를 만든다 (기본 30분) [보완 S3]';
COMMENT ON COLUMN shop.deposit_wait_hours IS '예약금 입금 기한(시간). 예약 생성 후 이 시간 안에 입금 확인이 안 되면 자동 만료 (기본 3시간)';
COMMENT ON COLUMN shop.deposit_bank_name IS '예약금 입금 은행명 (입금 대기 안내에 표시) [보완 S2]';
COMMENT ON COLUMN shop.deposit_account_no IS '예약금 입금 계좌번호 [보완 S2]';
COMMENT ON COLUMN shop.deposit_account_holder IS '예약금 입금 계좌 예금주 [보완 S2]';
COMMENT ON COLUMN shop.cancel_cutoff_type IS '취소 기준 시각 방식. DAY_START=예약일 0시부터 당일취소, HOURS_BEFORE=예약 시작 N시간 전부터 당일취소 (PRD 1장)';
COMMENT ON COLUMN shop.cancel_cutoff_hours IS '취소 기준 시간(1~72). cancel_cutoff_type=HOURS_BEFORE일 때만 값이 있음';
COMMENT ON COLUMN shop.change_cutoff_type IS '변경 마감 시각 방식. DAY_START=예약일 0시 전까지 변경 가능, HOURS_BEFORE=예약 시작 N시간 전까지 변경 가능 (PRD 2장)';
COMMENT ON COLUMN shop.change_cutoff_hours IS '변경 마감 시간(1~72). change_cutoff_type=HOURS_BEFORE일 때만 값이 있음';
COMMENT ON COLUMN shop.max_active_per_customer IS '손님 1인당(인증된 휴대폰 기준) 동시에 가질 수 있는 유효 예약 수. NULL이면 제한 없음 (기본 2, PRD 6.3 ⑤)';
COMMENT ON COLUMN shop.no_show_threshold IS '노쇼 기준 횟수. 손님의 이 매장 노쇼가 이 값 이상이면 no_show_action 적용. NULL이면 기능 끔 (기본 2, PRD 6.3 ⑦)';
COMMENT ON COLUMN shop.no_show_action IS '노쇼 기준 이상 손님에게 적용할 조치. REQUIRE_DEPOSIT=예약금 필수, REQUIRE_APPROVAL=매장 승인 후 확정 (기본 승인)';
COMMENT ON COLUMN shop.risk_deposit_amount IS '노쇼 기준 이상 손님에게 받을 예약금(원). 시술 예약금이 0일 때 적용. REQUIRE_DEPOSIT이면 0보다 커야 함';
COMMENT ON COLUMN shop.approval_wait_hours IS '승인 대기 기한(시간). 이 시간 안에 사장님이 승인하지 않으면 자동 만료 (기본 12시간, 예약 시작 - 리드타임보다 늦으면 당겨짐)';
COMMENT ON COLUMN shop.baseline_monthly_no_show IS '도입 전 월평균 노쇼 건수(가입 시 설문). 노쇼율 감소 효과 비교의 기준선 (PRD 6.3) [보완 S12]';
COMMENT ON COLUMN shop.created_at IS '생성 시각';
COMMENT ON COLUMN shop.updated_at IS '마지막 수정 시각';


-- =============================================================================
-- 2. owner_account — 사장님 계정 [보완 S1]
-- =============================================================================
CREATE TABLE owner_account (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_id         bigint       NOT NULL REFERENCES shop (id),
    email           varchar(255) NOT NULL,
    password_hash   varchar(100) NOT NULL,
    phone           varchar(20)  NOT NULL,
    created_at      timestamptz  NOT NULL DEFAULT now(),
    updated_at      timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT uq_owner_account_shop UNIQUE (shop_id),
    CONSTRAINT uq_owner_account_email UNIQUE (email),
    CONSTRAINT chk_owner_account_phone CHECK (phone ~ '^[0-9]{9,11}$')
);

COMMENT ON TABLE  owner_account IS '사장님 계정. 1차는 매장당 계정 1개를 사장님·직원이 함께 사용 (직원 개별 로그인은 2차) [보완 S1]';
COMMENT ON COLUMN owner_account.id IS '사장님 계정 ID (PK)';
COMMENT ON COLUMN owner_account.shop_id IS '소유 매장 ID (FK → shop, 매장당 1계정이라 유니크)';
COMMENT ON COLUMN owner_account.email IS '로그인 이메일 (유니크)';
COMMENT ON COLUMN owner_account.password_hash IS 'BCrypt로 해시한 비밀번호';
COMMENT ON COLUMN owner_account.phone IS '사장님 휴대폰 번호. 새 예약·취소·변경·승인 요청 알림 수신용';
COMMENT ON COLUMN owner_account.created_at IS '생성 시각';
COMMENT ON COLUMN owner_account.updated_at IS '마지막 수정 시각 (비밀번호 변경 시 모든 세션 삭제)';


-- =============================================================================
-- 3. staff — 직원
-- =============================================================================
CREATE TABLE staff (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_id     bigint       NOT NULL REFERENCES shop (id),
    name        varchar(50)  NOT NULL,
    active      boolean      NOT NULL DEFAULT true,
    created_at  timestamptz  NOT NULL DEFAULT now(),
    updated_at  timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT uq_staff_id_shop UNIQUE (id, shop_id)   -- 예약의 복합 FK 대상
);

COMMENT ON TABLE  staff IS '직원. 예약은 직원 단위로 시간을 점유하며, 중복 예약 방지(no_overlap)도 직원 기준 (PRD 4장)';
COMMENT ON COLUMN staff.id IS '직원 ID (PK)';
COMMENT ON COLUMN staff.shop_id IS '소속 매장 ID (FK → shop)';
COMMENT ON COLUMN staff.name IS '직원 이름 (손님 화면의 직원 선택·사장님 캘린더에 표시)';
COMMENT ON COLUMN staff.active IS '활성 여부. false면 가능 시간 계산·새 예약 대상에서 제외 (기존 예약 이력 보존을 위해 삭제 대신 비활성화)';
COMMENT ON COLUMN staff.created_at IS '생성 시각';
COMMENT ON COLUMN staff.updated_at IS '마지막 수정 시각';


-- =============================================================================
-- 4. service — 시술(레슨)
-- =============================================================================
CREATE TABLE service (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_id         bigint       NOT NULL REFERENCES shop (id),
    name            varchar(100) NOT NULL,
    duration_min    integer      NOT NULL,
    buffer_min      integer      NOT NULL DEFAULT 0,
    deposit_amount  integer      NOT NULL DEFAULT 0,
    active          boolean      NOT NULL DEFAULT true,
    created_at      timestamptz  NOT NULL DEFAULT now(),
    updated_at      timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT uq_service_id_shop UNIQUE (id, shop_id),  -- 예약의 복합 FK 대상
    CONSTRAINT chk_service_duration CHECK (duration_min > 0),
    CONSTRAINT chk_service_buffer CHECK (buffer_min >= 0),
    CONSTRAINT chk_service_deposit CHECK (deposit_amount >= 0)
);

COMMENT ON TABLE  service IS '시술(1:1 레슨 포함). 소요시간·정리시간이 예약의 점유 구간을, 예약금이 입금 대기 여부를 결정 (PRD 4장)';
COMMENT ON COLUMN service.id IS '시술 ID (PK)';
COMMENT ON COLUMN service.shop_id IS '소속 매장 ID (FK → shop)';
COMMENT ON COLUMN service.name IS '시술 이름';
COMMENT ON COLUMN service.duration_min IS '시술 소요시간(분). 예약 end_at = start_at + 이 값';
COMMENT ON COLUMN service.buffer_min IS '정리시간(분). 시술 후 다음 예약을 받을 수 없는 시간. occupied_until = end_at + 이 값';
COMMENT ON COLUMN service.deposit_amount IS '시술 예약금(원). 0이면 예약금 없음, 0보다 크면 예약이 입금 대기(PENDING_DEPOSIT)로 생성';
COMMENT ON COLUMN service.active IS '판매 여부. false면 손님 시술 목록·새 예약에서 제외 (기존 예약이 참조하므로 삭제 대신 비활성화) [보완]';
COMMENT ON COLUMN service.created_at IS '생성 시각';
COMMENT ON COLUMN service.updated_at IS '마지막 수정 시각';


-- =============================================================================
-- 5. staff_service — 직원별 가능 시술
-- =============================================================================
CREATE TABLE staff_service (
    shop_id     bigint NOT NULL REFERENCES shop (id),
    staff_id    bigint NOT NULL,
    service_id  bigint NOT NULL,

    PRIMARY KEY (staff_id, service_id),
    -- 같은 매장의 직원·시술끼리만 연결 (다른 매장 직원과 시술의 매핑 차단)
    CONSTRAINT fk_staff_service_staff   FOREIGN KEY (staff_id, shop_id)   REFERENCES staff (id, shop_id),
    CONSTRAINT fk_staff_service_service FOREIGN KEY (service_id, shop_id) REFERENCES service (id, shop_id)
);

COMMENT ON TABLE  staff_service IS '직원이 할 수 있는 시술 매핑 (N:M). 가능 시간 계산과 "직원 상관없음" 선택 시 후보 직원 결정에 사용. 직원과 시술이 같은 매장일 때만 연결 가능 (복합 FK)';
COMMENT ON COLUMN staff_service.shop_id IS '매장 ID (FK → shop). 직원·시술 복합 FK의 매장 일치 기준으로, 다른 매장의 직원과 시술을 잇는 매핑을 DB에서 차단 [보완]';
COMMENT ON COLUMN staff_service.staff_id IS '직원 ID (FK → staff, 같은 매장)';
COMMENT ON COLUMN staff_service.service_id IS '시술 ID (FK → service, 같은 매장)';


-- =============================================================================
-- 6. business_hours — 매장 요일별 영업시간
-- =============================================================================
CREATE TABLE business_hours (
    shop_id     bigint   NOT NULL REFERENCES shop (id),
    day_of_week smallint NOT NULL,
    open_time   time     NOT NULL,
    close_time  time     NOT NULL,

    PRIMARY KEY (shop_id, day_of_week),
    CONSTRAINT chk_business_hours_dow CHECK (day_of_week BETWEEN 1 AND 7),
    CONSTRAINT chk_business_hours_time CHECK (open_time < close_time)
);

COMMENT ON TABLE  business_hours IS '매장 요일별 정기 영업시간. 행이 없는 요일은 정기 휴무. 자정을 넘는 영업은 1차 미지원 (PRD 6.2)';
COMMENT ON COLUMN business_hours.shop_id IS '매장 ID (FK → shop)';
COMMENT ON COLUMN business_hours.day_of_week IS '요일 (ISO-8601: 1=월요일 ~ 7=일요일)';
COMMENT ON COLUMN business_hours.open_time IS '영업 시작 시각 (매장 시간대 기준)';
COMMENT ON COLUMN business_hours.close_time IS '영업 종료 시각 (매장 시간대 기준, open_time보다 늦어야 함)';


-- =============================================================================
-- 7. staff_working_hours — 직원 요일별 근무시간
-- =============================================================================
CREATE TABLE staff_working_hours (
    staff_id    bigint   NOT NULL REFERENCES staff (id),
    day_of_week smallint NOT NULL,
    start_time  time     NOT NULL,
    end_time    time     NOT NULL,

    PRIMARY KEY (staff_id, day_of_week),
    CONSTRAINT chk_staff_working_hours_dow CHECK (day_of_week BETWEEN 1 AND 7),
    CONSTRAINT chk_staff_working_hours_time CHECK (start_time < end_time)
);

COMMENT ON TABLE  staff_working_hours IS '직원 요일별 정기 근무시간. 실제 예약 가능 시간은 근무시간 ∩ 매장 영업시간 (PRD 6.2). 행이 없는 요일은 비근무';
COMMENT ON COLUMN staff_working_hours.staff_id IS '직원 ID (FK → staff)';
COMMENT ON COLUMN staff_working_hours.day_of_week IS '요일 (ISO-8601: 1=월요일 ~ 7=일요일)';
COMMENT ON COLUMN staff_working_hours.start_time IS '근무 시작 시각 (매장 시간대 기준)';
COMMENT ON COLUMN staff_working_hours.end_time IS '근무 종료 시각 (매장 시간대 기준)';


-- =============================================================================
-- 8. schedule_exception — 날짜별 예외(휴무·단축 영업)
-- =============================================================================
CREATE TABLE schedule_exception (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_id         bigint      NOT NULL REFERENCES shop (id),
    staff_id        bigint               REFERENCES staff (id),
    exception_date  date        NOT NULL,
    type            varchar(10) NOT NULL,
    start_time      time,
    end_time        time,
    created_at      timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_schedule_exception UNIQUE NULLS NOT DISTINCT (shop_id, staff_id, exception_date),
    CONSTRAINT chk_schedule_exception_type CHECK (type IN ('CLOSED', 'CUSTOM')),
    CONSTRAINT chk_schedule_exception_time CHECK (
        (type = 'CLOSED' AND start_time IS NULL AND end_time IS NULL) OR
        (type = 'CUSTOM' AND start_time IS NOT NULL AND end_time IS NOT NULL AND start_time < end_time)
    )
);

COMMENT ON TABLE  schedule_exception IS '특정 날짜의 정기 일정 예외. 매장 전체 또는 특정 직원의 휴무(CLOSED)·단축/변경 영업(CUSTOM). 추가 시 기존 예약과 충돌하면 사장님에게 목록을 보여줌 (PRD 5장 10번)';
COMMENT ON COLUMN schedule_exception.id IS '예외 ID (PK)';
COMMENT ON COLUMN schedule_exception.shop_id IS '매장 ID (FK → shop)';
COMMENT ON COLUMN schedule_exception.staff_id IS '직원 ID (FK → staff). NULL이면 매장 전체에 적용';
COMMENT ON COLUMN schedule_exception.exception_date IS '예외 날짜 (매장 시간대 기준 달력 날짜. PRD의 date 컬럼, 예약어 회피를 위해 이름 변경)';
COMMENT ON COLUMN schedule_exception.type IS '예외 종류. CLOSED=그날 휴무, CUSTOM=그날만 start_time~end_time으로 운영';
COMMENT ON COLUMN schedule_exception.start_time IS 'CUSTOM일 때 그날의 시작 시각 (CLOSED면 NULL)';
COMMENT ON COLUMN schedule_exception.end_time IS 'CUSTOM일 때 그날의 종료 시각 (CLOSED면 NULL)';
COMMENT ON COLUMN schedule_exception.created_at IS '생성 시각';


-- =============================================================================
-- 9. customer — 손님 (매장별)
-- =============================================================================
CREATE TABLE customer (
    id                      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_id                 bigint      NOT NULL REFERENCES shop (id),
    name                    varchar(50) NOT NULL,
    phone                   varchar(20) NOT NULL,
    no_show_count           integer     NOT NULL DEFAULT 0,
    same_day_cancel_count   integer     NOT NULL DEFAULT 0,
    policy_exempt           boolean     NOT NULL DEFAULT false,
    created_at              timestamptz NOT NULL DEFAULT now(),
    updated_at              timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_customer_shop_phone UNIQUE (shop_id, phone),
    CONSTRAINT uq_customer_id_shop UNIQUE (id, shop_id),   -- 예약의 복합 FK 대상
    CONSTRAINT chk_customer_phone CHECK (phone ~ '^[0-9]{9,11}$'),
    CONSTRAINT chk_customer_counts CHECK (no_show_count >= 0 AND same_day_cancel_count >= 0)
);

COMMENT ON TABLE  customer IS '손님. 회원가입 없이 휴대폰 인증으로 식별하며 매장별로 따로 관리 (다른 매장 이력은 공유하지 않음). 1인당 예약 개수 판정 시 이 행을 잠가 동시 요청을 직렬화 (PRD 4장)';
COMMENT ON COLUMN customer.id IS '손님 ID (PK)';
COMMENT ON COLUMN customer.shop_id IS '매장 ID (FK → shop)';
COMMENT ON COLUMN customer.name IS '손님 이름 (최근 예약 시 입력한 값으로 갱신)';
COMMENT ON COLUMN customer.phone IS '휴대폰 번호(숫자만). (shop_id, phone) 유니크로 같은 매장의 같은 손님을 하나로 묶어 이력을 쌓는다';
COMMENT ON COLUMN customer.no_show_count IS '이 매장 노쇼 누적 횟수. 사장님이 NO_SHOW 처리할 때 +1. no_show_threshold 판정 기준 (PRD 6.3 ④⑦)';
COMMENT ON COLUMN customer.same_day_cancel_count IS '당일취소 누적 횟수. 손님이 링크로 직접 한 당일취소만 집계하고, 사장님·직원이 처리한 취소는 세지 않음 (PRD 1장)';
COMMENT ON COLUMN customer.policy_exempt IS '제한 해제 여부. true면 1인당 개수 제한·노쇼 기준 조치를 적용하지 않음 (단골, 오처리된 노쇼 등 사장님 판단, PRD 6.3)';
COMMENT ON COLUMN customer.created_at IS '최초 예약(또는 수동 등록) 시각';
COMMENT ON COLUMN customer.updated_at IS '마지막 수정 시각';


-- =============================================================================
-- 10. reservation — 예약 (단일 장부)
-- =============================================================================
CREATE TABLE reservation (
    id                  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_id             bigint      NOT NULL REFERENCES shop (id),
    staff_id            bigint      NOT NULL,
    service_id          bigint      NOT NULL,
    customer_id         bigint      NOT NULL,

    start_at            timestamptz NOT NULL,
    end_at              timestamptz NOT NULL,
    occupied_until      timestamptz NOT NULL,

    status              varchar(20) NOT NULL,
    source              varchar(10) NOT NULL,

    deposit_amount      integer     NOT NULL DEFAULT 0,
    deposit_status      varchar(15) NOT NULL DEFAULT 'NOT_REQUIRED',
    deposit_due_at      timestamptz,

    confirm_reason      varchar(15) NOT NULL DEFAULT 'NORMAL',
    approval_due_at     timestamptz,

    cancel_cutoff_at    timestamptz NOT NULL,
    change_cutoff_at    timestamptz NOT NULL,
    cancel_reason       varchar(10),

    access_token_hash   char(64)     NOT NULL,
    access_token_enc    varchar(200) NOT NULL,
    created_at          timestamptz NOT NULL DEFAULT now(),
    updated_at          timestamptz NOT NULL DEFAULT now(),

    -- 같은 매장의 직원·시술·손님만 참조 (매장 간 데이터 섞임 방지)
    CONSTRAINT fk_reservation_staff    FOREIGN KEY (staff_id, shop_id)    REFERENCES staff (id, shop_id),
    CONSTRAINT fk_reservation_service  FOREIGN KEY (service_id, shop_id)  REFERENCES service (id, shop_id),
    CONSTRAINT fk_reservation_customer FOREIGN KEY (customer_id, shop_id) REFERENCES customer (id, shop_id),

    CONSTRAINT uq_reservation_access_token_hash UNIQUE (access_token_hash),
    CONSTRAINT chk_reservation_access_token_hash CHECK (access_token_hash ~ '^[0-9a-f]{64}$'),

    CONSTRAINT chk_reservation_time_order CHECK (start_at < end_at AND end_at <= occupied_until),
    CONSTRAINT chk_reservation_status CHECK (status IN (
        'PENDING_DEPOSIT', 'PENDING_APPROVAL', 'CONFIRMED',
        'CANCELLED', 'SAME_DAY_CANCELLED', 'NO_SHOW', 'COMPLETED', 'EXPIRED', 'REJECTED'
    )),
    CONSTRAINT chk_reservation_source CHECK (source IN ('ONLINE', 'PHONE', 'WALK_IN')),
    CONSTRAINT chk_reservation_deposit_status CHECK (deposit_status IN ('NOT_REQUIRED', 'WAITING', 'PAID')),
    CONSTRAINT chk_reservation_deposit CHECK (
        deposit_amount >= 0 AND
        (deposit_status = 'NOT_REQUIRED') = (deposit_amount = 0) AND
        (status <> 'PENDING_DEPOSIT' OR (deposit_status = 'WAITING' AND deposit_due_at IS NOT NULL))
    ),
    CONSTRAINT chk_reservation_confirm_reason CHECK (confirm_reason IN ('NORMAL', 'RISK_DEPOSIT', 'RISK_APPROVAL')),
    CONSTRAINT chk_reservation_approval CHECK (
        (confirm_reason = 'RISK_APPROVAL') = (approval_due_at IS NOT NULL)
    ),
    CONSTRAINT chk_reservation_cancel_reason CHECK (
        (cancel_reason IS NULL OR cancel_reason IN ('CUSTOMER', 'SHOP')) AND
        (status IN ('CANCELLED', 'SAME_DAY_CANCELLED')) = (cancel_reason IS NOT NULL)
    ),
    CONSTRAINT chk_reservation_shop_cancel CHECK (
        NOT (cancel_reason = 'SHOP' AND status = 'SAME_DAY_CANCELLED')
    )
);

-- 핵심: 같은 직원의 유효 예약은 시간 구간이 겹칠 수 없다 (PRD 4장, 6.1)
ALTER TABLE reservation ADD CONSTRAINT no_overlap
    EXCLUDE USING gist (
        staff_id WITH =,
        tstzrange(start_at, occupied_until, '[)') WITH &&
    ) WHERE (status IN ('PENDING_DEPOSIT', 'PENDING_APPROVAL', 'CONFIRMED'));

CREATE INDEX ix_reservation_shop_start    ON reservation (shop_id, start_at);
CREATE INDEX ix_reservation_staff_start   ON reservation (staff_id, start_at);
CREATE INDEX ix_reservation_customer_active ON reservation (customer_id, start_at)
    WHERE status IN ('PENDING_DEPOSIT', 'PENDING_APPROVAL', 'CONFIRMED');
CREATE INDEX ix_reservation_deposit_due   ON reservation (deposit_due_at)  WHERE status = 'PENDING_DEPOSIT';
CREATE INDEX ix_reservation_approval_due  ON reservation (approval_due_at) WHERE status = 'PENDING_APPROVAL';

COMMENT ON TABLE  reservation IS '예약. 온라인·전화·방문 예약이 모두 기록되는 매장의 단일 장부. 유효 상태(입금 대기·승인 대기·확정)인 동안 직원의 시간을 점유하며, 겹침은 no_overlap 배제 제약이 최종 차단 (PRD 1장 핵심 원인, 4장)';
COMMENT ON COLUMN reservation.id IS '예약 ID (PK)';
COMMENT ON COLUMN reservation.shop_id IS '매장 ID (FK → shop). 직원·시술·손님 복합 FK의 매장 일치 기준';
COMMENT ON COLUMN reservation.staff_id IS '담당 직원 ID (FK → staff, 같은 매장). 예약 변경 시 바뀔 수 있음';
COMMENT ON COLUMN reservation.service_id IS '시술 ID (FK → service, 같은 매장). 변경 불가 — 시술을 바꾸려면 취소 후 재예약 (PRD 5장)';
COMMENT ON COLUMN reservation.customer_id IS '손님 ID (FK → customer, 같은 매장)';
COMMENT ON COLUMN reservation.start_at IS '예약 시작 시각. 이 시각이 지나면 손님 취소 불가, 노쇼 처리 가능';
COMMENT ON COLUMN reservation.end_at IS '시술 종료 시각 (= start_at + service.duration_min)';
COMMENT ON COLUMN reservation.occupied_until IS '직원 시간 점유 종료 시각 (= end_at + service.buffer_min). no_overlap 겹침 판정 구간 [start_at, occupied_until)';
COMMENT ON COLUMN reservation.status IS '예약 상태. 유효: PENDING_DEPOSIT(입금 대기)·PENDING_APPROVAL(승인 대기)·CONFIRMED(확정) / 종료: CANCELLED(취소)·SAME_DAY_CANCELLED(당일취소)·NO_SHOW(노쇼)·COMPLETED(방문 완료)·EXPIRED(기한 만료)·REJECTED(승인 거절) (PRD 4장 상태 다이어그램)';
COMMENT ON COLUMN reservation.source IS '유입 경로. ONLINE=손님 웹 예약, PHONE=사장님 전화 예약 등록, WALK_IN=사장님 방문 예약 등록 (7장 지표 ③ 온라인 비중)';
COMMENT ON COLUMN reservation.deposit_amount IS '이 예약의 예약금(원). 생성 시점의 시술 예약금 또는 노쇼 기준 예약금(risk_deposit_amount)을 고정 저장. 0이면 예약금 없음';
COMMENT ON COLUMN reservation.deposit_status IS '예약금 상태. NOT_REQUIRED=예약금 없음, WAITING=입금 대기, PAID=사장님 입금 확인 완료';
COMMENT ON COLUMN reservation.deposit_due_at IS '입금 기한. 생성 시각 + deposit_wait_hours 와 시작 - 최소 리드타임 중 이른 시각. 지나면 스케줄러가 EXPIRED 처리 [보완 S4]';
COMMENT ON COLUMN reservation.confirm_reason IS '확정 조건 사유. NORMAL=일반, RISK_DEPOSIT=노쇼 기준으로 예약금 필수, RISK_APPROVAL=노쇼 기준으로 승인 필요 (6.3 효과 검증 데이터)';
COMMENT ON COLUMN reservation.approval_due_at IS '승인 기한. RISK_APPROVAL일 때만 값이 있음. min(생성 + approval_wait_hours, 시작 - 최소 리드타임). 지나면 EXPIRED';
COMMENT ON COLUMN reservation.cancel_cutoff_at IS '취소 기준 시각. 이 시각 전 취소는 CANCELLED, 이후~시작 전 취소는 SAME_DAY_CANCELLED. 예약 생성 시 매장 설정으로 계산해 고정, 예약 변경 시에만 재계산 (PRD 1장)';
COMMENT ON COLUMN reservation.change_cutoff_at IS '변경 마감 시각. 이 시각 전까지 손님이 횟수 제한 없이 시간·직원 변경 가능. 생성 시 계산해 고정, 변경 시 재계산 (PRD 5장 14번)';
COMMENT ON COLUMN reservation.cancel_reason IS '취소 이유. CUSTOMER=손님 요청(손님 직접 또는 사장님 대리 처리), SHOP=매장 사정(항상 CANCELLED). 취소 상태일 때만 값이 있음 (PRD 5장 8번)';
COMMENT ON COLUMN reservation.access_token_hash IS '예약 접근 토큰의 SHA-256 해시(16진수 64자). 토큰 원문은 손님이 /r/{토큰} 링크로 조회·취소·변경하는 권한 자체(무작위 256비트, base64url)이며 DB에는 저장하지 않음. 요청으로 들어온 토큰을 해시해 이 컬럼으로 예약을 찾는다 (유니크) [보완 S15]';
COMMENT ON COLUMN reservation.access_token_enc IS '예약 접근 토큰의 AES-256-GCM 암호문 "{키버전}:{base64url(IV‖암호문‖태그)}". 리마인드·변경 알림이나 링크 리다이렉트에서 /r/{토큰} 링크를 다시 만들 때만 복호화. 키는 DB 밖에 보관 [보완 S15]';
COMMENT ON COLUMN reservation.created_at IS '예약 생성 시각. start_at과의 간격이 리드타임 분석 데이터 (PRD 6.3)';
COMMENT ON COLUMN reservation.updated_at IS '마지막 수정 시각';

COMMENT ON CONSTRAINT no_overlap ON reservation IS '같은 직원의 유효 예약(입금 대기·승인 대기·확정) 시간 구간 겹침 금지. 위반 시 SQLState 23P01 → API 409 SLOT_TAKEN (PRD 6.1)';


-- =============================================================================
-- 11. reservation_event — 예약 상태 변경 이력
-- =============================================================================
CREATE TABLE reservation_event (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    reservation_id  bigint       NOT NULL REFERENCES reservation (id),
    from_status     varchar(20),
    to_status       varchar(20)  NOT NULL,
    actor           varchar(10)  NOT NULL,
    reason          varchar(500),
    created_at      timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT chk_reservation_event_actor CHECK (actor IN ('CUSTOMER', 'OWNER', 'SYSTEM'))
);

CREATE INDEX ix_reservation_event_reservation ON reservation_event (reservation_id, created_at);

COMMENT ON TABLE  reservation_event IS '예약 상태 변경 이력. 모든 상태 전이마다 한 행씩 남긴다 (노쇼 대책 효과 검증용, PRD 6.3). 시간·직원 변경은 상태 변경이 아니므로 기록하지 않음 (PRD 5장 14·15번)';
COMMENT ON COLUMN reservation_event.id IS '이력 ID (PK)';
COMMENT ON COLUMN reservation_event.reservation_id IS '예약 ID (FK → reservation)';
COMMENT ON COLUMN reservation_event.from_status IS '변경 전 상태. 예약 생성 이력이면 NULL';
COMMENT ON COLUMN reservation_event.to_status IS '변경 후 상태';
COMMENT ON COLUMN reservation_event.actor IS '변경 주체. CUSTOMER=손님(링크), OWNER=사장님·직원(사장님 계정), SYSTEM=스케줄러(기한 만료 등). 당일취소 횟수는 CUSTOMER만 집계';
COMMENT ON COLUMN reservation_event.reason IS '사유 메모 (취소 사유, 거절 사유 등, 선택)';
COMMENT ON COLUMN reservation_event.created_at IS '변경 시각';


-- =============================================================================
-- 12. notification_log — 알림 발송 대기열·이력 (트랜잭셔널 아웃박스)
-- =============================================================================
CREATE TABLE notification_log (
    id               bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    reservation_id   bigint       NOT NULL REFERENCES reservation (id),
    type             varchar(20)  NOT NULL,
    recipient_type   varchar(10)  NOT NULL,
    recipient_phone  varchar(20)  NOT NULL,
    channel          varchar(10),
    status           varchar(10)  NOT NULL DEFAULT 'PENDING',
    payload          jsonb        NOT NULL DEFAULT '{}'::jsonb,
    attempt_count    integer      NOT NULL DEFAULT 0,
    next_attempt_at  timestamptz  NOT NULL DEFAULT now(),
    dedupe_key       varchar(100),
    link_token_hash  char(64),
    link_token_enc   varchar(200),
    last_error       varchar(500),
    sent_at          timestamptz,
    clicked_at       timestamptz,
    created_at       timestamptz  NOT NULL DEFAULT now(),

    CONSTRAINT uq_notification_log_dedupe UNIQUE (dedupe_key),
    CONSTRAINT uq_notification_log_link_token_hash UNIQUE (link_token_hash),
    CONSTRAINT chk_notification_log_link_token CHECK (
        (link_token_hash IS NULL) = (link_token_enc IS NULL) AND
        (link_token_hash IS NULL OR link_token_hash ~ '^[0-9a-f]{64}$') AND
        (recipient_type <> 'CUSTOMER' OR link_token_hash IS NOT NULL)
    ),
    CONSTRAINT chk_notification_log_type CHECK (type IN (
        'CONFIRM', 'REMIND', 'CANCEL', 'APPROVAL_REQUEST', 'APPROVED', 'REJECTED', 'CHANGE', 'EXPIRED'
    )),
    CONSTRAINT chk_notification_log_recipient CHECK (recipient_type IN ('CUSTOMER', 'OWNER')),
    CONSTRAINT chk_notification_log_channel CHECK (channel IS NULL OR channel IN ('ALIMTALK', 'SMS')),
    CONSTRAINT chk_notification_log_status CHECK (status IN ('PENDING', 'SENT', 'FAILED', 'SKIPPED')),
    CONSTRAINT chk_notification_log_attempt CHECK (attempt_count >= 0)
);

CREATE INDEX ix_notification_log_pending     ON notification_log (next_attempt_at) WHERE status = 'PENDING';
CREATE INDEX ix_notification_log_reservation ON notification_log (reservation_id);

COMMENT ON TABLE  notification_log IS '알림 발송 대기열이자 발송 이력. 예약 처리와 같은 트랜잭션에서 PENDING으로 쌓고, 워커가 알림톡(실패 시 SMS)으로 발송 (PRD 10장 아웃박스). 리마인드 도달·클릭 데이터로 노쇼 대책 효과를 검증 (PRD 6.3)';
COMMENT ON COLUMN notification_log.id IS '알림 ID (PK). 순차 번호라 추측 가능하므로 외부 링크에 노출하지 않음 (링크는 링크 토큰 사용)';
COMMENT ON COLUMN notification_log.reservation_id IS '관련 예약 ID (FK → reservation)';
COMMENT ON COLUMN notification_log.type IS '알림 유형. CONFIRM=예약 확정·입금/승인 대기 안내, REMIND=리마인드, CANCEL=취소, APPROVAL_REQUEST=사장님 승인 요청, APPROVED=승인, REJECTED=거절, CHANGE=예약 변경(사장님 통지) [보완], EXPIRED=기한 만료 [보완]';
COMMENT ON COLUMN notification_log.recipient_type IS '수신자 구분. CUSTOMER=손님, OWNER=사장님 [보완 S5]';
COMMENT ON COLUMN notification_log.recipient_phone IS '수신 휴대폰 번호 (발송 시점 기준 스냅샷) [보완 S5]';
COMMENT ON COLUMN notification_log.channel IS '실제 발송 채널. ALIMTALK=카카오 알림톡, SMS=문자(알림톡 실패 시 대체). 발송 전에는 NULL';
COMMENT ON COLUMN notification_log.status IS '발송 상태. PENDING=발송 대기, SENT=발송 완료, FAILED=재시도 후 최종 실패, SKIPPED=발송 직전 예약 취소·시간 변경 등으로 보내지 않음';
COMMENT ON COLUMN notification_log.payload IS '템플릿 변수 (매장명, 일시, 취소 기준 안내 등). 링크·토큰 원문은 넣지 않고 발송 시점에 link_token_enc로 만든다 [보완 S5]';
COMMENT ON COLUMN notification_log.attempt_count IS '발송 시도 횟수 (최대 3회 재시도) [보완 S5]';
COMMENT ON COLUMN notification_log.next_attempt_at IS '다음 발송 시도 가능 시각. 워커는 이 시각이 지난 PENDING만 가져감 (재시도 백오프) [보완 S5]';
COMMENT ON COLUMN notification_log.dedupe_key IS '중복 발송 방지 키 (예: REMIND:D1:{예약ID}:{시작시각}). 리마인드가 두 번 생성되지 않게 유니크 [보완 S5]';
COMMENT ON COLUMN notification_log.link_token_hash IS '링크 클릭 추적 토큰의 SHA-256 해시(16진수 64자). 토큰 원문(무작위 128비트, base64url 22자)은 메시지 링크 /api/l/{토큰} 의 경로값이며 DB에 저장하지 않음. 클릭 시 해시로 이 알림을 찾아 clicked_at 기록 후 예약 토큰을 복호화해 /r/{예약 토큰} 으로 리다이렉트. 손님 알림은 필수, 사장님 알림은 NULL (유니크) [보완 S10·S15]';
COMMENT ON COLUMN notification_log.link_token_enc IS '링크 클릭 추적 토큰의 AES-256-GCM 암호문. 워커가 발송(재시도 포함) 직전에 복호화해 메시지 링크를 만든다. payload에는 링크·토큰 원문을 넣지 않음 [보완 S15]';
COMMENT ON COLUMN notification_log.last_error IS '마지막 발송 실패 사유 (대행사 응답 코드 등)';
COMMENT ON COLUMN notification_log.sent_at IS '발송 완료 시각';
COMMENT ON COLUMN notification_log.clicked_at IS '메시지 속 링크 최초 클릭 시각. 리마인드 클릭 vs 미클릭 노쇼율 비교 데이터 (PRD 6.3)';
COMMENT ON COLUMN notification_log.created_at IS '대기열 등록 시각';


-- =============================================================================
-- 13. idempotency_key — 예약 생성 멱등 키 [보완 S6]
-- =============================================================================
CREATE TABLE idempotency_key (
    shop_id          bigint       NOT NULL REFERENCES shop (id),
    idem_key         varchar(100) NOT NULL,
    request_hash     varchar(64)  NOT NULL,
    reservation_id   bigint       REFERENCES reservation (id),
    created_at       timestamptz  NOT NULL DEFAULT now(),

    PRIMARY KEY (shop_id, idem_key)
);

CREATE INDEX ix_idempotency_key_created ON idempotency_key (created_at);

COMMENT ON TABLE  idempotency_key IS '예약 생성 API의 Idempotency-Key 기록. 버튼 중복 클릭·네트워크 재시도로 같은 요청이 여러 번 와도 예약은 하나만 만들고 같은 예약으로 응답한다. 응답 본문에는 예약 접근 토큰이 들어가므로 응답을 저장하지 않고 reservation_id로 다시 만든다. 24시간 보관 후 삭제 (PRD 5장 3번) [보완 S6·S15]';
COMMENT ON COLUMN idempotency_key.shop_id IS '매장 ID (FK → shop). 키의 유효 범위';
COMMENT ON COLUMN idempotency_key.idem_key IS '클라이언트가 보낸 Idempotency-Key 헤더 값 (예약어 key 회피를 위해 이름 변경)';
COMMENT ON COLUMN idempotency_key.request_hash IS '요청 본문 해시(SHA-256). 같은 키로 다른 내용이 오면 거부';
COMMENT ON COLUMN idempotency_key.reservation_id IS '첫 처리에서 만든 예약 ID (FK → reservation). 키 행은 예약 생성과 같은 트랜잭션에서 만들고 커밋 직전에 이 값을 채우므로, 커밋된 행에는 항상 값이 있다. 재요청 시 이 예약으로 응답을 다시 만든다(토큰은 access_token_enc 복호화)';
COMMENT ON COLUMN idempotency_key.created_at IS '최초 요청 시각 (24시간 후 정리 대상)';


-- =============================================================================
-- 14. phone_verification — 휴대폰 인증번호 [보완 S7]
-- =============================================================================
CREATE TABLE phone_verification (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    shop_id         bigint      NOT NULL REFERENCES shop (id),
    phone           varchar(20) NOT NULL,
    code_hash       varchar(100) NOT NULL,
    expires_at      timestamptz NOT NULL,
    attempt_count   integer     NOT NULL DEFAULT 0,
    verified_at     timestamptz,
    request_ip      varchar(45),
    created_at      timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT chk_phone_verification_phone CHECK (phone ~ '^[0-9]{9,11}$'),
    CONSTRAINT chk_phone_verification_attempt CHECK (attempt_count >= 0)
);

CREATE INDEX ix_phone_verification_lookup ON phone_verification (shop_id, phone, created_at DESC);
CREATE INDEX ix_phone_verification_ip     ON phone_verification (request_ip, created_at);

COMMENT ON TABLE  phone_verification IS '손님 휴대폰 인증번호 발송·확인 기록. 회원가입 없이 인증된 번호로 손님을 식별하고 노쇼 이력을 쌓기 위한 장치. 발송 횟수 제한(번호당·IP당)의 근거 데이터 (PRD 11장) [보완 S7]';
COMMENT ON COLUMN phone_verification.id IS '인증 요청 ID (PK)';
COMMENT ON COLUMN phone_verification.shop_id IS '인증을 요청한 매장 ID (FK → shop). 발급 토큰은 이 매장 예약에만 유효';
COMMENT ON COLUMN phone_verification.phone IS '인증 대상 휴대폰 번호 (숫자만)';
COMMENT ON COLUMN phone_verification.code_hash IS '인증번호(6자리) 해시. 원문은 저장하지 않음';
COMMENT ON COLUMN phone_verification.expires_at IS '인증번호 만료 시각 (발송 후 3분)';
COMMENT ON COLUMN phone_verification.attempt_count IS '확인 실패 횟수. 5회 틀리면 해당 번호 10분 잠금';
COMMENT ON COLUMN phone_verification.verified_at IS '인증 성공 시각. 성공 시 10분짜리 서명 토큰 발급';
COMMENT ON COLUMN phone_verification.request_ip IS '발송 요청 IP (IP당 시간당 20회 제한 판정용)';
COMMENT ON COLUMN phone_verification.created_at IS '발송 요청 시각 (번호당 시간당 5회 제한 판정용)';


-- =============================================================================
-- 15. 프레임워크 테이블 (M1-4)
-- =============================================================================

-- 15-1. Spring Session JDBC — 사장님 로그인 세션 (Spring Session 표준 스키마)
CREATE TABLE spring_session (
    primary_id              char(36)     NOT NULL,
    session_id              char(36)     NOT NULL,
    creation_time           bigint       NOT NULL,
    last_access_time        bigint       NOT NULL,
    max_inactive_interval   integer      NOT NULL,
    expiry_time             bigint       NOT NULL,
    principal_name          varchar(100),
    CONSTRAINT spring_session_pk PRIMARY KEY (primary_id)
);
CREATE UNIQUE INDEX spring_session_ix1 ON spring_session (session_id);
CREATE INDEX spring_session_ix2 ON spring_session (expiry_time);
CREATE INDEX spring_session_ix3 ON spring_session (principal_name);

CREATE TABLE spring_session_attributes (
    session_primary_id  char(36)     NOT NULL,
    attribute_name      varchar(200) NOT NULL,
    attribute_bytes     bytea        NOT NULL,
    CONSTRAINT spring_session_attributes_pk PRIMARY KEY (session_primary_id, attribute_name),
    CONSTRAINT spring_session_attributes_fk FOREIGN KEY (session_primary_id)
        REFERENCES spring_session (primary_id) ON DELETE CASCADE
);

COMMENT ON TABLE  spring_session IS '사장님 로그인 세션 (Spring Session JDBC 표준). 세션을 DB에 두어 서버 재시작·증설에도 유지하고, 행 삭제로 즉시 강제 로그아웃 (PRD 9장 인증)';
COMMENT ON COLUMN spring_session.primary_id IS '내부 기본 키';
COMMENT ON COLUMN spring_session.session_id IS '세션 ID (쿠키 값과 대응)';
COMMENT ON COLUMN spring_session.creation_time IS '세션 생성 시각 (epoch 밀리초)';
COMMENT ON COLUMN spring_session.last_access_time IS '마지막 접근 시각 (epoch 밀리초)';
COMMENT ON COLUMN spring_session.max_inactive_interval IS '유휴 만료 시간(초)';
COMMENT ON COLUMN spring_session.expiry_time IS '만료 시각 (epoch 밀리초). 만료 세션 정리 기준';
COMMENT ON COLUMN spring_session.principal_name IS '로그인한 사장님 식별자(이메일). 비밀번호 변경 시 이 값으로 모든 세션 삭제';

COMMENT ON TABLE  spring_session_attributes IS '세션 속성 (Spring Session JDBC 표준)';
COMMENT ON COLUMN spring_session_attributes.session_primary_id IS '세션 내부 기본 키 (FK → spring_session)';
COMMENT ON COLUMN spring_session_attributes.attribute_name IS '속성 이름 (예: Spring Security 컨텍스트)';
COMMENT ON COLUMN spring_session_attributes.attribute_bytes IS '직렬화된 속성 값';

-- 15-2. ShedLock — 스케줄러 중복 실행 방지
CREATE TABLE shedlock (
    name        varchar(64)  NOT NULL PRIMARY KEY,
    lock_until  timestamptz  NOT NULL,
    locked_at   timestamptz  NOT NULL,
    locked_by   varchar(255) NOT NULL
);

COMMENT ON TABLE  shedlock IS '스케줄러 잠금 (ShedLock 표준). 서버가 여러 대여도 리마인드·기한 만료·정리 작업이 한 번만 실행되게 함 (PRD 9장)';
COMMENT ON COLUMN shedlock.name IS '스케줄러 작업 이름 (PK)';
COMMENT ON COLUMN shedlock.lock_until IS '잠금 유지 시각. 이 시각 전에는 다른 서버가 같은 작업을 실행하지 않음';
COMMENT ON COLUMN shedlock.locked_at IS '잠금 획득 시각';
COMMENT ON COLUMN shedlock.locked_by IS '잠금을 가진 서버 식별자 (호스트명)';
