package com.nevermiss.service;

import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.vo.AssistantConversationVO;
import com.nevermiss.model.vo.AssistantMessageVO;

import java.util.List;

public interface AssistantConversationService {

    PageDTO<AssistantConversationVO> listConversations(Long accountId, int current, int size);

    List<AssistantMessageVO> getConversationMessages(Long accountId, String conversationId);

    void deleteConversation(Long accountId, String conversationId);

    /**
     * Rename a conversation. The new title is trimmed and truncated to the same
     * limit the automatic title uses, so a manual rename cannot produce a longer
     * title than an automatic one.
     *
     * @throws com.nevermiss.exception.BusinessException 404 when the conversation
     *         does not exist or belongs to another account
     */
    void renameConversation(Long accountId, String conversationId, String title);

    /**
     * Persist one user/assistant exchange. Failures must not break the chat
     * response, so callers are expected to treat this as best-effort.
     *
     * @param reasoning          real chain-of-thought text, or null when the
     *                           model produced none (never fabricated)
     * @param thinkingDurationMs wall-clock reasoning time, or null
     */
    void recordExchange(Long accountId, String conversationId, String tenantId,
                        String userQuestion, String assistantAnswer, String citationsJson,
                        String reasoning, Integer thinkingDurationMs);
}
