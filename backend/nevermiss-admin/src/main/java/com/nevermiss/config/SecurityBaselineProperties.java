package com.nevermiss.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * 后端安全基线配置（CORS 白名单、Actuator 公开端点、OpenAPI/Swagger 访问边界）。
 *
 * <p>所有配置均遵循 fail-closed 原则：
 * <ul>
 *   <li>CORS 默认仅放行本地开发回环来源，禁止与 {@code allowCredentials=true} 组合使用通配符 {@code *}；</li>
 *   <li>Actuator 默认仅公开 {@code health}/{@code info} 的 GET 请求，禁止通配或暴露敏感管理端点；</li>
 *   <li>Swagger/OpenAPI 默认仅在 {@code dev}/{@code local} profile 下公开，生产或默认 profile 需鉴权/关闭。</li>
 * </ul>
 */
@Component
@ConfigurationProperties(prefix = "nevermiss.security")
public class SecurityBaselineProperties {

    public static final List<String> DEFAULT_LOCAL_CORS_ORIGINS = List.of(
            "http://localhost:5173",
            "http://127.0.0.1:5173",
            "http://localhost:3000",
            "http://127.0.0.1:3000",
            "http://localhost:8080",
            "http://127.0.0.1:8080"
    );

    public static final List<String> DEFAULT_ACTUATOR_PUBLIC_ENDPOINTS = List.of("health", "info");

    /**
     * 仅允许极少数只读探活/元信息端点在不经业务鉴权的情况下公开；
     * 其余敏感端点（env/beans/heapdump/mappings/configprops/shutdown 等）强制要求鉴权。
     */
    public static final Set<String> SAFE_PUBLIC_ACTUATOR_ENDPOINTS = Set.of("health", "info");

    private static final Set<String> DEV_PROFILES = Set.of("dev", "local");
    private static final Set<String> PROD_PROFILES = Set.of("prod", "production");

    private Cors cors = new Cors();
    private Actuator actuator = new Actuator();
    private OpenApi openapi = new OpenApi();

    public Cors getCors() {
        return cors;
    }

    public void setCors(Cors cors) {
        this.cors = cors != null ? cors : new Cors();
    }

    public Actuator getActuator() {
        return actuator;
    }

    public void setActuator(Actuator actuator) {
        this.actuator = actuator != null ? actuator : new Actuator();
    }

    public OpenApi getOpenapi() {
        return openapi;
    }

    public void setOpenapi(OpenApi openapi) {
        this.openapi = openapi != null ? openapi : new OpenApi();
    }

    /**
     * 解析并校验允许的 CORS Origin 白名单。
     *
     * <p>显式拒绝通配符 {@code *}，避免 {@code allowCredentials=true} 场景下被任意站跨域窃取凭据。
     */
    public List<String> resolvedCorsAllowedOrigins() {
        List<String> raw = cors.getAllowedOrigins();
        if (raw == null) {
            return DEFAULT_LOCAL_CORS_ORIGINS;
        }
        Set<String> normalized = new LinkedHashSet<>();
        for (String item : raw) {
            if (item == null) {
                continue;
            }
            for (String token : item.split(",")) {
                String origin = token.trim();
                if (origin.isEmpty()) {
                    continue;
                }
                if (origin.contains("*")) {
                    throw new IllegalArgumentException(
                            "CORS wildcard origin is forbidden when credentials are enabled: " + origin);
                }
                if (!origin.startsWith("http://") && !origin.startsWith("https://")) {
                    throw new IllegalArgumentException(
                            "CORS allowed origin must start with http:// or https://: " + origin);
                }
                if (origin.endsWith("/")) {
                    origin = origin.substring(0, origin.length() - 1);
                }
                normalized.add(origin);
            }
        }
        return List.copyOf(normalized);
    }

    /**
     * 解析并校验允许匿名访问的 Actuator GET 路径清单。
     */
    public List<String> resolvedActuatorPublicPaths() {
        List<String> raw = actuator.getPublicEndpoints();
        if (raw == null) {
            raw = DEFAULT_ACTUATOR_PUBLIC_ENDPOINTS;
        }
        Set<String> endpoints = new LinkedHashSet<>();
        for (String item : raw) {
            if (item == null) {
                continue;
            }
            for (String token : item.split(",")) {
                String ep = token.trim().toLowerCase(Locale.ROOT);
                if (ep.isEmpty()) {
                    continue;
                }
                if (!SAFE_PUBLIC_ACTUATOR_ENDPOINTS.contains(ep)) {
                    throw new IllegalArgumentException(
                            "Unsupported public actuator endpoint '" + ep
                                    + "': only " + SAFE_PUBLIC_ACTUATOR_ENDPOINTS + " may be exposed without authentication");
                }
                endpoints.add(ep);
            }
        }

        List<String> paths = new ArrayList<>();
        for (String ep : endpoints) {
            paths.add("/actuator/" + ep);
            if ("health".equals(ep)) {
                paths.add("/actuator/health/**");
            }
        }
        return List.copyOf(paths);
    }

    /**
     * 判断 Swagger/OpenAPI 路径是否允许匿名访问。
     *
     * <p>若显式配置了 {@code nevermiss.security.openapi.public-access} 则以配置为准；
     * 否则按当前 Spring active profiles 判定：含 {@code prod}/{@code production} 时关闭，
     * 仅在 {@code dev}/{@code local} 下开启，其余默认关闭（fail-closed）。
     */
    public boolean isOpenApiPublicAccess(Environment environment) {
        if (openapi.getPublicAccess() != null) {
            return openapi.getPublicAccess();
        }
        if (environment == null) {
            return false;
        }
        Set<String> active = new LinkedHashSet<>();
        for (String profile : Arrays.asList(environment.getActiveProfiles())) {
            if (profile != null && !profile.isBlank()) {
                active.add(profile.trim().toLowerCase(Locale.ROOT));
            }
        }
        for (String prodProfile : PROD_PROFILES) {
            if (active.contains(prodProfile)) {
                return false;
            }
        }
        for (String devProfile : DEV_PROFILES) {
            if (active.contains(devProfile)) {
                return true;
            }
        }
        return false;
    }

    public static class Cors {
        private List<String> allowedOrigins = new ArrayList<>(DEFAULT_LOCAL_CORS_ORIGINS);

        public List<String> getAllowedOrigins() {
            return allowedOrigins;
        }

        public void setAllowedOrigins(List<String> allowedOrigins) {
            this.allowedOrigins = allowedOrigins;
        }
    }

    public static class Actuator {
        private List<String> publicEndpoints = new ArrayList<>(DEFAULT_ACTUATOR_PUBLIC_ENDPOINTS);

        public List<String> getPublicEndpoints() {
            return publicEndpoints;
        }

        public void setPublicEndpoints(List<String> publicEndpoints) {
            this.publicEndpoints = publicEndpoints;
        }
    }

    public static class OpenApi {
        private Boolean publicAccess;

        public Boolean getPublicAccess() {
            return publicAccess;
        }

        public void setPublicAccess(Boolean publicAccess) {
            this.publicAccess = publicAccess;
        }
    }
}
