package com.shopbooking.common.token;

import java.security.SecureRandom;
import java.util.Base64;

import org.springframework.stereotype.Component;

/**
 * 외부로 나가는 권한 토큰 생성기. 추측할 수 없는 무작위 값을 base64url(패딩 없음)로 만든다.
 */
@Component
public class TokenGenerator {

    /** 예약 접근 토큰: 256비트 → 43자 */
    public static final int ACCESS_TOKEN_BYTES = 32;
    /** 알림 링크 토큰: 128비트 → 22자 (문자 길이를 줄이기 위해 짧게) */
    public static final int LINK_TOKEN_BYTES = 16;

    private static final Base64.Encoder ENCODER = Base64.getUrlEncoder().withoutPadding();

    private final SecureRandom random = new SecureRandom();

    public String newAccessToken() {
        return generate(ACCESS_TOKEN_BYTES);
    }

    public String newLinkToken() {
        return generate(LINK_TOKEN_BYTES);
    }

    String generate(int bytes) {
        byte[] buf = new byte[bytes];
        random.nextBytes(buf);
        return ENCODER.encodeToString(buf);
    }
}
