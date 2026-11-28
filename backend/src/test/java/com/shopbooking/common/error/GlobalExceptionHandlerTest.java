package com.shopbooking.common.error;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;

import org.junit.jupiter.api.Test;
import org.postgresql.util.PSQLException;
import org.postgresql.util.ServerErrorMessage;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import com.shopbooking.common.security.ErrorResponseWriter;
import com.shopbooking.common.security.RestAccessDeniedHandler;
import com.shopbooking.common.security.RestAuthenticationEntryPoint;
import com.shopbooking.common.security.SecurityConfig;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;

/**
 * 전역 예외 처리의 4가지 경로가 모두 공통 오류 형식으로 응답하는지 확인한다 (M0-4, PRD 10장).
 * 실제 PostgreSQL 배제 제약 위반 경로는 {@code ExclusionViolationIntegrationTest}에서 다시 확인한다.
 */
@WebMvcTest
@Import({GlobalExceptionHandlerTest.TestController.class, SecurityConfig.class, ErrorResponseWriter.class,
        RestAuthenticationEntryPoint.class, RestAccessDeniedHandler.class})
class GlobalExceptionHandlerTest {

    @Autowired
    MockMvc mvc;

    @Test
    void 비즈니스_예외는_ErrorCode의_상태와_코드로_응답한다() throws Exception {
        mvc.perform(get("/test/business"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("SLOT_TAKEN"))
                .andExpect(jsonPath("$.message").value(ErrorCode.SLOT_TAKEN.defaultMessage()))
                .andExpect(jsonPath("$.details").doesNotExist());
    }

    @Test
    void 비즈니스_예외의_details는_그대로_담긴다() throws Exception {
        mvc.perform(get("/test/business-details"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("CONFLICTS_WITH_RESERVATIONS"))
                .andExpect(jsonPath("$.details[0]").value(101));
    }

    @Test
    void 배제_제약_no_overlap_위반은_409_SLOT_TAKEN이다() throws Exception {
        mvc.perform(get("/test/exclusion"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("SLOT_TAKEN"));
    }

    @Test
    void 그_밖의_무결성_위반은_500이고_내부_정보를_숨긴다() throws Exception {
        mvc.perform(get("/test/other-integrity"))
                .andExpect(status().isInternalServerError())
                .andExpect(jsonPath("$.code").value("INTERNAL_ERROR"))
                .andExpect(content().string(not(containsString("uq_shop_slug"))));
    }

    @Test
    void Valid_검증_실패는_400_INVALID_INPUT과_필드별_오류다() throws Exception {
        mvc.perform(post("/test/valid").contentType(MediaType.APPLICATION_JSON).content("{\"name\":\"\",\"count\":0}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_INPUT"))
                .andExpect(jsonPath("$.details.length()").value(2))
                .andExpect(jsonPath("$.details[?(@.field == 'name')]").exists())
                .andExpect(jsonPath("$.details[?(@.field == 'count')]").exists());
    }

    @Test
    void 잘못된_JSON은_400_INVALID_INPUT이다() throws Exception {
        mvc.perform(post("/test/valid").contentType(MediaType.APPLICATION_JSON).content("{broken"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("INVALID_INPUT"));
    }

    @Test
    void 지원하지_않는_메서드는_405_공통_형식이다() throws Exception {
        mvc.perform(delete("/test/business"))
                .andExpect(status().isMethodNotAllowed())
                .andExpect(jsonPath("$.code").value("METHOD_NOT_ALLOWED"));
    }

    @Test
    void 없는_경로는_404_NOT_FOUND다() throws Exception {
        mvc.perform(get("/test/nothing-here"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("NOT_FOUND"));
    }

    @Test
    void 처리하지_못한_예외는_500이고_메시지를_노출하지_않는다() throws Exception {
        mvc.perform(get("/test/unexpected"))
                .andExpect(status().isInternalServerError())
                .andExpect(jsonPath("$.code").value("INTERNAL_ERROR"))
                .andExpect(jsonPath("$.message").value(ErrorCode.INTERNAL_ERROR.defaultMessage()))
                .andExpect(content().string(not(containsString("SELECT"))));
    }

    @Test
    void 로그인하지_않은_사장님_API는_401_UNAUTHENTICATED다() throws Exception {
        mvc.perform(get("/api/owner/anything"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
    }

    record SampleRequest(@NotBlank String name, @Min(1) int count) {
    }

    @RestController
    static class TestController {

        @GetMapping("/test/business")
        void business() {
            throw new BusinessException(ErrorCode.SLOT_TAKEN);
        }

        @GetMapping("/test/business-details")
        void businessDetails() {
            throw new BusinessException(ErrorCode.CONFLICTS_WITH_RESERVATIONS, null, List.of(101, 102));
        }

        @GetMapping("/test/exclusion")
        void exclusion() {
            throw new DataIntegrityViolationException("insert failed", psqlException("23P01", "no_overlap"));
        }

        @GetMapping("/test/other-integrity")
        void otherIntegrity() {
            throw new DataIntegrityViolationException("insert failed: uq_shop_slug", psqlException("23505", "uq_shop_slug"));
        }

        @PostMapping("/test/valid")
        void valid(@Valid @RequestBody SampleRequest request) {
        }

        @GetMapping("/test/unexpected")
        void unexpected() {
            throw new IllegalStateException("SELECT * FROM reservation 실패");
        }

        private static PSQLException psqlException(String sqlState, String constraint) {
            return new PSQLException(new ServerErrorMessage(
                    "SERROR\0VERROR\0C" + sqlState + "\0Mviolation\0n" + constraint + "\0"));
        }
    }
}
