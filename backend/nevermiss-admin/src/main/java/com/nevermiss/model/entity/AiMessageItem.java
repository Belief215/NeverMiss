package com.nevermiss.model.entity;

import lombok.Data;

@Data
public class AiMessageItem {
    private String msgId;
    private String time;
    private String senderName;
    private String messageType;
    private String content;
    private String imageKey;
    private String fileKey;
    private String fileName;
    private String parentId;
}
