package com.nevermiss.ingestion.webhook;

import com.nevermiss.model.entity.InboundWebhookSource;
import org.springframework.stereotype.Component;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.HexFormat;
import java.util.Locale;

/**
 * 通用入站 Webhook HMAC-SHA256 签名校验器（Fail-closed + 宽限期双密钥轮换支持）。
 *
 * <p>签名约定：
 * <ul>
 *   <li>请求头 {@code X-NeverMiss-Timestamp}：Unix Epoch 秒级时间戳（须落在容差窗口内防重放）；</li>
 *   <li>请求头 {@code X-NeverMiss-Signature}：{@code sha256=<64位十六进制HMAC-SHA256>}；</li>
 *   <li>签名原文：{@code <timestamp> + "." + <rawRequestBody>}（按原始字节校验，避免 JSON 重序列化失真）。</li>
 * </ul>
 */
@Component
public class WebhookSignatureVerifier {

    public static final String HEADER_TIMESTAMP = "X-NeverMiss-Timestamp";
    public static final String HEADER_SIGNATURE = "X-NeverMiss-Signature";
    private static final String SIGNATURE_PREFIX = "sha256=";
    private static final String HMAC_ALGORITHM = "HmacSHA256";

    public record VerificationResult(boolean valid, String matchedKeySlot, String reason) {
        public static VerificationResult ok(String slot) {
            return new VerificationResult(true, slot, null);
        }

        public static VerificationResult fail(String reason) {
            return new VerificationResult(false, null, reason);
        }
    }

    public VerificationResult verify(
            InboundWebhookSource source,
            String timestampHeader,
            String signatureHeader,
            byte[] rawBody,
            Instant now,
            long toleranceSeconds
    ) {
        if (source == null) {
            return VerificationResult.fail("Webhook source secret is missing");
        }
        return verifySecrets(
                source.getActiveSecret(),
                source.getPreviousSecret(),
                source.getPreviousSecretExpiresAt(),
                timestampHeader,
                signatureHeader,
                rawBody,
                now,
                toleranceSeconds
        );
    }

    public VerificationResult verifySecrets(
            String activeSecret,
            String previousSecret,
            LocalDateTime previousSecretExpiresAt,
            String timestampHeader,
            String signatureHeader,
            byte[] rawBody,
            Instant now,
            long toleranceSeconds
    ) {
        if (activeSecret == null || activeSecret.isBlank()) {
            return VerificationResult.fail("Webhook source secret is missing");
        }
        if (timestampHeader == null || timestampHeader.isBlank()) {
            return VerificationResult.fail("Missing X-NeverMiss-Timestamp header");
        }
        if (signatureHeader == null || signatureHeader.isBlank()) {
            return VerificationResult.fail("Missing X-NeverMiss-Signature header");
        }

        final long timestampSeconds;
        try {
            timestampSeconds = Long.parseLong(timestampHeader.trim());
        } catch (NumberFormatException ex) {
            return VerificationResult.fail("Invalid X-NeverMiss-Timestamp header");
        }

        long driftSeconds = Math.abs(now.getEpochSecond() - timestampSeconds);
        if (driftSeconds > Math.max(0, toleranceSeconds)) {
            return VerificationResult.fail("Webhook timestamp outside allowed replay window");
        }

        String normalizedSignature = signatureHeader.trim();
        if (!normalizedSignature.toLowerCase(Locale.ROOT).startsWith(SIGNATURE_PREFIX)) {
            return VerificationResult.fail("Invalid X-NeverMiss-Signature format");
        }
        String providedHex = normalizedSignature.substring(SIGNATURE_PREFIX.length()).trim().toLowerCase(Locale.ROOT);
        if (providedHex.length() != 64) {
            return VerificationResult.fail("Invalid X-NeverMiss-Signature digest length");
        }
        byte[] providedBytes = providedHex.getBytes(StandardCharsets.UTF_8);

        byte[] safeBody = rawBody == null ? new byte[0] : rawBody;
        String activeDigest = computeHmacHex(activeSecret, timestampHeader.trim(), safeBody);
        if (MessageDigest.isEqual(providedBytes, activeDigest.getBytes(StandardCharsets.UTF_8))) {
            return VerificationResult.ok("active");
        }

        // 宽限期双密钥平滑轮换：仅当 previousSecret 存在且未超过过期时间时放行
        LocalDateTime nowLocal = LocalDateTime.ofInstant(now, ZoneId.systemDefault());
        if (previousSecret != null
                && !previousSecret.isBlank()
                && previousSecretExpiresAt != null
                && nowLocal.isBefore(previousSecretExpiresAt)) {
            String previousDigest = computeHmacHex(previousSecret, timestampHeader.trim(), safeBody);
            if (MessageDigest.isEqual(providedBytes, previousDigest.getBytes(StandardCharsets.UTF_8))) {
                return VerificationResult.ok("previous");
            }
        }

        return VerificationResult.fail("Webhook signature verification failed");
    }

    /**
     * 计算标准签名头值：{@code sha256=<64-hex>}。
     */
    public static String sign(String secret, long timestampSeconds, byte[] rawBody) {
        return SIGNATURE_PREFIX + computeHmacHex(secret, String.valueOf(timestampSeconds), rawBody == null ? new byte[0] : rawBody);
    }

    public static String sign(String secret, long timestampSeconds, String rawBody) {
        return sign(secret, timestampSeconds, rawBody == null ? new byte[0] : rawBody.getBytes(StandardCharsets.UTF_8));
    }

    private static String computeHmacHex(String secret, String timestampText, byte[] rawBody) {
        try {
            Mac mac = Mac.getInstance(HMAC_ALGORITHM);
            mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8), HMAC_ALGORITHM));
            mac.update(timestampText.getBytes(StandardCharsets.UTF_8));
            mac.update((byte) '.');
            mac.update(rawBody);
            return HexFormat.of().formatHex(mac.doFinal());
        } catch (Exception e) {
            throw new IllegalStateException("Failed to compute HMAC-SHA256", e);
        }
    }
}
