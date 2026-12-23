package com.nevermiss.service;

import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.service.model.AiBatchClaim;

import java.util.List;

public interface AiBatchService {

    AiBatchClaim createAndClaim(String batchId, String tenantId, Long groupId, List<RawMessage> candidates);

    void markContextReady(String batchId);

    void markInferenceRequested(String batchId);

    void markFailure(String batchId, String errorCode, String errorMessage);

    void recoverExpiredBatches();

    List<com.nevermiss.model.entity.AiBatch> listDeadLetters(int page, int size);

    void retryDeadLetter(String batchId, boolean resetAttempts);

    void discardDeadLetter(String batchId);
}
