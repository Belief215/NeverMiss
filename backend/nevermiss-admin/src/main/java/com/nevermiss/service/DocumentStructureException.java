package com.nevermiss.service;

/**
 * 文档结构提取失败（格式不支持、文件损坏、超出安全阈值等）。
 *
 * <p>声明为受检失败路径，便于调用方转成明确的用户可见提示，
 * 而不是把底层异常暴露出去。
 */
public class DocumentStructureException extends RuntimeException {

    public DocumentStructureException(String message) {
        super(message);
    }

    public DocumentStructureException(String message, Throwable cause) {
        super(message, cause);
    }
}
