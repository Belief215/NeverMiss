package com.nevermiss.model.entity;

import lombok.Data;

import java.time.LocalDateTime;
import java.util.List;

@Data
public class HistoryTask {
    private Long id;
    private String itemType;
    private String title;
    private String content;
    private String priority;
    private List<String> owners;
    private LocalDateTime dueTime;
    private List<AiMessageItem> sourceMessages;
}
