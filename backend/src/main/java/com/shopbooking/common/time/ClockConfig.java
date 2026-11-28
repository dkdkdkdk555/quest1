package com.shopbooking.common.time;

import java.time.Clock;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * 현재 시각은 반드시 이 {@link Clock}을 주입받아 얻는다 (PLAN P7).
 * {@code Instant.now()}·{@code LocalDateTime.now()} 직접 호출 금지 — 테스트에서 시각을 고정·이동할 수 없게 된다.
 */
@Configuration(proxyBeanMethods = false)
public class ClockConfig {

    @Bean
    public Clock clock() {
        return Clock.systemUTC();
    }
}
