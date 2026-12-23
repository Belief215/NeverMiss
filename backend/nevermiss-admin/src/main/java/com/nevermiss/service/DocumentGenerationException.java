package com.nevermiss.service;

/**
 * 文档生成失败（模板不可用、内容畸形、渲染异常等）。
 *
 * <p>把失败统一成受检路径，便于上层转成用户可见提示，
 * 而不泄漏 POI 或存储层的内部异常。
 */
public class DocumentGenerationException extends RuntimeException {

    public DocumentGenerationException(String message) {
        super(message);
    }

    public DocumentGenerationException(String message, Throwable cause) {
        super(message, cause);
    }
}
