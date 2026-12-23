package com.nevermiss.model.vo;

import com.nevermiss.common.enums.PlatformType;
import lombok.Data;

import java.util.List;

@Data
public class UrgentTaskVO {
    private Long id;
    private String title;
    private PlatformType platform; // 平台：企业微信/飞书
    private String timeText; // 前端直接展示的文字，比如 "仅剩 2 小时" 或 "今天 17:00"
    private String group; // 来源群聊
    private List<String> owners; //责任人名字列表，前端截取第一个字做头像
}