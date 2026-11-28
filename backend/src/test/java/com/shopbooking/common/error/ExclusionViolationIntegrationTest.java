package com.shopbooking.common.error;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowable;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;

import com.shopbooking.support.IntegrationTestBase;

/**
 * 실제 PostgreSQL 배제 제약 위반이 {@link DbConstraintViolations}로 판별되는지 확인한다.
 * 예약 테이블은 M1에서 생기므로, 같은 형태의 제약을 가진 임시 테이블로 검증한다 (M1-7에서 실제 테이블로 다시 확인).
 */
class ExclusionViolationIntegrationTest extends IntegrationTestBase {

    @Autowired
    JdbcTemplate jdbc;

    @BeforeEach
    void createProbeTable() {
        jdbc.execute("CREATE EXTENSION IF NOT EXISTS btree_gist");
        jdbc.execute("""
                CREATE TABLE m0_overlap_probe (
                    staff_id bigint NOT NULL,
                    start_at timestamptz NOT NULL,
                    occupied_until timestamptz NOT NULL,
                    CONSTRAINT no_overlap EXCLUDE USING gist (
                        staff_id WITH =, tstzrange(start_at, occupied_until, '[)') WITH &&)
                )""");
        insert(1, "2026-12-01T01:00:00Z", "2026-12-01T02:10:00Z");
    }

    @AfterEach
    void dropProbeTable() {
        jdbc.execute("DROP TABLE IF EXISTS m0_overlap_probe");
    }

    @Test
    void 겹치는_구간은_no_overlap_위반으로_판별된다() {
        Throwable thrown = catchThrowable(() -> insert(1, "2026-12-01T02:00:00Z", "2026-12-01T03:00:00Z"));

        assertThat(thrown).isInstanceOf(DataIntegrityViolationException.class);
        assertThat(DbConstraintViolations.isExclusionViolation(thrown, "no_overlap")).isTrue();
        assertThat(DbConstraintViolations.isExclusionViolation(thrown, "other_constraint")).isFalse();
    }

    @Test
    void 반열린_구간_경계와_다른_직원은_허용된다() {
        insert(1, "2026-12-01T02:10:00Z", "2026-12-01T03:00:00Z");   // 끝나는 시각에 시작
        insert(2, "2026-12-01T01:00:00Z", "2026-12-01T02:10:00Z");   // 다른 직원 같은 시간

        assertThat(jdbc.queryForObject("SELECT count(*) FROM m0_overlap_probe", Integer.class)).isEqualTo(3);
    }

    private void insert(long staffId, String start, String until) {
        jdbc.update("INSERT INTO m0_overlap_probe VALUES (?, ?::timestamptz, ?::timestamptz)", staffId, start, until);
    }
}
