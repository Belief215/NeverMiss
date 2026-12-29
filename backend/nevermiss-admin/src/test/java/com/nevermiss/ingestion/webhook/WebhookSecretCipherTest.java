package com.nevermiss.ingestion.webhook;

import com.nevermiss.common.BusinessException;
import com.nevermiss.config.WebhookIngestionProperties;
import org.junit.jupiter.api.Test;

import java.util.Base64;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class WebhookSecretCipherTest {

    @Test
    void encryptsWithRandomIvAndDecryptsRoundTrip() {
        WebhookSecretCipher cipher = cipherWithKey("test-master-key-for-aes-256-gcm-encryption-001");
        String plaintext = "whsec_0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";

        String enc1 = cipher.encrypt(plaintext);
        String enc2 = cipher.encrypt(plaintext);

        assertTrue(WebhookSecretCipher.isEncrypted(enc1));
        assertTrue(enc1.startsWith("enc:v1:"));
        assertFalse(enc1.contains("whsec_"));
        assertNotEquals(enc1, enc2, "Random 96-bit IV must produce distinct ciphertexts");
        assertTrue(enc1.length() < 512, "Ciphertext must fit comfortably in V3 varchar(512)");
        assertEquals(plaintext, cipher.decrypt(enc1));
        assertEquals(plaintext, cipher.decrypt(enc2));
    }

    @Test
    void failsClosedWhenMasterKeyMissingShortWrongOrCiphertextTampered() {
        WebhookSecretCipher unconfigured = cipherWithKey("");
        assertEquals(500, assertThrows(BusinessException.class, () -> unconfigured.encrypt("whsec_demo")).getCode());

        WebhookSecretCipher tooShort = cipherWithKey("short-key-under-32-chars");
        assertEquals(500, assertThrows(BusinessException.class, () -> tooShort.encrypt("whsec_demo")).getCode());

        WebhookSecretCipher keyA = cipherWithKey("master-key-alpha-0123456789abcdef0123456789");
        WebhookSecretCipher keyB = cipherWithKey("master-key-bravo-0123456789abcdef0123456789");

        // 连续多轮覆盖随机 IV / GCM tag，避免仅篡改 Base64 末尾未使用填充位导致 1/16 偶发不抛错
        for (int i = 0; i < 64; i++) {
            String enc = keyA.encrypt("whsec_secret_payload_1234567890");

            // 错误主密钥解密失败（GCM tag 校验不通过）
            assertEquals(500, assertThrows(BusinessException.class, () -> keyB.decrypt(enc)).getCode());

            // 字节级篡改密文主体与末尾 GCM tag 均必须稳定失败
            String tamperedBody = flipEncodedByte(enc, 12);
            String tamperedTag = flipEncodedByte(enc, -1);
            assertEquals(500, assertThrows(BusinessException.class, () -> keyA.decrypt(tamperedBody)).getCode());
            assertEquals(500, assertThrows(BusinessException.class, () -> keyA.decrypt(tamperedTag)).getCode());
        }
    }

    @Test
    void preservesLegacyPlaintextReadCompatibility() {
        WebhookSecretCipher cipher = cipherWithKey("test-master-key-for-aes-256-gcm-encryption-001");
        String legacyPlaintext = "whsec_legacy_pre_t2_plaintext";
        assertFalse(WebhookSecretCipher.isEncrypted(legacyPlaintext));
        assertEquals(legacyPlaintext, cipher.decrypt(legacyPlaintext));
    }

    private static String flipEncodedByte(String encrypted, int index) {
        byte[] decoded = Base64.getDecoder().decode(encrypted.substring(WebhookSecretCipher.CIPHER_PREFIX.length()));
        int target = index < 0 ? decoded.length + index : index;
        decoded[target] ^= 0x01;
        return WebhookSecretCipher.CIPHER_PREFIX + Base64.getEncoder().encodeToString(decoded);
    }

    private static WebhookSecretCipher cipherWithKey(String key) {
        WebhookIngestionProperties props = new WebhookIngestionProperties();
        props.setSecretEncryptionKey(key);
        return new WebhookSecretCipher(props);
    }
}
