package com.nevermiss.config;

import com.nevermiss.common.security.JwtAuthenticationFilter;
import com.nevermiss.common.security.ServiceTokenFilter;
import jakarta.servlet.DispatcherType;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

import java.util.List;

@Configuration
public class SecurityConfig {

    static final String[] OPENAPI_PATHS = {
            "/v3/api-docs",
            "/v3/api-docs/**",
            "/swagger-ui/**",
            "/swagger-ui.html"
    };

    private final JwtAuthenticationFilter jwtAuthenticationFilter;
    private final ServiceTokenFilter serviceTokenFilter;
    private final SecurityBaselineProperties securityBaselineProperties;
    private final Environment environment;

    public SecurityConfig(JwtAuthenticationFilter jwtAuthenticationFilter,
                          ServiceTokenFilter serviceTokenFilter,
                          SecurityBaselineProperties securityBaselineProperties,
                          Environment environment) {
        this.jwtAuthenticationFilter = jwtAuthenticationFilter;
        this.serviceTokenFilter = serviceTokenFilter;
        this.securityBaselineProperties = securityBaselineProperties;
        this.environment = environment;
    }

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
        List<String> actuatorPublicPaths = securityBaselineProperties.resolvedActuatorPublicPaths();
        boolean openApiPublic = securityBaselineProperties.isOpenApiPublicAccess(environment);

        http
                .cors(Customizer.withDefaults())
                .csrf(csrf -> csrf.disable())
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> {
                    auth.requestMatchers(HttpMethod.OPTIONS, "/**").permitAll();
                    auth.requestMatchers("/auth/mobile/login").permitAll();

                    // Actuator：仅放行配置允许的只读探活/元信息端点（默认 health/info），其余敏感端点必须鉴权。
                    if (!actuatorPublicPaths.isEmpty()) {
                        auth.requestMatchers(HttpMethod.GET, actuatorPublicPaths.toArray(String[]::new)).permitAll();
                    }
                    auth.requestMatchers("/actuator/**").authenticated();

                    // OpenAPI / Swagger：默认仅 dev/local profile 公开；生产或默认 profile 需鉴权（并配合 springdoc 关闭）。
                    if (openApiPublic) {
                        auth.requestMatchers(HttpMethod.GET, OPENAPI_PATHS).permitAll();
                    } else {
                        auth.requestMatchers(OPENAPI_PATHS).authenticated();
                    }

                    // /webhooks/inbound/** 仅放行 POST 绕过用户 JWT，业务层执行 Fail-closed HMAC-SHA256 验签与防重放校验。
                    auth.requestMatchers(HttpMethod.POST, "/webhooks/inbound/**").permitAll();
                    // /internal/** 与 /api/admin/** 均由 ServiceTokenFilter 执行 Fail-closed X-Service-Token 校验，
                    // 并授予 ROLE_SERVICE_ADMIN；普通用户 JWT 无法越权访问跨租户死信运维接口。
                    auth.requestMatchers("/internal/**", "/api/admin/**").hasRole("SERVICE_ADMIN");
                    // Spring dispatches async/servlet errors to /error, and SseEmitter completion
                    // triggers an internal ASYNC dispatch after the initial REQUEST was already
                    // authenticated. Permitting ASYNC/ERROR dispatches prevents post-commit
                    // AuthorizationDeniedException log floods without opening initial requests.
                    auth.dispatcherTypeMatchers(DispatcherType.ASYNC, DispatcherType.ERROR).permitAll();
                    auth.requestMatchers("/error").permitAll();
                    auth.anyRequest().authenticated();
                })
                .addFilterBefore(jwtAuthenticationFilter, UsernamePasswordAuthenticationFilter.class)
                .addFilterAfter(serviceTokenFilter, JwtAuthenticationFilter.class)
                .formLogin(form -> form.disable())
                .httpBasic(basic -> basic.disable());

        return http.build();
    }

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }
}
