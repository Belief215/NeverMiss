package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.Result;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.common.security.AuthLoginRateLimiter;
import com.nevermiss.model.dto.MobileLoginDTO;
import com.nevermiss.model.vo.LoginVO;
import com.nevermiss.service.AccountAuthenticationService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 账号认证端点（开源自托管基线：默认密码登录、统一 401 防枚举、IP+手机号双维度限流返回 429）。
 */
@RestController
@RequestMapping("/auth")
public class AuthController {

    private static final String RATE_LIMIT_MESSAGE = "登录尝试过于频繁，请稍后再试";

    @Autowired
    private AccountAuthenticationService accountAuthenticationService;

    @Autowired(required = false)
    private AuthLoginRateLimiter authLoginRateLimiter;

    @PostMapping("/mobile/login")
    public ResponseEntity<Result<LoginVO>> loginByMobile(
            @RequestBody(required = false) MobileLoginDTO request,
            HttpServletRequest httpRequest
    ) {
        String mobile = request == null ? null : request.getMobile();
        if (mobile == null || mobile.trim().isEmpty()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Result.error(ErrorCodeEnum.PARAM_ERROR.getCode(), "手机号不能为空"));
        }

        mobile = mobile.trim();
        if (!mobile.matches("^1[3-9]\\d{9}$")) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Result.error(ErrorCodeEnum.PARAM_ERROR.getCode(), "手机号格式不正确"));
        }

        if (authLoginRateLimiter != null) {
            String clientIp = resolveClientIp(httpRequest);
            AuthLoginRateLimiter.RateLimitDecision decision = authLoginRateLimiter.tryAcquire(clientIp, mobile);
            if (!decision.allowed()) {
                return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS)
                        .header(HttpHeaders.RETRY_AFTER, String.valueOf(decision.retryAfterSeconds()))
                        .body(Result.error(HttpStatus.TOO_MANY_REQUESTS.value(), RATE_LIMIT_MESSAGE));
            }
        }

        try {
            LoginVO loginVO = accountAuthenticationService.loginByMobile(mobile, request.getPassword());
            return ResponseEntity.ok(Result.success(loginVO));
        } catch (BusinessException ex) {
            HttpStatus status = HttpStatus.resolve(ex.getCode());
            if (status == null) {
                status = HttpStatus.UNAUTHORIZED;
            }
            return ResponseEntity.status(status)
                    .body(Result.error(status.value(), ex.getMessage()));
        }
    }

    /**
     * 仅使用 Servlet 层的对端地址作为限流键，不盲信客户端可伪造的 X-Forwarded-For 请求头。
     */
    private static String resolveClientIp(HttpServletRequest request) {
        if (request == null || request.getRemoteAddr() == null || request.getRemoteAddr().isBlank()) {
            return "unknown";
        }
        return request.getRemoteAddr().trim();
    }
}
