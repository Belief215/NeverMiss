package com.nevermiss.service.impl;

import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.AiBatchMessage;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.mapper.AiBatchMapper;
import com.nevermiss.model.mapper.AiBatchMessageMapper;
import com.nevermiss.model.mapper.RawMessageMapper;
import com.nevermiss.service.AiBatchService;
import com.nevermiss.service.model.AiBatchClaim;
import org.apache.commons.codec.digest.DigestUtils;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.stream.Collectors;

@Service
public class AiBatchServiceImpl implements AiBatchService {

    private static final String STATUS_CLAIMED = "CLAIMED";
    private static final String STATUS_RETRY_WAIT = "RETRY_WAIT";
    private static final String STATUS_DEAD_LETTER = "DEAD_LETTER";

    @Value("${ai.service.agent.batch-lease-seconds:300}")
    private long batchLeaseSeconds;

    @Value("${ai.service.agent.max-attempts:3}")
    private int maxAttempts;

    @Autowired
    private AiBatchMapper aiBatchMapper;
    @Autowired
    private AiBatchMessageMapper aiBatchMessageMapper;
    @Autowired
    private RawMessageMapper rawMessageMapper;

    @Override
    @Transactional
    public AiBatchClaim createAndClaim(String batchId, String tenantId, Long groupId, List<RawMessage> candidates) {
        if (batchId == null || batchId.isBlank() || tenantId == null || tenantId.isBlank()
                || groupId == null || candidates == null || candidates.isEmpty()) {
            return new AiBatchClaim(null, Collections.emptyList());
        }

        int maxAttempt = candidates.stream()
                .filter(candidate -> candidate != null && candidate.getId() != null)
                .mapToInt(candidate -> aiBatchMapper.selectMaxAttemptByRawMessage(candidate.getId()))
                .max()
                .orElse(0);
        int nextAttempt = maxAttempt == 0 ? 1 : maxAttempt;

        LocalDateTime now = LocalDateTime.now();
        AiBatch batch = new AiBatch();
        batch.setBatchId(batchId);
        batch.setTenantId(tenantId);
        batch.setGroupId(groupId);
        batch.setStatus(STATUS_CLAIMED);
        batch.setAttempt(nextAttempt);
        batch.setLeaseOwner(batchId);
        batch.setLeaseUntil(now.plusSeconds(batchLeaseSeconds));
        batch.setCreatedAt(now);
        batch.setUpdatedAt(now);
        aiBatchMapper.insert(batch);
        if (nextAttempt > maxAttempts()) {
            for (RawMessage candidate : candidates) {
                if (candidate != null && candidate.getId() != null) {
                    rawMessageMapper.markPendingMessageFailed(candidate.getId());
                }
            }
            aiBatchMapper.updateFailure(batchId, STATUS_DEAD_LETTER, "ATTEMPT_LIMIT", "AI batch retry limit reached");
            return new AiBatchClaim(batch, Collections.emptyList());
        }

        List<RawMessage> claimed = new ArrayList<>();
        for (RawMessage candidate : candidates) {
            if (candidate == null || candidate.getId() == null) {
                continue;
            }
            if (rawMessageMapper.claimPendingMessage(candidate.getId()) != 1) {
                continue;
            }
            AiBatchMessage relation = new AiBatchMessage();
            relation.setBatchId(batchId);
            relation.setRawMessageId(candidate.getId());
            relation.setCreatedAt(now);
            aiBatchMessageMapper.insert(relation);
            claimed.add(candidate);
        }

        if (!claimed.isEmpty()) {
            String requestFingerprint = claimed.stream()
                    .map(message -> String.valueOf(message.getId()))
                    .collect(Collectors.joining("|"));
            aiBatchMapper.updateRequestHash(batchId, DigestUtils.sha256Hex(
                    tenantId + "|" + groupId + "|" + requestFingerprint
            ));
        }
        if (claimed.isEmpty()) {
            aiBatchMapper.updateFailure(batchId, STATUS_DEAD_LETTER, "NOT_CLAIMED", "no pending messages were claimed");
        }
        return new AiBatchClaim(batch, claimed);
    }

    @Override
    @Transactional
    public void markContextReady(String batchId) {
        updateActiveStatus(batchId, "CONTEXT_READY");
    }

    @Override
    @Transactional
    public void markInferenceRequested(String batchId) {
        updateActiveStatus(batchId, "INFER_REQUESTED");
    }

