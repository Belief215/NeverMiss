package com.nevermiss.common.security;

import com.nevermiss.common.BusinessException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Date;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;

class JwtTokenServiceTest {

    private static final String SECRET = "test-jwt-secret-32-bytes-minimum!!";

    @Test
    void parsesAccountToken() {
        JwtTokenService jwtTokenService = service();

        String token = jwtTokenService.generateAccountToken(900L, "13800138000");
        CurrentUser currentUser = jwtTokenService.parseToken(token);

        assertEquals(900L, currentUser.accountId());
        assertEquals("13800138000", currentUser.mobile());
        assertEquals(2, currentUser.tokenVersion());
    }

    @Test
    void rejectsTokenWithoutAccountVersionOrAccountId() {
        JwtTokenService jwtTokenService = service();
        Instant now = Instant.now();
        String token = Jwts.builder()
                .setSubject("100")
                .claim("tenantId", "tenant-a")
                .claim("mobile", "13800138000")
                .setIssuedAt(Date.from(now))
                .setExpiration(Date.from(now.plusSeconds(3600)))
                .signWith(Keys.hmacShaKeyFor(SECRET.getBytes(StandardCharsets.UTF_8)))
                .compact();

        assertThrows(BusinessException.class, () -> jwtTokenService.parseToken(token));
    }

    private JwtTokenService service() {
        return new JwtTokenService(SECRET, 3600);
    }
}
