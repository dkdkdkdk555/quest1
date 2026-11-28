package com.shopbooking.common.token;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;

import javax.crypto.Cipher;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.stereotype.Component;

/**
 * 토큰 암호화 (AES-256-GCM). 알림 링크를 다시 만들 때만 복호화한다 (PLAN P12·S15).
 *
 * <p>출력 형식: {@code "{키버전}:{base64url(IV 12바이트 ‖ 암호문 ‖ 태그 16바이트)}"} — db_schema.sql {@code *_enc} 컬럼.
 * 호출마다 새 IV를 쓰므로 같은 평문도 매번 다른 암호문이 된다. 키버전을 앞에 붙여 키 교체 후에도 옛 암호문을 복호화한다.
 *
 * <p>활성 키가 없거나 키 길이가 32바이트가 아니면 애플리케이션 기동을 실패시킨다.
 */
@Component
public class TokenCipher {

    private static final String TRANSFORMATION = "AES/GCM/NoPadding";
    private static final int IV_BYTES = 12;
    private static final int TAG_BITS = 128;
    private static final Base64.Encoder ENCODER = Base64.getUrlEncoder().withoutPadding();
    private static final Base64.Decoder DECODER = Base64.getUrlDecoder();

    private final String activeVersion;
    private final Map<String, SecretKey> keys;
    private final SecureRandom random = new SecureRandom();

    public TokenCipher(TokenProperties properties) {
        if (properties.activeVersion() == null || properties.activeVersion().isBlank()) {
            throw new IllegalStateException("app.token.active-version 이 설정되지 않았습니다");
        }
        Map<String, SecretKey> loaded = new HashMap<>();
        properties.keys().forEach((version, base64Key) -> loaded.put(version, toKey(version, base64Key)));
        if (!loaded.containsKey(properties.activeVersion())) {
            throw new IllegalStateException("활성 키 버전 '" + properties.activeVersion() + "' 의 키(app.token.keys)가 없습니다");
        }
        if (loaded.keySet().stream().anyMatch(v -> v.contains(":"))) {
            throw new IllegalStateException("키 버전 이름에 ':' 를 쓸 수 없습니다");
        }
        this.activeVersion = properties.activeVersion();
        this.keys = Map.copyOf(loaded);
    }

    public String encrypt(String plaintext) {
        byte[] iv = new byte[IV_BYTES];
        random.nextBytes(iv);
        try {
            Cipher cipher = Cipher.getInstance(TRANSFORMATION);
            cipher.init(Cipher.ENCRYPT_MODE, keys.get(activeVersion), new GCMParameterSpec(TAG_BITS, iv));
            byte[] sealed = cipher.doFinal(plaintext.getBytes(StandardCharsets.UTF_8));
            byte[] out = ByteBuffer.allocate(iv.length + sealed.length).put(iv).put(sealed).array();
            return activeVersion + ":" + ENCODER.encodeToString(out);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("토큰 암호화에 실패했습니다", e);
        }
    }

    public String decrypt(String encrypted) {
        int sep = encrypted.indexOf(':');
        if (sep <= 0) {
            throw new IllegalArgumentException("암호문 형식이 올바르지 않습니다");
        }
        SecretKey key = keys.get(encrypted.substring(0, sep));
        if (key == null) {
            throw new IllegalArgumentException("알 수 없는 키 버전입니다");
        }
        byte[] in = DECODER.decode(encrypted.substring(sep + 1));
        if (in.length <= IV_BYTES) {
            throw new IllegalArgumentException("암호문 길이가 올바르지 않습니다");
        }
        try {
            Cipher cipher = Cipher.getInstance(TRANSFORMATION);
            cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(TAG_BITS, in, 0, IV_BYTES));
            byte[] plain = cipher.doFinal(in, IV_BYTES, in.length - IV_BYTES);
            return new String(plain, StandardCharsets.UTF_8);
        } catch (GeneralSecurityException e) {
            // 키가 다르거나 암호문이 변조됨 (GCM 태그 검증 실패)
            throw new IllegalArgumentException("토큰 복호화에 실패했습니다", e);
        }
    }

    private static SecretKey toKey(String version, String base64Key) {
        byte[] raw;
        try {
            raw = Base64.getDecoder().decode(base64Key);
        } catch (IllegalArgumentException e) {
            throw new IllegalStateException("키 버전 '" + version + "' 의 값이 base64가 아닙니다", e);
        }
        if (raw.length != 32) {
            throw new IllegalStateException("키 버전 '" + version + "' 는 32바이트(AES-256)여야 합니다: " + raw.length + "바이트");
        }
        return new SecretKeySpec(raw, "AES");
    }
}
