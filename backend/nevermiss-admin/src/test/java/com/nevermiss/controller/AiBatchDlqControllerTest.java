package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.model.dto.AiBatchDiscardRequest;
import com.nevermiss.model.dto.AiBatchRetryRequest;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.service.AiBatchService;
import com.nevermiss.service.model.AiBatchClaim;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class AiBatchDlqControllerTest {

    @Test
    void listDeadLettersCallsService() {
        MockAiBatchService service = new MockAiBatchService();
        AiBatchDlqController controller = new AiBatchDlqController();
        ReflectionTestUtils.setField(controller, "aiBatchService", service);

        Result<List<AiBatch>> result = controller.listDeadLetters(1, 10);
        assertNotNull(result);
        assertEquals(200, result.getCode());
        assertEquals(1, result.getData().size());
        assertEquals("batch-dlq-1", result.getData().get(0).getBatchId());
    }

    @Test
    void retryDeadLetterValidatesBatchIdAndDelegates() {
        MockAiBatchService service = new MockAiBatchService();
        AiBatchDlqController controller = new AiBatchDlqController();
        ReflectionTestUtils.setField(controller, "aiBatchService", service);

        AiBatchRetryRequest invalidReq = new AiBatchRetryRequest();
        Result<Void> err = controller.retryDeadLetter(invalidReq);
        assertEquals(400, err.getCode());

        AiBatchRetryRequest req = new AiBatchRetryRequest();
        req.setBatchId("batch-dlq-1");
        req.setResetAttempts(true);
        Result<Void> ok = controller.retryDeadLetter(req);
        assertEquals(200, ok.getCode());
        assertEquals("batch-dlq-1", service.retriedBatchId);
        assertTrue(service.resetAttempts);
    }

    @Test
    void discardDeadLetterValidatesBatchIdAndDelegates() {
        MockAiBatchService service = new MockAiBatchService();
        AiBatchDlqController controller = new AiBatchDlqController();
        ReflectionTestUtils.setField(controller, "aiBatchService", service);

        Result<Void> err = controller.discardDeadLetter(null);
        assertEquals(400, err.getCode());

        AiBatchDiscardRequest req = new AiBatchDiscardRequest();
        req.setBatchId("batch-dlq-1");
        Result<Void> ok = controller.discardDeadLetter(req);
        assertEquals(200, ok.getCode());
        assertEquals("batch-dlq-1", service.discardedBatchId);
    }

    private static class MockAiBatchService implements AiBatchService {
        String retriedBatchId;
        boolean resetAttempts;
        String discardedBatchId;

        @Override
        public AiBatchClaim createAndClaim(String batchId, String tenantId, Long groupId, List<RawMessage> candidates) {
            return null;
        }

        @Override
        public void markContextReady(String batchId) {}

        @Override
        public void markInferenceRequested(String batchId) {}

        @Override
        public void markFailure(String batchId, String errorCode, String errorMessage) {}

        @Override
        public void recoverExpiredBatches() {}

        @Override
        public List<AiBatch> listDeadLetters(int page, int size) {
            AiBatch batch = new AiBatch();
            batch.setBatchId("batch-dlq-1");
            batch.setStatus("DEAD_LETTER");
            return List.of(batch);
        }

        @Override
        public void retryDeadLetter(String batchId, boolean resetAttempts) {
            this.retriedBatchId = batchId;
            this.resetAttempts = resetAttempts;
        }

        @Override
        public void discardDeadLetter(String batchId) {
            this.discardedBatchId = batchId;
        }
    }
}
