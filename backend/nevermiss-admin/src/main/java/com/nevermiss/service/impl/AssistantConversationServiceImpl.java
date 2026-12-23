package com.nevermiss.service.impl;

import cn.hutool.json.JSONUtil;
import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.nevermiss.common.BusinessException;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.entity.AssistantConversation;
import com.nevermiss.model.entity.AssistantMessage;
import com.nevermiss.model.mapper.AssistantConversationMapper;
import com.nevermiss.model.mapper.AssistantMessageMapper;
import com.nevermiss.model.vo.AssistantCitationVO;
import com.nevermiss.model.vo.AssistantConversationVO;
import com.nevermiss.model.vo.AssistantMessageVO;
import com.nevermiss.service.AssistantConversationService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

@Service
public class AssistantConversationServiceImpl implements AssistantConversationService {

    private static final int TITLE_MAX_LENGTH = 32;

    @Autowired
    private AssistantConversationMapper conversationMapper;
    @Autowired
    private AssistantMessageMapper messageMapper;

    @Override
    public PageDTO<AssistantConversationVO> listConversations(Long accountId, int current, int size) {
        int validCurrent = Math.max(1, current);
        int validSize = Math.max(1, Math.min(size, 100));
        int offset = (validCurrent - 1) * validSize;

        List<AssistantConversation> rows = conversationMapper.selectPageByAccount(accountId, offset, validSize);
        long total = conversationMapper.countByAccount(accountId);

        List<AssistantConversationVO> records = new ArrayList<>();
        for (AssistantConversation row : rows) {
            AssistantConversationVO vo = new AssistantConversationVO();
            vo.setConversationId(row.getConversationId());
            vo.setTitle(row.getTitle());
            vo.setMessageCount(row.getMessageCount());
            vo.setLastMessageAt(row.getLastMessageAt());
            records.add(vo);
        }
        long pages = validSize == 0 ? 0 : (total + validSize - 1) / validSize;
        return new PageDTO<>((long) validCurrent, (long) validSize, total, pages, records);
    }

    @Override
    public List<AssistantMessageVO> getConversationMessages(Long accountId, String conversationId) {
        requireOwned(accountId, conversationId);

        List<AssistantMessage> rows = messageMapper.selectByConversation(conversationId, accountId);
        List<AssistantMessageVO> records = new ArrayList<>();
        for (AssistantMessage row : rows) {
            AssistantMessageVO vo = new AssistantMessageVO();
            vo.setId(row.getId());
            vo.setRole(row.getRole());
            vo.setContent(row.getContent());
            vo.setReasoning(row.getReasoning());
            vo.setThinkingDurationMs(row.getThinkingDurationMs());
            vo.setCitations(parseCitations(row.getCitations()));
            records.add(vo);
        }
        return records;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public void deleteConversation(Long accountId, String conversationId) {
        requireOwned(accountId, conversationId);
        // Hard delete: both the messages and the conversation row are removed.
        messageMapper.deleteByConversation(conversationId, accountId);
        conversationMapper.deleteById(conversationMapper.selectOwned(conversationId, accountId).getId());
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public void renameConversation(Long accountId, String conversationId, String title) {
        // Ownership first: never trust a conversationId from the client.
        requireOwned(accountId, conversationId);

        if (title == null || title.isBlank()) {
            throw new BusinessException("title is required");
        }
        String normalized = title.trim();
        if (normalized.length() > TITLE_MAX_LENGTH) {
            normalized = normalized.substring(0, TITLE_MAX_LENGTH);
        }

        AssistantConversation owned = conversationMapper.selectOwned(conversationId, accountId);
        owned.setTitle(normalized);
        owned.setUpdatedAt(LocalDateTime.now());
        conversationMapper.updateById(owned);
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public void recordExchange(Long accountId, String conversationId, String tenantId,
                               String userQuestion, String assistantAnswer, String citationsJson,
                               String reasoning, Integer thinkingDurationMs) {
        LocalDateTime now = LocalDateTime.now();

        AssistantMessage userMessage = new AssistantMessage();
        userMessage.setConversationId(conversationId);
        userMessage.setAccountId(accountId);
        userMessage.setRole("user");
        userMessage.setContent(userQuestion);
        userMessage.setCreatedAt(now);
        messageMapper.insert(userMessage);

        AssistantMessage assistantMessage = new AssistantMessage();
        assistantMessage.setConversationId(conversationId);
        assistantMessage.setAccountId(accountId);
        assistantMessage.setRole("assistant");
        assistantMessage.setContent(assistantAnswer);
        // Null (not "") when the model produced no reasoning, so history can tell
        // "no chain-of-thought" apart from "empty chain-of-thought".
        assistantMessage.setReasoning(reasoning == null || reasoning.isBlank() ? null : reasoning);
        assistantMessage.setThinkingDurationMs(thinkingDurationMs);
        assistantMessage.setCitations(citationsJson);
        assistantMessage.setCreatedAt(now.plusSeconds(1));
        messageMapper.insert(assistantMessage);

        AssistantConversation existing = conversationMapper.selectOwned(conversationId, accountId);
        if (existing == null) {
            AssistantConversation conversation = new AssistantConversation();
            conversation.setConversationId(conversationId);
            conversation.setAccountId(accountId);
            conversation.setTenantId(tenantId);
            conversation.setTitle(buildTitle(userQuestion));
            conversation.setMessageCount(2);
            conversation.setLastMessageAt(now);
            conversation.setCreatedAt(now);
            conversation.setUpdatedAt(now);
            conversationMapper.insert(conversation);
            return;
        }

        Integer currentCount = existing.getMessageCount() == null ? 0 : existing.getMessageCount();
        existing.setMessageCount(currentCount + 2);
        existing.setLastMessageAt(now);
        if (tenantId != null && !tenantId.isBlank()) {
            existing.setTenantId(tenantId);
        }
        existing.setUpdatedAt(now);
        conversationMapper.updateById(existing);
    }

    private void requireOwned(Long accountId, String conversationId) {
        if (conversationId == null || conversationId.isBlank()) {
            throw new BusinessException("conversationId is required");
        }
        AssistantConversation owned = conversationMapper.selectOwned(conversationId, accountId);
        if (owned == null) {
            // Same response whether missing or owned by someone else: no leak.
            throw new BusinessException(404, "conversation not found");
        }
    }

    private String buildTitle(String question) {
        if (question == null || question.isBlank()) {
            return "新对话";
        }
        String trimmed = question.trim();
        return trimmed.length() > TITLE_MAX_LENGTH ? trimmed.substring(0, TITLE_MAX_LENGTH) : trimmed;
    }

    private List<AssistantCitationVO> parseCitations(String json) {
        List<AssistantCitationVO> citations = new ArrayList<>();
        if (json == null || json.isBlank()) {
            return citations;
        }
        try {
            return JSONUtil.toList(JSONUtil.parseArray(json), AssistantCitationVO.class);
        } catch (Exception ignored) {
            return citations;
        }
    }
}
