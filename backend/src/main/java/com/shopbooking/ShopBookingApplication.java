package com.shopbooking;

import java.util.TimeZone;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

/**
 * 소규모 매장 예약 서비스 백엔드 (모듈형 모놀리스, PRD 10장).
 */
// 기본 인메모리 사용자(임시 비밀번호)는 쓰지 않는다. 사장님 계정 인증은 M2에서 구현
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@ConfigurationPropertiesScan
public class ShopBookingApplication {

    public static void main(String[] args) {
        // 서버는 UTC로 동작하고, 영업시간·마감 계산과 표시는 shop.timezone으로 한다 (PLAN P7)
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
        SpringApplication.run(ShopBookingApplication.class, args);
    }
}
