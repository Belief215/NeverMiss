package com.nevermiss.service.document;

import com.nevermiss.service.DocumentConversionException;

import java.util.List;

/**
 * 文档转换<b>引擎</b>契约。
 *
 * <p>与 {@link com.nevermiss.service.DocumentConversionService} 的分工：
 * <ul>
 *   <li>本接口只负责「把一种格式的字节变成另一种格式的字节」——无鉴权、无存储、无落库。</li>
 *   <li>{@code DocumentConversionService} 负责编排：可见范围校验、存储、落库。</li>
 * </ul>
 *
 * <p>分离的目的：转换引擎是**可替换组件**。当前实现基于本地 LibreOffice（约 500MB、
 * 需独立进程隔离）；将来若改为云端转换服务或纯 Java 实现，只需替换本接口的实现，
 * 编排与安全逻辑不变。
 *
 * <p>见 {@code docs/specs/Assistant_Document_Generation.md} G4。
 */
public interface DocumentConverter {

    /** 本引擎支持的转换目标格式。 */
    List<String> supportedTargets();

    /** 引擎是否可用（如依赖的可执行程序是否存在）。 */
    boolean isAvailable();

    /**
     * 执行转换。
     *
     * @param sourceName 源文件名（用于判定输入格式），由调用方保证可信
     * @param source     源文件字节
     * @param target     目标格式，须在 {@link #supportedTargets()} 内
     * @return 转换后的字节
     * @throws DocumentConversionException 转换失败
     */
    byte[] convert(String sourceName, byte[] source, String target);
}
