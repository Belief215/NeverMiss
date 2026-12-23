package com.nevermiss.common;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;


/**@RestControllerAdvice = @ControllerAdvice + @ResponseBody
 * @ControllerAdvice： 对所有 Controller 进行统一增强，添加全局的异常处理逻辑，用人话说就是在controller 层进行统一处理，比如统一处理异常，统一返回格式等等。
 * @ResponseBody： 将返回值转为 JSON
 */
@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);


    @ExceptionHandler(BusinessException.class) // 处理业务异常，一句话总结，当发生某种异常时，执行这个方法，
    public Result handleBusinessException(BusinessException e) {
        return Result.error(e.getCode(), e.getMessage());
    }
    // 保底异常
    /**
     * 请求参数缺失/类型错误：回显 Spring 的原始消息会泄漏方法签名与参数类型，
     * 因此改为固定文案，并只记录到服务端日志。
     */
    @ExceptionHandler(MissingServletRequestParameterException.class)
    public Result handleMissingParam(MissingServletRequestParameterException e) {
        log.warn("missing request parameter: {}", e.getParameterName());
        return Result.error(400, "请求参数缺失或不合法");
    }

    /**
     * `@Valid` / `@NotBlank` / `@Size` 等校验失败。
     *
     * 缺少这个处理器时，这类**客户端输入问题**会落到保底分支返回 500，
     * 用户看到「服务器异常」会以为是系统故障——语义完全错了。
     * 这里统一回 400，并只把字段级细节写日志（不回显给客户端）。
     */
    @ExceptionHandler(MethodArgumentNotValidException.class)
    public Result handleValidation(MethodArgumentNotValidException e) {
        String detail = e.getBindingResult().getFieldErrors().stream()
                .map(error -> error.getField() + ": " + error.getDefaultMessage())
                .collect(java.util.stream.Collectors.joining("; "));
        log.warn("request validation failed: {}", detail);
        return Result.error(400, "请求参数不合法");
    }

    /**
     * 保底异常。原始 message 只进日志——直接回显会暴露内部实现，
     * 且对调用方没有可操作价值。
     */
    @ExceptionHandler(Exception.class)
    public Result handleOther(Exception e) {
        log.error("unhandled exception", e);
        return Result.error("服务器异常，请稍后重试");
    }

}
