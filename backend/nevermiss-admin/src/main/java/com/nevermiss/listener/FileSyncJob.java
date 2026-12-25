package com.nevermiss.listener;

import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.SysFileService;
import com.nevermiss.service.model.DownloadedFileResource;
import com.nevermiss.service.model.ObjectStorageResult;
import com.nevermiss.service.resource.PlatformResourceDownloaderRegistry;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.List;

/**
 * 跨平台文件资产同步引擎。
 *
 * <p>通过 {@link PlatformResourceDownloaderRegistry} 按 {@code sys_file.platform_type}
 * 动态路由平台下载器，并以平台 slug 组织 MinIO 对象存储隔离目录。
 */
@Component
public class FileSyncJob {
    private static final DateTimeFormatter DATE_FORMATTER = DateTimeFormatter.BASIC_ISO_DATE;

    @Autowired
    private SysFileService sysFileService;

    @Autowired
    private PlatformResourceDownloaderRegistry resourceDownloaderRegistry;

    @Autowired
    private MinioStorageService minioStorageService;

    @Scheduled(fixedDelay = 60000)
    public void syncPendingFiles() {
        List<Integer> supportedPlatforms = resourceDownloaderRegistry.supportedPlatformCodes();
        if (supportedPlatforms.isEmpty()) {
            return;
        }
        List<SysFile> pendingFiles = sysFileService.listPendingSyncFiles(20, supportedPlatforms);

        for (SysFile pendingFile : pendingFiles) {
            if (!resourceDownloaderRegistry.supports(pendingFile.getPlatformType())) {
                continue;
            }
            try {
                sysFileService.markSyncing(pendingFile.getId());

                try (DownloadedFileResource resource = resourceDownloaderRegistry.downloadResource(pendingFile)) {
                    String objectName = buildObjectName(pendingFile, resource.getFileName());

                    ObjectStorageResult result = minioStorageService.upload(
                            objectName,
                            resource.getInputStream(),
                            resource.getContentLength(),
                            resource.getContentType()
                    );
                    if (result.objectSize() <= 0) {
                        throw new IllegalStateException("平台文件资源为空，未同步文件内容");
                    }

                    sysFileService.markSyncSuccess(
                            pendingFile.getId(),
                            result.storagePath(),
                            result.accessUrl(),
                            result.objectSize()
                    );
                }
            } catch (Exception e) {
                sysFileService.markSyncFailed(pendingFile.getId());
            }
        }
    }

    /**
     * 标准多平台多租户对象路径: {platformSlug}/{tenantId}/{groupId}/{YYYYMMDD}/{messageId}-{fileName}
     */
    String buildObjectName(SysFile sysFile, String fileName) {
        String platformSlug = sanitizePathSegment(PlatformType.slugOf(sysFile.getPlatformType()), "unknown");
        String tenantId = sanitizePathSegment(sysFile.getTenantId(), "tenant");
        String groupId = sysFile.getGroupId() == null ? "group" : String.valueOf(sysFile.getGroupId());
        String datePath = LocalDate.now().format(DATE_FORMATTER);
        String safeFileName = sanitizeFileName(fileName);
        return platformSlug + "/" + tenantId + "/" + groupId + "/" + datePath + "/" + sysFile.getMessageId() + "-" + safeFileName;
    }

    private String sanitizePathSegment(String value, String fallback) {
        if (value == null || value.isBlank()) {
            return fallback;
        }
        return value.replaceAll("[^a-zA-Z0-9._-]", "_");
    }

    private String sanitizeFileName(String fileName) {
        if (fileName == null || fileName.isBlank()) {
            return "resource.bin";
        }
        return fileName.replaceAll("[\\\\/:*?\"<>|]", "_");
    }
}
