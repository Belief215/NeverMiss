package com.nevermiss.model.dto;

import lombok.Data;

import java.time.LocalDateTime;
import java.util.List;

@Data
public class AiExtractedItemResultDTO {
    private String itemType;
    private String title;
    private String content;
    private String priority;
    private LocalDateTime dueTime;
    private String aiReasoning;
    private List<String> sourceMsgIds;
    private Integer importancePercentage;
    private String tag;
    private Integer fileCount;
    private List<String> owners;
    private Integer action;
    private Long targetId;
}
