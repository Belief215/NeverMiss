package com.nevermiss.model.dto;

import com.nevermiss.model.entity.AiMessageItem;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.HistoryTask;
import lombok.Data;

import java.util.List;

// 1. 发送给 Python FastAPI 的总包
@Data
public class AiBatchRequestDTO {
    private Long groupId;// 群聊ID
    private String tenantId;
    private String batchId;
    private String protocolVersion;
    private String asOf;
    private String timezone;
    private Integer attempt;
    private List<AiMessageItem> messages; // 这个群里的消息列表
    private List<HistoryTask> extractedItems; // 已经提取但是没有被标记完成的历史任务
}