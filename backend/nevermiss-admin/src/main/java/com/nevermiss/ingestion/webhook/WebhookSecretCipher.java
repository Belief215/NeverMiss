package com.nevermiss.ingestion.webhook;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.config.WebhookIngestionProperties;
import org.springframework.stereotype.Component;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;

/**
 * Webhook 签名密钥静态加解密器（AES-256-GCM，随机 96-bit IV + 128-bit 认证标签）。
 *
 * <p>密文格式：{@code enc:v1:<Base64(12-byte IV || ciphertext || 16-byte GCM tag)>}。
 *
 * <p>安全策略：
 * <ul>
 *   <li>写入（{@link #encrypt(String)}）严格 Fail-closed：主密钥未配置或不足 32 字符直接抛错，绝不静默回退明文落库；</li>
 *   <li>读取（{@link #decrypt(String)}）对 {@code enc:v1:} 密文严格验签解密，对历史未加密存量行保留平滑读取兼容，并在下次轮换时自动升级为密文。</li>
 * </ul>
 */
@Component
public class WebhookSecretCipher {

    public static final String CIPHER_PREFIX = "enc:v1:";
    private static final String CIPHER_TRANSFORMATION = "AES/GCM/NoPadding";
    private static final int IV_LENGTH_BYTES = 12;
    private static final int GCM_TAG_LENGTH_BITS = 128;
    private static final int MIN_MASTER_KEY_CHARS = 32;
    private static final SecureRandom SECURE_RANDOM = new SecureRandom();

    private final WebhookIngestionProperties properties;

    public WebhookSecretCipher(WebhookIngestionProperties properties) {
        this.properties = properties;
    }

    public static boolean isEncrypted(String value) {
        return value != null && value.startsWith(CIPHER_PREFIX);
    }

    public String encrypt(String plaintextSecret) {
        if (plaintextSecret == null || plaintextSecret.isBlank()) {
            throw new IllegalArgumentException("Webhook secret plaintext must not be blank");
        }
        SecretKeySpec keySpec = resolveMasterKey();
        byte[] iv = new byte[IV_LENGTH_BYTES];
        SECURE_RANDOM.nextBytes(iv);
        try {
            Cipher cipher = Cipher.getInstance(CIPHER_TRANSFORMATION);
            cipher.init(Cipher.ENCRYPT_MODE, keySpec, new GCMParameterSpec(GCM_TAG_LENGTH_BITS, iv));
            byte[] encrypted = cipher.doFinal(plaintextSecret.getBytes(StandardCharsets.UTF_8));
            byte[] combined = new byte[iv.length + encrypted.length];
            System.arraycopy(iv, 0, combined, 0, iv.length);
            System.arraycopy(encrypted, 0, combined, iv.length, encrypted.length);
            return CIPHER_PREFIX + Base64.getEncoder().encodeToString(combined);
        } catch (GeneralSecurityException ex) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "Webhook 密钥加密失败");
        }
    }

    public String decrypt(String storedSecret) {
        if (storedSecret == null || storedSecret.isBlank()) {
            return null;
        }
        if (!isEncrypted(storedSecret)) {
            // 兼容升级前存量行平滑过渡；所有新建与轮换均强制写入 enc:v1: 密文
            return storedSecret;
        }
        SecretKeySpec keySpec = resolveMasterKey();
        String encoded = storedSecret.substring(CIPHER_PREFIX.length());
        final byte[] combined;
        try {
            combined = Base64.getDecoder().decode(encoded);
        } catch (IllegalArgumentException ex) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "Webhook 密钥密文格式损坏");
        }
        if (combined.length <= IV_LENGTH_BYTES + (GCM_TAG_LENGTH_BITS / 8)) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "Webhook 密钥密文长度无效");
        }

        byte[] iv = new byte[IV_LENGTH_BYTES];
        byte[] ciphertext = new byte[combined.length - IV_LENGTH_BYTES];
        System.arraycopy(combined, 0, iv, 0, IV_LENGTH_BYTES);
        System.arraycopy(combined, IV_LENGTH_BYTES, ciphertext, 0, ciphertext.length);

        try {
            Cipher cipher = Cipher.getInstance(CIPHER_TRANSFORMATION);
            cipher.init(Cipher.DECRYPT_MODE, keySpec, new GCMParameterSpec(GCM_TAG_LENGTH_BITS, iv));
            byte[] plaintext = cipher.doFinal(ciphertext);
            return new String(plaintext, StandardCharsets.UTF_8);
        } catch (GeneralSecurityException ex) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "Webhook 密钥解密失败，请检查主密钥配置");
        }
    }

    private SecretKeySpec resolveMasterKey() {
        String raw = properties == null ? null : properties.getSecretEncryptionKey();
        if (raw == null || raw.trim().length() < MIN_MASTER_KEY_CHARS) {
            throw new BusinessException(
                    ErrorCodeEnum.SYSTEM_ERROR.getCode(),
                    "Webhook 密钥加密主密钥未配置或长度不足 32 字符（请设置 NEVERMISS_WEBHOOK_SECRET_ENCRYPTION_KEY）"
            );
        }
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(raw.trim().getBytes(StandardCharsets.UTF_8));
            return new SecretKeySpec(digest, "AES");
        } catch (GeneralSecurityException ex) {
            throw new IllegalStateException("SHA-256 unavailable", ex);
        }
    }
}
