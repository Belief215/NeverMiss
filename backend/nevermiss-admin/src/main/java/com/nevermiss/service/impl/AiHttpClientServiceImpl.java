package com.nevermiss.service.impl;

import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.DailySummaryGenerateRequestDTO;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.service.ai.AiServiceClient;
import com.nevermiss.service.ai.AiServiceHttpClient;
import com.nevermiss.service.AiBatchApplicationService;
import com.nevermiss.service.AiBatchService;
import com.nevermiss.service.AiHttpClientService;
import com.nevermiss.service.GroupService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;

import java.util.List;

/**
 * AI 引擎 HTTP 异步通信服务
 *
 * 职责：
 * 作为 Java 与 Python FastAPI/Harness 之间的消费者桥。
 * 将底层协议细节委托给 {@link AiServiceClient}，本类只保留调度编排与账本副作用。
 */
@Service
public class AiHttpClientServiceImpl implements AiHttpClientService {

    @Autowired
    private AiServiceClient aiServiceClient;

    @Autowired
    private GroupService groupService;
    @Autowired
    private AiBatchService aiBatchService;
    @Autowired
    private AiBatchApplicationService aiBatchApplicationService;

    @Async("aiExecutorPool")
    @Override
    public void callPythonAgentAsync(AiBatchRequestDTO requestDTO, List<RawMessage> originalMsgs) {
        try {
            if (requestDTO.getBatchId() != null && !requestDTO.getBatchId().isBlank()) {
                aiBatchService.markInferenceRequested(requestDTO.getBatchId());
            }
            List<AiExtractedItemResultDTO> extractionResults =
                    aiServiceClient.analyzeGroupMessages(requestDTO);
            aiBatchApplicationService.apply(
                    requestDTO.getBatchId(),
                    requestDTO,
                    extractionResults,
                    originalMsgs
            );
            System.out.println("AI analysis completed for group: " + requestDTO.getGroupId());
        } catch (Exception e) {
            System.err.println("Failed to call Python engine, group=" + requestDTO.getGroupId()
                    + ", category=" + e.getClass().getSimpleName());
            if (requestDTO.getBatchId() != null && !requestDTO.getBatchId().isBlank()) {
                aiBatchService.markFailure(
                        requestDTO.getBatchId(),
                        e.getClass().getSimpleName(),
                        "AI batch execution failed"
                );
            } else {
                groupService.updateProcessedStatus(originalMsgs, 3);
            }
        }
    }

    @Override
    public String generateDailySummary(DailySummaryGenerateRequestDTO requestDTO) {
        return aiServiceClient.generateDailySummary(requestDTO);
    }

    /**
     * Compatibility shim for existing tests. Production callers should use
     * {@link AiServiceClient}; this method delegates to the shared HTTP client
     * so envelope parsing is not duplicated.
     */
    List<AiExtractedItemResultDTO> parsePythonResponse(String responseStr) {
        return new AiServiceHttpClient().parseGroupResponse(responseStr);
    }

    /**
     * Compatibility shim for existing tests. Production callers should use
     * {@link AiServiceClient}; this method delegates to the shared HTTP client.
     */
    String parseDailySummaryResponse(String responseStr) {
        return new AiServiceHttpClient().parseSummaryResponse(responseStr);
    }
}
