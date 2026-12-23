package com.nevermiss.service.ai;

import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.dto.DailySummaryGenerateRequestDTO;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import com.nevermiss.model.vo.AssistantChatResponseVO;

import java.util.List;

/**
 * Unified Java → Python AI Harness client.
 *
 * This interface is the consumer-side contract for the
 * {@code nevermiss-flashwake-ai} harness. It keeps endpoint concerns out of
 * controllers/services and gives future capabilities (assistant, history
 * summaries) a natural extension point.
 */
public interface AiServiceClient {

    /**
     * Calls the group message action-plan extraction endpoint on the harness.
     * Returns validated action proposals.
     */
    List<AiExtractedItemResultDTO> analyzeGroupMessages(AiBatchRequestDTO request);

    /**
     * Calls the daily summary generation endpoint on the harness.
     * Returns the generated natural-language summary text.
     */
    String generateDailySummary(DailySummaryGenerateRequestDTO request);

    /**
     * Calls the assistant runtime on the harness.
     * Identity and data scope are resolved from JWT server-side and passed
     * down so the Python side only ever forwards them to read-only tools.
     */
    AssistantChatResponseVO chatAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds);
}
