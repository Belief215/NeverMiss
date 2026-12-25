package com.nevermiss.common.security;

import com.nevermiss.config.AuthLoginProperties;
import org.redisson.api.RAtomicLong;
import org.redisson.api.RedissonClient;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.lang.Nullable;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * 登录端点双维度限流器（客户端 IP + 手机号）。
 *
 * <p>优先使用 Redis（Redisson {@link RAtomicLong}）实现跨副本共享计数；当 Redis 不可用或处于无 Redis 单测上下文时，
 * 自动回退至进程内有界固定窗口计数器，避免限流静默失效（fail-safe）。
 */
@Component
public class AuthLoginRateLimiter {

    private static final Logger log = LoggerFactory.getLogger(AuthLoginRateLimiter.class);
    private static final String REDIS_KEY_PREFIX = "nevermiss:auth:login:rl:";
    private static final int MAX_LOCAL_BUCKETS = 4096;

    private final AuthLoginProperties properties;
    @Nullable
    private final RedissonClient redissonClient;
    private final Clock clock;
    private final ConcurrentHashMap<String, LocalWindowBucket> localBuckets = new ConcurrentHashMap<>();

    @Autowired
    public AuthLoginRateLimiter(
            AuthLoginProperties properties,
            @Autowired(required = false) @Nullable RedissonClient redissonClient
    ) {
        this(properties, redissonClient, Clock.systemUTC());
    }

    public AuthLoginRateLimiter(
            AuthLoginProperties properties,
            @Nullable RedissonClient redissonClient,
            Clock clock
    ) {
        this.properties = properties;
        this.redissonClient = redissonClient;
        this.clock = clock;
    }

    public RateLimitDecision tryAcquire(String clientIp, String mobile) {
        if (!properties.isRateLimitEnabled()) {
            return RateLimitDecision.allow();
        }
        int windowSeconds = Math.max(1, properties.getRateLimitWindowSeconds());
        int maxPerIp = Math.max(1, properties.getRateLimitMaxAttemptsPerIp());
        int maxPerMobile = Math.max(1, properties.getRateLimitMaxAttemptsPerMobile());

        String normalizedIp = (clientIp == null || clientIp.isBlank()) ? "unknown" : clientIp.trim();
        RateLimitDecision ipDecision = checkBucket("ip:" + normalizedIp, maxPerIp, windowSeconds);
        if (!ipDecision.allowed()) {
            return ipDecision;
        }

        if (mobile != null && !mobile.isBlank()) {
            RateLimitDecision mobileDecision = checkBucket("mobile:" + mobile.trim(), maxPerMobile, windowSeconds);
            if (!mobileDecision.allowed()) {
                return mobileDecision;
            }
        }
        return RateLimitDecision.allow();
    }

    public void clearLocalState() {
        localBuckets.clear();
    }

    private RateLimitDecision checkBucket(String bucketKey, int limit, int windowSeconds) {
        RateLimitDecision redisDecision = tryRedisBucket(bucketKey, limit, windowSeconds);
        if (redisDecision != null) {
            return redisDecision;
        }
        return checkLocalBucket(bucketKey, limit, windowSeconds);
    }

    @Nullable
    private RateLimitDecision tryRedisBucket(String bucketKey, int limit, int windowSeconds) {
        if (redissonClient == null) {
            return null;
        }
        try {
            RAtomicLong counter = redissonClient.getAtomicLong(REDIS_KEY_PREFIX + bucketKey);
            if (counter == null) {
                return null;
            }
            long count = counter.incrementAndGet();
            if (count == 1L) {
                counter.expire(Duration.ofSeconds(windowSeconds));
            }
            long ttlMs = counter.remainTimeToLive();
            if (ttlMs <= 0L) {
                counter.expire(Duration.ofSeconds(windowSeconds));
                ttlMs = windowSeconds * 1000L;
            }
            if (count > limit) {
                long retryAfter = Math.max(1L, (ttlMs + 999L) / 1000L);
                return RateLimitDecision.deny(retryAfter);
            }
            return RateLimitDecision.allow();
        } catch (RuntimeException ex) {
            log.debug("Auth login Redis rate limiter unavailable for key {}, falling back to local window: {}",
                    bucketKey, ex.getMessage());
            return null;
        }
    }

    private RateLimitDecision checkLocalBucket(String bucketKey, int limit, int windowSeconds) {
        long nowMs = clock.millis();
        long windowMs = windowSeconds * 1000L;
        if (localBuckets.size() > MAX_LOCAL_BUCKETS) {
            localBuckets.entrySet().removeIf(entry -> entry.getValue().expiresAtMs <= nowMs);
        }

        LocalWindowBucket bucket = localBuckets.compute(bucketKey, (key, existing) -> {
            if (existing == null || existing.expiresAtMs <= nowMs) {
                return new LocalWindowBucket(nowMs + windowMs);
            }
            return existing;
        });

        int count = bucket.counter.incrementAndGet();
        if (count > limit) {
            long remainingMs = Math.max(1L, bucket.expiresAtMs - nowMs);
            long retryAfter = Math.max(1L, (remainingMs + 999L) / 1000L);
            return RateLimitDecision.deny(retryAfter);
        }
        return RateLimitDecision.allow();
    }

    private static final class LocalWindowBucket {
        private final long expiresAtMs;
        private final AtomicInteger counter = new AtomicInteger(0);

        private LocalWindowBucket(long expiresAtMs) {
            this.expiresAtMs = expiresAtMs;
        }
    }

    public record RateLimitDecision(boolean allowed, long retryAfterSeconds) {
        public static RateLimitDecision allow() {
            return new RateLimitDecision(true, 0L);
        }

        public static RateLimitDecision deny(long retryAfterSeconds) {
            return new RateLimitDecision(false, Math.max(1L, retryAfterSeconds));
        }
    }
}
