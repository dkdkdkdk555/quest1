package com.shopbooking.common.token;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Base64;
import java.util.Map;

import org.junit.jupiter.api.Test;

class TokenUtilsTest {

    private static final String KEY_V1 = Base64.getEncoder().encodeToString(new byte[32]);
    private static final String KEY_V2 = Base64.getEncoder().encodeToString("0123456789abcdef0123456789abcdef".getBytes());

    private final TokenGenerator generator = new TokenGenerator();
    private final TokenHasher hasher = new TokenHasher();

    @Test
    void 생성기는_base64url_무작위_토큰을_만든다() {
        String access = generator.newAccessToken();
        String link = generator.newLinkToken();

        assertThat(access).hasSize(43).matches("^[A-Za-z0-9_-]+$");
        assertThat(link).hasSize(22).matches("^[A-Za-z0-9_-]+$");
        assertThat(generator.newAccessToken()).isNotEqualTo(access);
    }

    @Test
    void 해시는_SHA256_소문자_16진수_64자다() {
        // 표준 테스트 벡터: SHA-256("abc")
        assertThat(hasher.hash("abc"))
                .isEqualTo("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
                .matches("^[0-9a-f]{64}$");
    }

    @Test
    void 암호화_후_복호화하면_원문이_나오고_매번_다른_암호문이다() {
        TokenCipher cipher = new TokenCipher(new TokenProperties("v1", Map.of("v1", KEY_V1)));
        String token = generator.newAccessToken();

        String enc1 = cipher.encrypt(token);
        String enc2 = cipher.encrypt(token);

        assertThat(enc1).startsWith("v1:").isNotEqualTo(enc2).doesNotContain(token);
        assertThat(enc1.length()).isLessThanOrEqualTo(200); // *_enc varchar(200)
        assertThat(cipher.decrypt(enc1)).isEqualTo(token);
        assertThat(cipher.decrypt(enc2)).isEqualTo(token);
    }

    @Test
    void 활성_키를_바꿔도_옛_버전_암호문을_복호화한다() {
        TokenCipher old = new TokenCipher(new TokenProperties("v1", Map.of("v1", KEY_V1)));
        String encByV1 = old.encrypt("hello");

        TokenCipher rotated = new TokenCipher(new TokenProperties("v2", Map.of("v1", KEY_V1, "v2", KEY_V2)));

        assertThat(rotated.encrypt("hello")).startsWith("v2:");
        assertThat(rotated.decrypt(encByV1)).isEqualTo("hello");
    }

    @Test
    void 변조된_암호문은_복호화하지_않는다() {
        TokenCipher cipher = new TokenCipher(new TokenProperties("v1", Map.of("v1", KEY_V1)));
        String enc = cipher.encrypt("hello");
        char last = enc.charAt(enc.length() - 1);
        String tampered = enc.substring(0, enc.length() - 1) + (last == 'A' ? 'B' : 'A');

        assertThatThrownBy(() -> cipher.decrypt(tampered)).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> cipher.decrypt("v9:" + enc.substring(3))).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> cipher.decrypt("no-version")).isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void 키_설정이_잘못되면_기동을_막는다() {
        assertThatThrownBy(() -> new TokenCipher(new TokenProperties(null, Map.of("v1", KEY_V1))))
                .isInstanceOf(IllegalStateException.class);
        assertThatThrownBy(() -> new TokenCipher(new TokenProperties("v2", Map.of("v1", KEY_V1))))
                .isInstanceOf(IllegalStateException.class);
        assertThatThrownBy(() -> new TokenCipher(new TokenProperties("v1", Map.of("v1", "c2hvcnQ="))))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("32바이트");
    }
}
