package com.shopbooking.common.error;

import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * 모든 API 오류의 공통 응답 형식: {@code { "code": "...", "message": "...", "details": ... }} (PRD 5장).
 * {@code details}는 필드별 검증 오류, 충돌 예약 목록처럼 추가 정보가 있을 때만 담는다.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ErrorResponse(String code, String message, Object details) {

    public static ErrorResponse of(ErrorCode code) {
        return new ErrorResponse(code.name(), code.defaultMessage(), null);
    }

    public static ErrorResponse of(ErrorCode code, String message, Object details) {
        return new ErrorResponse(code.name(), message != null ? message : code.defaultMessage(), details);
    }

    /** 검증 실패 시 details 항목 */
    public record FieldError(String field, String reason) {
    }
}
