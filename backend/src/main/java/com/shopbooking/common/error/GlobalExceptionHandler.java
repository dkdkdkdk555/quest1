package com.shopbooking.common.error;

import java.util.List;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.lang.Nullable;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.AuthenticationException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.context.request.WebRequest;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import org.springframework.web.servlet.mvc.method.annotation.ResponseEntityExceptionHandler;

/**
 * 전역 예외 처리 (PRD 10장 오류 처리, PLAN P6). 모든 오류 응답은 이 클래스에서만 만든다.
 *
 * <ol>
 *   <li>{@link BusinessException} → {@link ErrorCode}의 상태·코드</li>
 *   <li>배제 제약 {@code no_overlap} 위반(SQLState 23P01) → 409 SLOT_TAKEN</li>
 *   <li>Spring MVC 표준 예외({@code @Valid} 실패, 잘못된 JSON, 405 등) → {@link #handleExceptionInternal} 재정의로 공통 형식</li>
 *   <li>그 밖의 예외 → 500 INTERNAL_ERROR, 내부 정보는 숨기고 로그에만 남김</li>
 * </ol>
 * 인증·인가 오류는 대부분 Spring Security 필터에서 나므로 {@code common.security}의 핸들러가 같은 형식으로 응답한다.
 */
@ControllerAdvice
public class GlobalExceptionHandler extends ResponseEntityExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    // ① 비즈니스 규칙 위반
    @ExceptionHandler(BusinessException.class)
    public ResponseEntity<ErrorResponse> handleBusiness(BusinessException e) {
        ErrorCode code = e.getErrorCode();
        log.debug("Business exception: {} {}", code, e.getMessage());
        return ResponseEntity.status(code.status())
                .body(ErrorResponse.of(code, e.responseMessage(), e.getDetails()));
    }

    // ② DB 제약 위반: 같은 직원·겹치는 시간 → 409 SLOT_TAKEN (PRD 6.1)
    @ExceptionHandler(DataIntegrityViolationException.class)
    public ResponseEntity<ErrorResponse> handleDataIntegrity(DataIntegrityViolationException e) {
        if (DbConstraintViolations.isExclusionViolation(e, DbConstraintViolations.NO_OVERLAP)) {
            return respond(ErrorCode.SLOT_TAKEN);
        }
        log.error("Unexpected integrity violation", e);
        return respond(ErrorCode.INTERNAL_ERROR);
    }

    // 컨트롤러 안에서 난 인증·인가 예외 (메서드 보안 등)
    @ExceptionHandler(AuthenticationException.class)
    public ResponseEntity<ErrorResponse> handleAuthentication(AuthenticationException e) {
        return respond(ErrorCode.UNAUTHENTICATED);
    }

    @ExceptionHandler(AccessDeniedException.class)
    public ResponseEntity<ErrorResponse> handleAccessDenied(AccessDeniedException e) {
        return respond(ErrorCode.FORBIDDEN);
    }

    // ③ @Valid 요청 본문 검증 실패 → 400 INVALID_INPUT + 필드별 오류
    @Override
    protected ResponseEntity<Object> handleMethodArgumentNotValid(
            MethodArgumentNotValidException ex, HttpHeaders headers, HttpStatusCode status, WebRequest request) {
        List<ErrorResponse.FieldError> details = ex.getBindingResult().getFieldErrors().stream()
                .map(f -> new ErrorResponse.FieldError(f.getField(), f.getDefaultMessage()))
                .toList();
        return ResponseEntity.status(status).headers(headers)
                .body(ErrorResponse.of(ErrorCode.INVALID_INPUT, null, details));
    }

    // ③ 메서드 파라미터 검증 실패(@RequestParam·@PathVariable 제약) → 400 INVALID_INPUT
    @Override
    protected ResponseEntity<Object> handleHandlerMethodValidationException(
            HandlerMethodValidationException ex, HttpHeaders headers, HttpStatusCode status, WebRequest request) {
        List<ErrorResponse.FieldError> details = ex.getParameterValidationResults().stream()
                .flatMap(r -> r.getResolvableErrors().stream()
                        .map(err -> new ErrorResponse.FieldError(
                                r.getMethodParameter().getParameterName(), err.getDefaultMessage())))
                .toList();
        return ResponseEntity.status(status).headers(headers)
                .body(ErrorResponse.of(ErrorCode.INVALID_INPUT, null, details));
    }

    // ③ 그 밖의 Spring MVC 표준 예외 → 기본 ProblemDetail 대신 공통 형식
    @Override
    protected ResponseEntity<Object> handleExceptionInternal(
            Exception ex, @Nullable Object body, HttpHeaders headers, HttpStatusCode statusCode, WebRequest request) {
        if (statusCode.is5xxServerError()) {
            log.error("Spring MVC exception", ex);
        }
        ErrorCode code = ErrorCode.forStandardStatus(statusCode.value());
        return ResponseEntity.status(statusCode).headers(headers).body(ErrorResponse.of(code));
    }

    // ④ 처리하지 못한 모든 예외 → 500, 스택 트레이스·SQL은 응답에 담지 않음
    @ExceptionHandler(Exception.class)
    public ResponseEntity<ErrorResponse> handleUnexpected(Exception e) {
        log.error("Unhandled exception", e);
        return respond(ErrorCode.INTERNAL_ERROR);
    }

    private static ResponseEntity<ErrorResponse> respond(ErrorCode code) {
        return ResponseEntity.status(code.status()).body(ErrorResponse.of(code));
    }
}
