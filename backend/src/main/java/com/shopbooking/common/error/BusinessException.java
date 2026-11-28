package com.shopbooking.common.error;

/**
 * 비즈니스 규칙 위반. 서비스는 이 예외를 던지기만 하고, 응답은 {@link GlobalExceptionHandler}가 만든다 (PLAN P6).
 */
public class BusinessException extends RuntimeException {

    private final ErrorCode errorCode;
    private final transient Object details;

    public BusinessException(ErrorCode errorCode) {
        this(errorCode, null, null);
    }

    public BusinessException(ErrorCode errorCode, String message) {
        this(errorCode, message, null);
    }

    public BusinessException(ErrorCode errorCode, String message, Object details) {
        super(message != null ? message : errorCode.defaultMessage());
        this.errorCode = errorCode;
        this.details = details;
    }

    public ErrorCode getErrorCode() {
        return errorCode;
    }

    public Object getDetails() {
        return details;
    }

    /** 기본 메시지가 아닌 별도 메시지를 줬을 때만 그 메시지를 응답에 쓴다. */
    String responseMessage() {
        return getMessage();
    }
}
