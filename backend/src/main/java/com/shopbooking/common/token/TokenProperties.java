package com.shopbooking.common.token;

import java.util.Map;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * 예약·링크 토큰 암호화 키 설정 (PLAN P12·S15).
 *
 * @param activeVersion 새로 암호화할 때 쓰는 키 버전 (예: v1)
 * @param keys          키 버전 → base64로 인코딩한 AES-256 키(32바이트). 옛 버전은 복호화용으로 남겨 둔다
 */
@ConfigurationProperties("app.token")
public record TokenProperties(String activeVersion, Map<String, String> keys) {

    public TokenProperties {
        keys = keys == null ? Map.of() : Map.copyOf(keys);
    }
}
