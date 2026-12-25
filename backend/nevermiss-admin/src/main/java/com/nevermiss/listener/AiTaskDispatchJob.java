package com.nevermiss.listener;

import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.entity.AiMessageItem;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.HistoryTask;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.service.AiBatchService;
import com.nevermiss.service.AiHttpClientService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.model.AiBatchClaim;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.RejectedExecutionException;
import java.util.stream.Collectors;

/**
 * AI 任务调度引擎
 * 职责：
 * 充当缓冲地带，解决“飞书推消息极快”与“AI处理极慢”的速度不匹配问题。
 * 定时收割未处理的消息，按群组打包，组装上下文。
 * 将组装好的多模态数据包，异步派发给 Python FastAPI 引擎。
 */
@Component
public class AiTaskDispatchJob {

    private static final int HISTORY_TASK_LIMIT_PER_GROUP = 30;

    @Autowired
    private GroupService groupService;

    @Autowired
    private AiBatchService aiBatchService;

    @Autowired
    private AiHttpClientService aiHttpClientService;

    /**
     * 时间片调度：每 30 秒执行一次“收割”
     * （生产环境如果群聊极度活跃，可适当缩短；如果为了省 Token，可延长至 3-5 分钟攒大波消息）
     */
    @Scheduled(fixedRate = 30000)
    public void dispatchPendingMessages() {
        // 【捞取数据】从 MySQL (raw_message) 获取所有状态为 0 (待处理) 的消息
        List<RawMessage> pendingMessages = groupService.getPendingMessages();
        if (pendingMessages.isEmpty()) {
            return; // 没活干，直接休息，不消耗任何资源
        }
        // 【核心聚合】使用 Java 8 Stream 瞬间完成按 groupId 的分组
        // 这一步是 AI 能够理解“群聊上下文”的关键，同一群的消息必须在一个 Prompt 里喂给大模型
        Map<Long, List<RawMessage>> groupedMessages = pendingMessages.stream()
                .collect(Collectors.groupingBy(RawMessage::getGroupId));

        //【分发排队】遍历每个群组的消息包
        for (Map.Entry<Long, List<RawMessage>> entry : groupedMessages.entrySet()) {
            Long groupId = entry.getKey();
            List<RawMessage> candidates = entry.getValue();
            if (candidates == null || candidates.isEmpty() || candidates.getFirst().getTenantId() == null) {
                continue;
            }

            String batchId = UUID.randomUUID().toString();
            AiBatchClaim claim = aiBatchService.createAndClaim(
                    batchId,
                    candidates.getFirst().getTenantId(),
                    groupId,
                    candidates
            );
            if (claim == null || claim.messages() == null || claim.messages().isEmpty()) {
                continue;
            }
            List<RawMessage> groupMsgs = claim.messages();

            // 获取该群组下已经总结，但是没有完成的任务
            List<ExtractedItem> groupItems = groupService.getPendingExtractedItems(groupId, HISTORY_TASK_LIMIT_PER_GROUP);

            // 组装发给 Python 端的强类型 DTO
            AiBatchRequestDTO requestDTO = buildRequestDto(groupId, groupMsgs, groupItems);
            requestDTO.setBatchId(batchId);
            requestDTO.setProtocolVersion("1");
            requestDTO.setAttempt(1);
            aiBatchService.markContextReady(batchId);

            if (requestDTO.getExtractedItems() == null) {
                requestDTO.setExtractedItems(new java.util.ArrayList<>());
            }
            // 【异步脱壳】扔给专门的线程池去发送 HTTP 请求，绝不阻塞当前的 Scheduled 定时任务！
            try {
                aiHttpClientService.callPythonAgentAsync(requestDTO, groupMsgs);
            } catch (RejectedExecutionException rejected) {
                aiBatchService.markFailure(batchId, "EXECUTOR_REJECTED", "AI executor capacity exhausted");
            }
        }
    }

    /**
     * 将数据库里的底层实体 (RawMessage) 翻译为 AI 容易理解的数据传输对象 (DTO)
     */
    private AiBatchRequestDTO buildRequestDto(Long groupId, List<RawMessage> groupMsgs, List<ExtractedItem> groupItems) {
        AiBatchRequestDTO dto = new AiBatchRequestDTO();
        dto.setGroupId(groupId);
        // 假设同一个群的 tenantId 是一致的，直接取第一条的即可
        dto.setTenantId(groupMsgs.getFirst().getTenantId());
        List<AiMessageItem> items = groupMsgs.stream()
                .map(this::toAiMessageItem)
                .collect(Collectors.toList());
        if (groupItems != null && !groupItems.isEmpty()){
            // 历史任务注入：告诉 AI 这只是历史任务，而不是新任务
            List<HistoryTask> extractedItems = groupItems.stream().map(item -> {
                HistoryTask itemDto = new HistoryTask();
                itemDto.setId(item.getId());
                itemDto.setItemType(item.getItemType());
                itemDto.setTitle(item.getTitle());
                itemDto.setContent(item.getContent());
                itemDto.setPriority(item.getPriority());
                itemDto.setOwners(item.getOwners());
                itemDto.setDueTime(item.getDueTime());
                List<RawMessage> sourceMessages = groupService.getMessagesByMessageIds(groupId, item.getSourceMsgIds());
                itemDto.setSourceMessages(sourceMessages.stream()
                        .map(this::toAiMessageItem)
                        .collect(Collectors.toList()));
                return itemDto;
            }).collect(Collectors.toList());
            dto.setExtractedItems(extractedItems);
        }
        dto.setMessages(items);
        return dto;
    }

    private AiMessageItem toAiMessageItem(RawMessage msg) {
        AiMessageItem item = new AiMessageItem();
        item.setMsgId(msg.getMessageId());
        item.setTime(msg.getCreatedAt() == null ? null : msg.getCreatedAt().toString());
        item.setSenderName(resolveSenderName(msg.getPlatformType(), msg.getSenderOpenId()));
        item.setMessageType(msg.getMessageType());
        item.setContent(msg.getText());
        item.setImageKey(msg.getImageKey());
        item.setFileKey(msg.getFileKey());
        item.setFileName(msg.getFileName());
        item.setParentId(msg.getParentId());
        return item;
    }

    /**
     * 辅助方法：按平台类型 + OpenID 获取用户的真实姓名
     * (如果没有实名信息，则降级使用 OpenID 作为代号，防止 AI 丢失主体身份)
     */
    private String resolveSenderName(Integer platformType, String openId) {
        String name = groupService.getUserNameByOpenId(platformType, openId);
        return (name == null || name.isBlank()) ? openId : name;
    }
}
