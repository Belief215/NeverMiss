package com.nevermiss.model.dto;

import lombok.Data;

import java.util.List;

@Data
public class DailySummaryItemDTO {

    private Long id;

    private Long groupId;

    private String groupName;

    private String itemType;

    private String title;

    private String content;

    private String priority;

    private String dueTime;

    private List<String> owners;

    private Integer status;

    private String tag;

    private Integer fileCount;

    private Integer importancePercentage;

    private String createdAt;
}
