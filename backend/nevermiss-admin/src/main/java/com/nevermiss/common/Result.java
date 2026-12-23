package com.nevermiss.common;

import lombok.Data;

@Data
public class Result<T> {
    private Integer code; //编码 200成功，0失败
    private String msg; // 错误信息
    private T data;//信息数据


    public static Result success() {
        Result result = new Result();
        result.code = 200;
        result.msg = "success";
        return result;
    }

    /**
     * | 部分                  | 含义         |
     * | ------------------- | ---------- |
     * | public static       | 普通静态方法     |
     * | `<T>`               | 声明这是一个泛型方法 |
     * | `Result<T>`         | 返回值类型      |
     * | `success(T object)` | 参数类型       |
     */

    public static <T> Result<T> success(T object){
        Result<T> result = new Result<>();
        result.data = object;
        result.code = 200;
        result.msg = "success";
        return result;
    }

    public static <T> Result<T> error(String msg) {
        Result<T> result = new Result<>();
        result.code = 500;
        result.msg = msg;
        return result;

    }
    public static <T> Result<T> error(int code, String msg) {
        Result<T> result = new Result<>();
        result.code = code;
        result.msg = msg;
        return result;

    }
}