package com.nevermiss.common.enums;

import lombok.Getter;

@Getter
public enum InsightFilterType {

    ALL("全部"),
    DEADLINE("截止日期"),
    TASK("任务"),
    URGENT("紧急"),
    FILE("交付物"),
    SCHEDULE("日程");

    private final String desc;

    InsightFilterType(String desc) {
        this.desc = desc;
    }

}