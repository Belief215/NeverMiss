package com.nevermiss.service.impl;

import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.AiBatchMessage;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.mapper.AiBatchMapper;
import com.nevermiss.model.mapper.AiBatchMessageMapper;
import com.nevermiss.model.mapper.RawMessageMapper;
import com.nevermiss.service.model.AiBatchClaim;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.Proxy;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class AiBatchServiceImplTest {

    @Test
    void recoverExpiredBatchesResetsMessagesWhenAttemptBelowLimit() {
        State state = new State();
        AiBatch batch = new AiBatch();
        batch.setBatchId("batch-expired-1");
        batch.setAttempt(1);
        state.expiredBatches.add(batch);

        AiBatchServiceImpl service = createService(state, 3);
        service.recoverExpiredBatches();

        assertEquals(1, state.markedFailedBatchIds.size());
        assertEquals("batch-expired-1", state.markedFailedBatchIds.get(0));
        assertEquals(1, state.resetFailedBatchIds.size());
        assertEquals("batch-expired-1", state.resetFailedBatchIds.get(0));
        assertEquals(1, state.attemptIncrementUpdates.size());
        assertEquals("RETRY_WAIT", state.attemptIncrementUpdates.get(0).status);
        assertEquals("LEASE_EXPIRED", state.attemptIncrementUpdates.get(0).errorCode);
    }

    @Test
    void createAndClaimCarriesPreviousAttemptWithoutSkippingRetry() {
        State state = new State();
        state.rawMessageMaxAttempts.put(11L, 2);
        RawMessage candidate = new RawMessage();
        candidate.setId(11L);
        candidate.setTenantId("tenant-a");
        candidate.setGroupId(10L);
        candidate.setMessageId("msg-11");

        AiBatchServiceImpl service = createService(state, 3);
        AiBatchClaim claim = service.createAndClaim("batch-new", "tenant-a", 10L, List.of(candidate));

        assertNotNull(claim);
        assertNotNull(claim.batch());
        assertEquals(2, claim.batch().getAttempt());
        assertEquals(1, claim.messages().size());
    }

    @Test
    void createAndClaimStartsAtAttemptOneWhenNoHistory() {
        State state = new State();
        RawMessage candidate = new RawMessage();
        candidate.setId(12L);
        candidate.setTenantId("tenant-a");
        candidate.setGroupId(10L);
        candidate.setMessageId("msg-12");

        AiBatchServiceImpl service = createService(state, 3);
        AiBatchClaim claim = service.createAndClaim("batch-first", "tenant-a", 10L, List.of(candidate));

        assertNotNull(claim);
        assertEquals(1, claim.batch().getAttempt());
        assertEquals(1, claim.messages().size());
    }

    @Test
    void retryDeadLetterResetsBatchAndMessages() {
        State state = new State();
        AiBatch batch = new AiBatch();
        batch.setBatchId("batch-dlq-retry");
        batch.setStatus("DEAD_LETTER");
        batch.setAttempt(3);
        state.batches.add(batch);

        AiBatchServiceImpl service = createService(state, 3);
        service.retryDeadLetter("batch-dlq-retry", true);

        assertEquals(1, state.resetRetryBatchIds.size());
        assertEquals("batch-dlq-retry", state.resetRetryBatchIds.get(0));
        assertEquals(0, state.resetRetryAttempts.get(0));
        assertEquals(1, state.resetAllMessageBatchIds.size());
        assertEquals("batch-dlq-retry", state.resetAllMessageBatchIds.get(0));
    }

    @Test
    void discardDeadLetterUpdatesStatusAndMarksMessagesDiscarded() {
        State state = new State();
        AiBatch batch = new AiBatch();
        batch.setBatchId("batch-dlq-discard");
        batch.setStatus("DEAD_LETTER");
        state.batches.add(batch);

        AiBatchServiceImpl service = createService(state, 3);
        service.discardDeadLetter("batch-dlq-discard");

        assertEquals(1, state.failureUpdates.size());
        assertEquals("DISCARDED", state.failureUpdates.get(0).status);
        assertEquals(1, state.discardedMessageBatchIds.size());
        assertEquals("batch-dlq-discard", state.discardedMessageBatchIds.get(0));
    }

    @Test
    void recoverExpiredBatchesMovesToDeadLetterWhenAttemptReachesLimit() {
        State state = new State();
        AiBatch batch = new AiBatch();
        batch.setBatchId("batch-expired-2");
        batch.setAttempt(3);
        state.expiredBatches.add(batch);

        AiBatchServiceImpl service = createService(state, 3);
        service.recoverExpiredBatches();

        assertEquals(1, state.markedFailedBatchIds.size());
        assertEquals("batch-expired-2", state.markedFailedBatchIds.get(0));
        assertEquals(0, state.resetFailedBatchIds.size(), "Messages should NOT be reset to queue when dead-lettered");
        assertEquals(1, state.failureUpdates.size());
        assertEquals(0, state.attemptIncrementUpdates.size());
        assertEquals("DEAD_LETTER", state.failureUpdates.get(0).status);
        assertEquals("LEASE_EXPIRED", state.failureUpdates.get(0).errorCode);
    }

    @Test
    void markFailureUnderAttemptLimitTransitionsToRetryWait() {
        State state = new State();
        AiBatch batch = new AiBatch();
        batch.setBatchId("batch-fail-1");
        batch.setAttempt(2);
        state.batches.add(batch);

        AiBatchServiceImpl service = createService(state, 3);
        service.markFailure("batch-fail-1", "HTTP_500", "AI service timeout");

        assertEquals(1, state.markedFailedBatchIds.size());
        assertEquals(1, state.resetFailedBatchIds.size());
        assertEquals(1, state.attemptIncrementUpdates.size());
        assertEquals("RETRY_WAIT", state.attemptIncrementUpdates.get(0).status);
        assertEquals("HTTP_500", state.attemptIncrementUpdates.get(0).errorCode);
    }

    @Test
    void markFailureAtMaxAttemptTransitionsToDeadLetter() {
        State state = new State();
        AiBatch batch = new AiBatch();
        batch.setBatchId("batch-fail-2");
        batch.setAttempt(3);
        state.batches.add(batch);

        AiBatchServiceImpl service = createService(state, 3);
        service.markFailure("batch-fail-2", "PARSE_ERROR", "Malformed JSON from AI");

        assertEquals(1, state.markedFailedBatchIds.size());
        assertEquals(0, state.resetFailedBatchIds.size());
        assertEquals(1, state.failureUpdates.size());
        assertEquals(0, state.attemptIncrementUpdates.size());
        assertEquals("DEAD_LETTER", state.failureUpdates.get(0).status);
    }

    @Test
    void recoverExpiredBatchesDoesNotReprocessAlreadyRecoveredBatchOnNextScan() {
        State state = new State();
        AiBatch batch = new AiBatch();
        batch.setBatchId("batch-expired-once");
        batch.setAttempt(1);
        state.expiredBatches.add(batch);

        AiBatchServiceImpl service = createService(state, 3);
        service.recoverExpiredBatches();
        service.recoverExpiredBatches();

        assertEquals(1, state.attemptIncrementUpdates.size(), "Recovered batch should not be processed twice");
        assertEquals(1, state.resetFailedBatchIds.size());
    }

    @Test
    void recoverExpiredBatchesHandlesMixedAttemptsIndependently() {
        State state = new State();
        AiBatch retryBatch = new AiBatch();
        retryBatch.setBatchId("batch-expired-retry");
        retryBatch.setAttempt(1);
        AiBatch dlqBatch = new AiBatch();
        dlqBatch.setBatchId("batch-expired-dlq");
        dlqBatch.setAttempt(3);
        state.expiredBatches.add(retryBatch);
        state.expiredBatches.add(dlqBatch);

        AiBatchServiceImpl service = createService(state, 3);
        service.recoverExpiredBatches();

        assertEquals(1, state.attemptIncrementUpdates.size());
        assertEquals("RETRY_WAIT", state.attemptIncrementUpdates.get(0).status);
        assertEquals("batch-expired-retry", state.attemptIncrementUpdates.get(0).batchId);
        assertEquals(1, state.failureUpdates.size());
        assertEquals("DEAD_LETTER", state.failureUpdates.get(0).status);
        assertEquals("batch-expired-dlq", state.failureUpdates.get(0).batchId);
        assertEquals(2, state.markedFailedBatchIds.size());
        assertEquals(1, state.resetFailedBatchIds.size());
    }

    private AiBatchServiceImpl createService(State state, int maxAttempts) {
        AiBatchServiceImpl service = new AiBatchServiceImpl();
        ReflectionTestUtils.setField(service, "batchLeaseSeconds", 300L);
        ReflectionTestUtils.setField(service, "maxAttempts", maxAttempts);

        AiBatchMapper batchMapper = (AiBatchMapper) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{AiBatchMapper.class},
                (proxy, method, args) -> {
                    String name = method.getName();
                    if ("selectExpiredLeases".equals(name)) {
                        return new ArrayList<>(state.expiredBatches);
                    }
                    if ("selectByBatchId".equals(name)) {
                        String batchId = (String) args[0];
                        return state.batches.stream()
                                .filter(b -> batchId.equals(b.getBatchId()))
                                .findFirst()
                                .orElse(null);
                    }
                    if ("selectMaxAttemptByRawMessage".equals(name)) {
                        Long rawMessageId = (Long) args[0];
                        return state.rawMessageMaxAttempts.getOrDefault(rawMessageId, 0);
                    }
                    if ("updateFailure".equals(name)) {
                        String processedBatchId = (String) args[0];
                        state.failureUpdates.add(new FailureUpdate(processedBatchId, (String) args[1], (String) args[2], (String) args[3]));
                        state.expiredBatches.removeIf(batch -> processedBatchId.equals(batch.getBatchId()));
                        return 1;
                    }
                    if ("updateStatusAndIncrementAttempt".equals(name)) {
                        String processedBatchId = (String) args[0];
                        state.attemptIncrementUpdates.add(new FailureUpdate(processedBatchId, (String) args[1], (String) args[2], (String) args[3]));
                        state.expiredBatches.removeIf(batch -> processedBatchId.equals(batch.getBatchId()));
                        return 1;
                    }
                    if ("resetBatchForRetry".equals(name)) {
                        state.resetRetryBatchIds.add((String) args[0]);
                        state.resetRetryAttempts.add((Integer) args[2]);
                        return 1;
                    }
                    if ("selectDeadLetters".equals(name)) {
                        return state.batches;
                    }
                    if ("updateStatus".equals(name) || "updateRequestHash".equals(name) || "insert".equals(name)) {
                        return 1;
                    }
                    return defaultValue(method.getReturnType());
                }
        );

        AiBatchMessageMapper batchMessageMapper = (AiBatchMessageMapper) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{AiBatchMessageMapper.class},
                (proxy, method, args) -> {
                    String name = method.getName();
                    if ("markProcessingMessagesFailed".equals(name)) {
                        state.markedFailedBatchIds.add((String) args[0]);
                        return 1;
                    }
                    if ("resetFailedMessages".equals(name)) {
                        state.resetFailedBatchIds.add((String) args[0]);
                        return 1;
                    }
                    if ("resetAllMessagesToPending".equals(name)) {
                        state.resetAllMessageBatchIds.add((String) args[0]);
                        return 1;
                    }
                    if ("markAllMessagesDiscarded".equals(name)) {
                        state.discardedMessageBatchIds.add((String) args[0]);
                        return 1;
                    }
                    return defaultValue(method.getReturnType());
                }
        );

        RawMessageMapper rawMessageMapper = (RawMessageMapper) Proxy.newProxyInstance(
                getClass().getClassLoader(),
                new Class<?>[]{RawMessageMapper.class},
                (proxy, method, args) -> {
                    if ("claimPendingMessage".equals(method.getName())) {
                        return 1;
                    }
                    return defaultValue(method.getReturnType());
                }
        );

        ReflectionTestUtils.setField(service, "aiBatchMapper", batchMapper);
        ReflectionTestUtils.setField(service, "aiBatchMessageMapper", batchMessageMapper);
        ReflectionTestUtils.setField(service, "rawMessageMapper", rawMessageMapper);

        return service;
    }

    private Object defaultValue(Class<?> returnType) {
        if (returnType.equals(void.class)) return null;
        if (returnType.equals(boolean.class)) return false;
        if (returnType.equals(int.class)) return 0;
        if (returnType.equals(long.class)) return 0L;
        return null;
    }

    private static class State {
        private final List<AiBatch> expiredBatches = new ArrayList<>();
        private final List<AiBatch> batches = new ArrayList<>();
        private final List<String> markedFailedBatchIds = new ArrayList<>();
        private final List<String> resetFailedBatchIds = new ArrayList<>();
        private final List<FailureUpdate> failureUpdates = new ArrayList<>();
        private final List<FailureUpdate> attemptIncrementUpdates = new ArrayList<>();
        private final Map<Long, Integer> rawMessageMaxAttempts = new HashMap<>();
        private final List<String> resetRetryBatchIds = new ArrayList<>();
        private final List<Integer> resetRetryAttempts = new ArrayList<>();
        private final List<String> resetAllMessageBatchIds = new ArrayList<>();
        private final List<String> discardedMessageBatchIds = new ArrayList<>();
    }

    private static class FailureUpdate {
        private final String batchId;
        private final String status;
        private final String errorCode;
        private final String errorMessage;

        public FailureUpdate(String batchId, String status, String errorCode, String errorMessage) {
            this.batchId = batchId;
            this.status = status;
            this.errorCode = errorCode;
            this.errorMessage = errorMessage;
        }
    }
}
