package com.shopbooking.common.error;

import java.sql.SQLException;

import org.postgresql.util.PSQLException;
import org.postgresql.util.ServerErrorMessage;

/**
 * DB 제약 위반 예외 판별. 예외 원인 체인에서 PostgreSQL 오류를 찾아 SQLState와 제약 이름을 확인한다.
 */
public final class DbConstraintViolations {

    /** 배제 제약 위반 (EXCLUDE USING gist) */
    public static final String EXCLUSION_VIOLATION = "23P01";
    /** 같은 직원의 유효 예약 시간 겹침 금지 제약 (db_schema.sql, PRD 6.1) */
    public static final String NO_OVERLAP = "no_overlap";

    private DbConstraintViolations() {
    }

    public static boolean isExclusionViolation(Throwable ex, String constraintName) {
        for (Throwable t = ex; t != null; t = t.getCause()) {
            if (t instanceof PSQLException psql) {
                ServerErrorMessage server = psql.getServerErrorMessage();
                return EXCLUSION_VIOLATION.equals(psql.getSQLState())
                        && server != null
                        && constraintName.equals(server.getConstraint());
            }
            if (t instanceof SQLException sql && sql.getNextException() instanceof PSQLException next) {
                return isExclusionViolation(next, constraintName);
            }
        }
        return false;
    }
}
