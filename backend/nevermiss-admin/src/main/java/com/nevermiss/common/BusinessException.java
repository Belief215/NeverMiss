package com.nevermiss.common;

//自动逸出异常，继承RuntimeException
public class BusinessException extends RuntimeException {
    private int code;
    //throw new BusinessException("错误信息"); 来进行调用
    public BusinessException(String message) {
        super(message);
    }
    public BusinessException(String message, Throwable cause) {
        super(message, cause);
    }
    public BusinessException(int code, String message) {
        super(message);
        this.code = code;
    }
    public int getCode() {
        return code;
    }
}
