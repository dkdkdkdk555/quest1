package com.shopbooking.common.error;

import org.springframework.http.HttpStatus;

/**
 * API 오류 코드 (PRD 5장 API 표, 10장 오류 처리). 응답 형식은 {@link ErrorResponse}.
 * 새 오류 코드는 반드시 여기에 추가하고 PRD 5장·10장 표와 맞춘다 (PLAN 6장 완료 기준 4).
 */
public enum ErrorCode {

    // 400
    INVALID_INPUT(HttpStatus.BAD_REQUEST, "요청 값이 올바르지 않습니다."),
    INVALID_DATE(HttpStatus.BAD_REQUEST, "날짜가 올바르지 않습니다."),

    // 401
    UNAUTHENTICATED(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다."),
    PHONE_NOT_VERIFIED(HttpStatus.UNAUTHORIZED, "휴대폰 인증이 필요합니다."),

    // 403
    FORBIDDEN(HttpStatus.FORBIDDEN, "접근 권한이 없습니다."),

    // 404
    NOT_FOUND(HttpStatus.NOT_FOUND, "요청한 대상을 찾을 수 없습니다."),
    SHOP_NOT_FOUND(HttpStatus.NOT_FOUND, "매장을 찾을 수 없습니다."),
    RESERVATION_NOT_FOUND(HttpStatus.NOT_FOUND, "예약을 찾을 수 없습니다."),

    // 405, 415 (Spring MVC 표준 예외용)
    METHOD_NOT_ALLOWED(HttpStatus.METHOD_NOT_ALLOWED, "지원하지 않는 요청 방식입니다."),
    UNSUPPORTED_MEDIA_TYPE(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "지원하지 않는 요청 형식입니다."),

    // 409
    SLOT_TAKEN(HttpStatus.CONFLICT, "방금 다른 예약이 들어온 시간입니다. 다른 시간을 선택해 주세요."),
    RESERVATION_LIMIT_EXCEEDED(HttpStatus.CONFLICT, "예약 가능한 개수를 넘었습니다. 기존 예약을 확인해 주세요."),
    ALREADY_CLOSED(HttpStatus.CONFLICT, "예약 시작 시각이 지나 취소할 수 없습니다."),
    CHANGE_CLOSED(HttpStatus.CONFLICT, "변경 가능 시간이 지났습니다. 취소만 할 수 있습니다."),
    NOT_CHANGEABLE(HttpStatus.CONFLICT, "변경할 수 없는 예약입니다."),
    INVALID_TRANSITION(HttpStatus.CONFLICT, "현재 예약 상태에서는 처리할 수 없습니다."),
    CONFLICTS_WITH_RESERVATIONS(HttpStatus.CONFLICT, "기존 예약과 충돌합니다."),

    // 422
    OUTSIDE_HOURS(HttpStatus.UNPROCESSABLE_ENTITY, "예약할 수 없는 시간입니다."),
    OUTSIDE_BOOKING_WINDOW(HttpStatus.UNPROCESSABLE_ENTITY, "예약 가능 기간이 아닙니다."),
    INVALID_POLICY(HttpStatus.UNPROCESSABLE_ENTITY, "예약 정책 값이 올바르지 않습니다."),
    VERIFICATION_FAILED(HttpStatus.UNPROCESSABLE_ENTITY, "인증번호가 올바르지 않거나 만료되었습니다."),

    // 429
    VERIFICATION_RATE_LIMITED(HttpStatus.TOO_MANY_REQUESTS, "인증 요청이 너무 많습니다. 잠시 후 다시 시도해 주세요."),

    // 500
    INTERNAL_ERROR(HttpStatus.INTERNAL_SERVER_ERROR, "일시적인 오류가 발생했습니다. 잠시 후 다시 시도해 주세요.");

    private final HttpStatus status;
    private final String defaultMessage;

    ErrorCode(HttpStatus status, String defaultMessage) {
        this.status = status;
        this.defaultMessage = defaultMessage;
    }

    public HttpStatus status() {
        return status;
    }

    public String defaultMessage() {
        return defaultMessage;
    }

    /** Spring MVC 표준 예외의 HTTP 상태를 대표 오류 코드로 바꾼다. 상태 코드 자체는 원래 값을 유지한다. */
    public static ErrorCode forStandardStatus(int status) {
        return switch (status) {
            case 400 -> INVALID_INPUT;
            case 401 -> UNAUTHENTICATED;
            case 403 -> FORBIDDEN;
            case 404 -> NOT_FOUND;
            case 405 -> METHOD_NOT_ALLOWED;
            case 415 -> UNSUPPORTED_MEDIA_TYPE;
            default -> status >= 500 ? INTERNAL_ERROR : INVALID_INPUT;
        };
    }
}
