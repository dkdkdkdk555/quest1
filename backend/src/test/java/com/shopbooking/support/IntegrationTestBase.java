package com.shopbooking.support;

import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.testcontainers.containers.PostgreSQLContainer;

/**
 * 통합 테스트 베이스. 실제 PostgreSQL 16 컨테이너를 테스트 실행 전체에서 하나만 띄워 공유한다 (PLAN P9, H2 금지).
 *
 * <ul>
 *   <li>Flyway 마이그레이션이 컨테이너 DB에 적용된 상태로 시작한다</li>
 *   <li>현재 시각은 {@link MutableClock}으로 고정된다. 각 테스트 시작 시 기본 시각으로 되돌린다</li>
 *   <li>실제 HTTP 호출이 필요한 테스트(동시성 등)를 위해 임의 포트로 서버를 띄운다</li>
 * </ul>
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
@Import(TestClockConfig.class)
public abstract class IntegrationTestBase {

    // 싱글톤 컨테이너: 테스트 클래스마다 새로 띄우지 않는다. 종료는 Testcontainers(Ryuk)가 처리
    protected static final PostgreSQLContainer<?> POSTGRES = new PostgreSQLContainer<>("postgres:16")
            .withDatabaseName("shopbooking")
            .withUsername("shopbooking")
            .withPassword("shopbooking");

    static {
        POSTGRES.start();
    }

    @DynamicPropertySource
    static void datasourceProperties(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", POSTGRES::getJdbcUrl);
        registry.add("spring.datasource.username", POSTGRES::getUsername);
        registry.add("spring.datasource.password", POSTGRES::getPassword);
    }

    @Autowired
    protected MutableClock clock;

    @BeforeEach
    void resetClock() {
        clock.reset();
    }
}
