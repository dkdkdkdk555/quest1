package com.shopbooking.common.token;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;

import org.springframework.stereotype.Component;

/**
 * 토큰 조회용 해시. SHA-256 → 소문자 16진수 64자 (db_schema.sql {@code *_hash} 컬럼 형식).
 * 토큰이 128비트 이상 무작위 값이라 BCrypt 같은 느린 해시는 필요 없다.
 */
@Component
public class TokenHasher {

    public String hash(String token) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(token.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256을 사용할 수 없습니다", e);
        }
    }
}
