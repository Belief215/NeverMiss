package com.nevermiss.service.impl;

import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.mapper.GeneratedDocumentMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.vo.GeneratedDocumentVO;
import com.nevermiss.service.DocumentConversionException;
import com.nevermiss.service.DocumentConversionService;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.document.DocumentConverter;
import com.nevermiss.service.model.ObjectStorageResult;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Locale;

/**
 * 文档转换编排。
 *
 * <p>只做四件事：<b>校验范围 → 取字节 → 交给转换引擎 → 存储并落库</b>。
 * 真正的转换逻辑在 {@link DocumentConverter} 实现里，因此引擎可替换
 * （见 {@code docs/specs/Assistant_Document_Generation.md} G4）。
 *
 * <p>安全约束集中在此层：源文件归属、目标格式白名单、输出校验与落库。
 */
@Service
public class DocumentConversionServiceImpl implements DocumentConversionService {

    private static final Logger log = LoggerFactory.getLogger(DocumentConversionServiceImpl.class);

    /** 转换输出大小上限，防止异常输入撑爆存储。 */
    private static final long MAX_OUTPUT_BYTES = 50L * 1024 * 1024;

    @Autowired
    private SysFileMapper sysFileMapper;
    @Autowired
    private GeneratedDocumentMapper generatedDocumentMapper;
    @Autowired
    private MinioStorageService minioStorageService;
    @Autowired
    private DocumentConverter documentConverter;

    @Override
    public GeneratedDocumentVO convert(Long accountId, List<Long> groupIds, Long sourceFileId, String targetFormat) {
        String target = normalizeTarget(targetFormat);

        SysFile source = sysFileMapper.selectById(sourceFileId);
        if (source == null || source.getGroupId() == null
                || groupIds == null || !groupIds.contains(source.getGroupId())) {
            throw new DocumentConversionException("源文件不属于当前账号的可见范围");
        }
        if (source.getStoragePath() == null || source.getStoragePath().isBlank()) {
            throw new DocumentConversionException("源文件尚未同步到存储");
        }

        byte[] sourceBytes;
        try (InputStream in = minioStorageService.download(source.getStoragePath())) {
            sourceBytes = in.readAllBytes();
        } catch (IOException e) {
            throw new DocumentConversionException("读取源文件失败", e);
        }

        // 引擎不可用时（开关关闭或依赖缺失）给出明确提示，
        // 而不是让用户看到底层的进程异常
        if (!documentConverter.isAvailable()) {
            throw new DocumentConversionException("当前部署未启用文档转换能力");
        }

        byte[] converted = documentConverter.convert(source.getFileName(), sourceBytes, target);
        verifyOutput(converted, target);

        String fileName = buildFileName(source.getFileName(), target);
        String objectName = "generated/" + accountId + "/" + System.currentTimeMillis() + "-" + fileName;

        ObjectStorageResult uploaded;
        try (InputStream in = new ByteArrayInputStream(converted)) {
            uploaded = minioStorageService.upload(objectName, in, converted.length, null);
        } catch (IOException e) {
            throw new DocumentConversionException("保存转换结果失败", e);
        }
        if (uploaded.objectSize() <= 0) {
            throw new DocumentConversionException("转换结果为空");
        }

        GeneratedDocument entity = new GeneratedDocument();
        entity.setAccountId(accountId);
        entity.setGroupId(source.getGroupId());
        entity.setSourceType(GeneratedDocument.SOURCE_CONVERT);
        entity.setSourceFileId(source.getId());
        entity.setFileName(fileName);
        entity.setKind(target);
        entity.setStoragePath(uploaded.storagePath());
        entity.setFileSize(uploaded.objectSize());
        entity.setCreatedAt(LocalDateTime.now());
        generatedDocumentMapper.insert(entity);

        GeneratedDocumentVO vo = new GeneratedDocumentVO();
        vo.setId(String.valueOf(entity.getId()));
        vo.setFileName(fileName);
        vo.setKind(target);
        vo.setFileSize(uploaded.objectSize());
        vo.setDownloadUrl(minioStorageService.generatePresignedGetUrl(uploaded.storagePath()));
        return vo;
    }

    // ---------- 校验 ----------

    private void verifyOutput(byte[] bytes, String target) {
        if (bytes == null || bytes.length == 0) {
            throw new DocumentConversionException("转换结果为空");
        }
        if (bytes.length > MAX_OUTPUT_BYTES) {
            throw new DocumentConversionException("转换结果超出大小上限");
        }
        // PDF 必须带 %PDF 魔数：避免把错误页或空壳当成功交付
        if ("pdf".equals(target)
                && (bytes.length < 4 || bytes[0] != '%' || bytes[1] != 'P'
                    || bytes[2] != 'D' || bytes[3] != 'F')) {
            throw new DocumentConversionException("转换结果不是有效 PDF");
        }
    }

    private String normalizeTarget(String raw) {
        String target = raw == null ? "" : raw.trim().toLowerCase(Locale.ROOT);
        if (!SUPPORTED_TARGETS.contains(target)) {
            throw new DocumentConversionException("不支持转换到该格式：" + raw);
        }
        return target;
    }

    /** 输出名由源文件名派生并消毒，模型不参与。 */
    private String buildFileName(String sourceName, String target) {
        String base = sourceName == null ? "" : sourceName;
        int dot = base.lastIndexOf('.');
        if (dot > 0) {
            base = base.substring(0, dot);
        }
        base = base.replaceAll("[^\\p{IsHan}A-Za-z0-9._-]", "_");
        if (base.isBlank()) {
            base = "converted";
        }
        if (base.length() > 180) {
            base = base.substring(0, 180);
        }
        return base + "." + target;
    }
}
