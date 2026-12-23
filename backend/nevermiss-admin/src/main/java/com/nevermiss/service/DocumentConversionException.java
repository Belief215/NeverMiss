package com.nevermiss.service;

/**
 * 文档格式转换失败（源文件不可用、格式不支持、转换进程异常等）。
 *
 * <p>统一为受检失败路径，避免把进程或存储层的内部异常暴露给调用方。
 */
public class DocumentConversionException extends RuntimeException {

    public DocumentConversionException(String message) {
        super(message);
    }

    public DocumentConversionException(String message, Throwable cause) {
        super(message, cause);
    }
}
