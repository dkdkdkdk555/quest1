package com.shopbooking;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Clock;
import java.time.Instant;
import java.util.Map;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.shopbooking.support.IntegrationTestBase;
import com.shopbooking.support.MutableClock;

/** 애플리케이션이 실제 PostgreSQL 16 위에서 뜨고 공통 설정이 적용되는지 확인한다 (M0-5). */
class ApplicationSmokeTest extends IntegrationTestBase {

    @Autowired
    TestRestTemplate rest;

    @Autowired
    JdbcTemplate jdbc;

    @Autowired
    Clock injectedClock;

    @Autowired
    ObjectMapper objectMapper;

    @Test
    void 헬스체크가_UP이다() {
        ResponseEntity<Map<String, Object>> response = getJson("/api/actuator/health");

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(response.getBody()).containsEntry("status", "UP");
    }

    @Test
    void PostgreSQL_16에_연결된다() {
        String version = jdbc.queryForObject("SHOW server_version", String.class);
        assertThat(version).startsWith("16.");
    }

    @Test
    void 주입되는_Clock은_테스트_시계다() {
        assertThat(injectedClock).isInstanceOf(MutableClock.class);
        assertThat(injectedClock.instant()).isEqualTo(MutableClock.DEFAULT_INSTANT);
    }

    @Test
    void Instant는_ISO_8601_문자열로_직렬화된다() throws Exception {
        String json = objectMapper.writeValueAsString(Map.of("at", Instant.parse("2026-12-01T01:00:00Z")));
        assertThat(json).isEqualTo("{\"at\":\"2026-12-01T01:00:00Z\"}");
    }

    @Test
    void 사장님_API는_로그인_없이_401_공통_형식이다() {
        ResponseEntity<Map<String, Object>> response = getJson("/api/owner/me");

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.UNAUTHORIZED);
        assertThat(response.getBody()).containsEntry("code", "UNAUTHENTICATED");
    }

    private ResponseEntity<Map<String, Object>> getJson(String path) {
        return rest.exchange(path, HttpMethod.GET, null, new ParameterizedTypeReference<>() {
        });
    }
}
