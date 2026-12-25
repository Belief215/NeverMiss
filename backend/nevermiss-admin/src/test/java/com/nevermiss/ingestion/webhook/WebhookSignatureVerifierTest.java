package com.nevermiss.ingestion.webhook;

import com.nevermiss.model.entity.InboundWebhookSource;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class WebhookSignatureVerifierTest {

    private final WebhookSignatureVerifier verifier = new WebhookSignatureVerifier();

    @Test
    void acceptsValidSignatureWithActiveSecret() {
        Instant now = Instant.parse("2026-12-25T08:00:00Z");
        InboundWebhookSource source = source("whsec_active_secret_value_001", null, null);
        byte[] body = "{\"messageId\":\"m-1\",\"text\":\"hello webhook\"}".getBytes(StandardCharsets.UTF_8);
        long ts = now.getEpochSecond();
        String sig = WebhookSignatureVerifier.sign(source.getActiveSecret(), ts, body);

        WebhookSignatureVerifier.VerificationResult result =
                verifier.verify(source, String.valueOf(ts), sig, body, now, 300);

        assertTrue(result.valid());
        assertEquals("active", result.matchedKeySlot());
    }

    @Test
    void acceptsPreviousSecretInsideGraceWindowAndRejectsAfterExpiry() {
        Instant now = Instant.parse("2026-12-25T08:00:00Z");
        LocalDateTime expiresAt = LocalDateTime.ofInstant(now.plusSeconds(120), ZoneId.systemDefault());
        InboundWebhookSource source = source("whsec_new_secret_002", "whsec_old_secret_001", expiresAt);
        byte[] body = "{\"messageId\":\"m-2\",\"text\":\"rotation test\"}".getBytes(StandardCharsets.UTF_8);

        long ts = now.getEpochSecond();
        String oldSig = WebhookSignatureVerifier.sign("whsec_old_secret_001", ts, body);
        WebhookSignatureVerifier.VerificationResult withinGrace =
                verifier.verify(source, String.valueOf(ts), oldSig, body, now, 300);
        assertTrue(withinGrace.valid());
        assertEquals("previous", withinGrace.matchedKeySlot());

        Instant afterExpiry = now.plusSeconds(180);
        long laterTs = afterExpiry.getEpochSecond();
        String expiredOldSig = WebhookSignatureVerifier.sign("whsec_old_secret_001", laterTs, body);
        WebhookSignatureVerifier.VerificationResult afterGrace =
                verifier.verify(source, String.valueOf(laterTs), expiredOldSig, body, afterExpiry, 300);
        assertFalse(afterGrace.valid());

        String newSig = WebhookSignatureVerifier.sign("whsec_new_secret_002", laterTs, body);
        WebhookSignatureVerifier.VerificationResult newKeyResult =
                verifier.verify(source, String.valueOf(laterTs), newSig, body, afterExpiry, 300);
        assertTrue(newKeyResult.valid());
        assertEquals("active", newKeyResult.matchedKeySlot());
    }

    @Test
    void rejectsTamperedPayloadOrReplayOutsideToleranceWindow() {
        Instant now = Instant.parse("2026-12-25T08:00:00Z");
        InboundWebhookSource source = source("whsec_active_secret_value_001", null, null);
        byte[] original = "{\"messageId\":\"m-3\",\"text\":\"amount=100\"}".getBytes(StandardCharsets.UTF_8);
        byte[] tampered = "{\"messageId\":\"m-3\",\"text\":\"amount=999\"}".getBytes(StandardCharsets.UTF_8);

        long ts = now.getEpochSecond();
        String sig = WebhookSignatureVerifier.sign(source.getActiveSecret(), ts, original);
        assertFalse(verifier.verify(source, String.valueOf(ts), sig, tampered, now, 300).valid());

        long oldTs = now.minusSeconds(301).getEpochSecond();
        String oldTsSig = WebhookSignatureVerifier.sign(source.getActiveSecret(), oldTs, original);
        assertFalse(verifier.verify(source, String.valueOf(oldTs), oldTsSig, original, now, 300).valid());

        long futureTs = now.plusSeconds(301).getEpochSecond();
        String futureTsSig = WebhookSignatureVerifier.sign(source.getActiveSecret(), futureTs, original);
        assertFalse(verifier.verify(source, String.valueOf(futureTs), futureTsSig, original, now, 300).valid());
    }

    @Test
    void rejectsMissingOrMalformedHeaders() {
        Instant now = Instant.parse("2026-12-25T08:00:00Z");
        InboundWebhookSource source = source("whsec_active_secret_value_001", null, null);
        byte[] body = "{}".getBytes(StandardCharsets.UTF_8);

        assertFalse(verifier.verify(source, null, "sha256=" + "a".repeat(64), body, now, 300).valid());
        assertFalse(verifier.verify(source, "not-a-number", "sha256=" + "a".repeat(64), body, now, 300).valid());
        assertFalse(verifier.verify(source, String.valueOf(now.getEpochSecond()), null, body, now, 300).valid());
        assertFalse(verifier.verify(source, String.valueOf(now.getEpochSecond()), "md5=1234", body, now, 300).valid());
        assertFalse(verifier.verify(source, String.valueOf(now.getEpochSecond()), "sha256=deadbeef", body, now, 300).valid());
    }

    private static InboundWebhookSource source(String active, String previous, LocalDateTime previousExpiresAt) {
        InboundWebhookSource s = new InboundWebhookSource();
        s.setSourceKey("whk_test_001");
        s.setActiveSecret(active);
        s.setPreviousSecret(previous);
        s.setPreviousSecretExpiresAt(previousExpiresAt);
        s.setStatus(1);
        return s;
    }
}
