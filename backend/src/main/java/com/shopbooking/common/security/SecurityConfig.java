package com.shopbooking.common.security;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;

/**
 * 보안 설정 골격 (M0). 사장님 로그인(세션)과 SPA용 CSRF는 M2-2에서 붙인다.
 *
 * <ul>
 *   <li>{@code /api/owner/**}: 로그인 필요 (사장님 API)</li>
 *   <li>그 외(손님 API, 헬스체크): 공개. 손님 권한은 휴대폰 인증 토큰·예약 접근 토큰으로 확인</li>
 *   <li>401·403도 공통 오류 형식으로 응답</li>
 * </ul>
 */
@Configuration(proxyBeanMethods = false)
public class SecurityConfig {

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http,
                                                   RestAuthenticationEntryPoint entryPoint,
                                                   RestAccessDeniedHandler accessDeniedHandler) throws Exception {
        http
                // TODO(M2-2): SPA용 CSRF(CookieCsrfTokenRepository) 적용. 그 전까지는 변경 API가 없다
                .csrf(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .requestCache(AbstractHttpConfigurer::disable)
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers("/api/owner/**").authenticated()
                        .anyRequest().permitAll())
                .exceptionHandling(ex -> ex
                        .authenticationEntryPoint(entryPoint)
                        .accessDeniedHandler(accessDeniedHandler));
        return http.build();
    }
}