    @Override
    @Transactional
    public void markFailure(String batchId, String errorCode, String errorMessage) {
        if (batchId == null || batchId.isBlank()) {
            return;
        }
        aiBatchMessageMapper.markProcessingMessagesFailed(batchId);
        AiBatch batch = aiBatchMapper.selectByBatchId(batchId);
        if (batch != null && (batch.getAttempt() == null || batch.getAttempt() < maxAttempts())) {
            aiBatchMessageMapper.resetFailedMessages(batchId);
            aiBatchMapper.updateStatusAndIncrementAttempt(batchId, STATUS_RETRY_WAIT, safeCode(errorCode), safeMessage(errorMessage));
        } else {
            aiBatchMapper.updateFailure(batchId, STATUS_DEAD_LETTER, safeCode(errorCode), safeMessage(errorMessage));
        }
    }

    @Override
    @Transactional
    public void recoverExpiredBatches() {
        List<AiBatch> expired = aiBatchMapper.selectExpiredLeases(LocalDateTime.now(), 100);
        for (AiBatch batch : expired) {
            if (batch.getBatchId() == null) {
                continue;
            }
            aiBatchMessageMapper.markProcessingMessagesFailed(batch.getBatchId());
            if (batch.getAttempt() != null && batch.getAttempt() < maxAttempts()) {
                aiBatchMessageMapper.resetFailedMessages(batch.getBatchId());
                aiBatchMapper.updateStatusAndIncrementAttempt(batch.getBatchId(), STATUS_RETRY_WAIT, "LEASE_EXPIRED", "batch lease expired; messages returned to queue");
            } else {
                aiBatchMapper.updateFailure(batch.getBatchId(), STATUS_DEAD_LETTER, "LEASE_EXPIRED", "batch lease expired after retry limit");
            }
        }
    }

    @Override
    public List<AiBatch> listDeadLetters(int page, int size) {
        int validPage = Math.max(1, page);
        int validSize = Math.max(1, Math.min(size, 100));
        int offset = (validPage - 1) * validSize;
        return aiBatchMapper.selectDeadLetters(offset, validSize);
    }

    @Override
    @Transactional
    public void retryDeadLetter(String batchId, boolean resetAttempts) {
        if (batchId == null || batchId.isBlank()) {
            throw new IllegalArgumentException("batchId cannot be empty");
        }
        AiBatch batch = aiBatchMapper.selectByBatchId(batchId);
        if (batch == null) {
            throw new IllegalArgumentException("batch not found: " + batchId);
        }
        if (!STATUS_DEAD_LETTER.equals(batch.getStatus())) {
            throw new IllegalStateException("batch is not in DEAD_LETTER status: " + batch.getStatus());
        }
        Integer newAttempt = resetAttempts ? 0 : batch.getAttempt();
        aiBatchMapper.resetBatchForRetry(batchId, STATUS_RETRY_WAIT, newAttempt);
        aiBatchMessageMapper.resetAllMessagesToPending(batchId);
    }

    @Override
    @Transactional
    public void discardDeadLetter(String batchId) {
        if (batchId == null || batchId.isBlank()) {
            throw new IllegalArgumentException("batchId cannot be empty");
        }
        AiBatch batch = aiBatchMapper.selectByBatchId(batchId);
        if (batch == null) {
            throw new IllegalArgumentException("batch not found: " + batchId);
        }
        if (!STATUS_DEAD_LETTER.equals(batch.getStatus())) {
            throw new IllegalStateException("batch is not in DEAD_LETTER status: " + batch.getStatus());
        }
        aiBatchMapper.updateFailure(batchId, "DISCARDED", "MANUAL_DISCARD", "manually discarded by operator");
        aiBatchMessageMapper.markAllMessagesDiscarded(batchId);
    }

    private void updateActiveStatus(String batchId, String status) {
        if (batchId == null || batchId.isBlank()) {
            return;
        }
        aiBatchMapper.updateStatus(batchId, status, LocalDateTime.now().plusSeconds(batchLeaseSeconds));
    }

    private int maxAttempts() {
        return Math.max(1, maxAttempts);
    }

    private String safeCode(String value) {
        if (value == null || value.isBlank()) {
            return "AI_FAILURE";
        }
        return value.length() > 64 ? value.substring(0, 64) : value;
    }

    private String safeMessage(String value) {
        if (value == null || value.isBlank()) {
            return "AI batch failed";
        }
        return value.length() > 512 ? value.substring(0, 512) : value;
    }
}
