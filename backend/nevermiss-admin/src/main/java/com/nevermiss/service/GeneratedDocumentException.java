package com.nevermiss.service;

/**
 * 生成物的用户侧管理失败（不存在、不属于当前账号、存储删除失败等）。
 *
 * <p>「不属于当前账号」与「不存在」刻意用同一类异常、同一文案——
 * 若区分开，攻击者可用它探测某个 ID 是否真实存在，
 * 从而枚举出别人生成物的 ID。这与会话删除的 404 语义保持一致。
 */
public class GeneratedDocumentException extends RuntimeException {

    public GeneratedDocumentException(String message) {
        super(message);
    }

    public GeneratedDocumentException(String message, Throwable cause) {
        super(message, cause);
    }
}
