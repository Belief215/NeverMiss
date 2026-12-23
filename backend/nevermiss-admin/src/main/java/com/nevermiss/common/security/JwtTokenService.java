package com.nevermiss.common.security;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Date;

@Service
public class JwtTokenService {

    private static final int TOKEN_VERSION_ACCOUNT = 2;

    private final SecretKey secretKey;
    private final long expirationSeconds;

    public JwtTokenService(
            @Value("${jwt.secret}") String secret,
            @Value("${jwt.expiration}") long expirationSeconds) {
        this.secretKey = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
        this.expirationSeconds = expirationSeconds;
    }

    public String generateAccountToken(Long accountId, String mobile) {
        Instant now = Instant.now();
        return Jwts.builder()
                .setSubject(String.valueOf(accountId))
                .claim("accountId", accountId)
                .claim("mobile", mobile)
                .claim("tokenVersion", TOKEN_VERSION_ACCOUNT)
                .setIssuedAt(Date.from(now))
                .setExpiration(Date.from(now.plusSeconds(expirationSeconds)))
                .signWith(secretKey)
                .compact();
    }

    public CurrentUser parseToken(String token) {
        Claims claims = Jwts.parserBuilder()
                .setSigningKey(secretKey)
                .build()
                .parseClaimsJws(token)
                .getBody();

        if (!isAccountToken(claims)) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), ErrorCodeEnum.UNAUTHORIZED.getMsg());
        }

        Long accountId = claimLong(claims, "accountId");
        if (accountId == null) {
            accountId = Long.valueOf(claims.getSubject());
        }
        if (accountId == null) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), ErrorCodeEnum.UNAUTHORIZED.getMsg());
        }
        return new CurrentUser(
                accountId,
                claims.get("mobile", String.class),
                TOKEN_VERSION_ACCOUNT
        );
    }

    private boolean isAccountToken(Claims claims) {
        Integer tokenVersion = claims.get("tokenVersion", Integer.class);
        return Integer.valueOf(TOKEN_VERSION_ACCOUNT).equals(tokenVersion) || claims.get("accountId") != null;
    }

    private Long claimLong(Claims claims, String claimName) {
        Object value = claims.get(claimName);
        if (value instanceof Number number) {
            return number.longValue();
        }
        if (value instanceof String string && !string.isBlank()) {
            return Long.valueOf(string);
        }
        return null;
    }
}
