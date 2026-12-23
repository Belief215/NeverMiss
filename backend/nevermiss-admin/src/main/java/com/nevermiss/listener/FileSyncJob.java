package com.nevermiss.listener;

import com.nevermiss.model.entity.SysFile;
import com.nevermiss.service.FeishuResourceDownloadService;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.SysFileService;
import com.nevermiss.service.model.DownloadedFileResource;
import com.nevermiss.service.model.ObjectStorageResult;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.List;

/**
 * 跨云文件资产同步引擎 (重装搬运工)
 * 职责：
 * 扫描数据库中 "待下载" 的文件元数据。
 * 从飞书服务器拉取二进制文件流。
 * 将文件流无缝对接到私有化 MinIO 对象存储，实现资产的本地化沉淀。
 * 维护多租户安全隔离的云端目录结构。
 */
@Component
public class FileSyncJob {
    // 日期格式化
    private static final DateTimeFormatter DATE_FORMATTER = DateTimeFormatter.BASIC_ISO_DATE;

    @Autowired
    private SysFileService sysFileService;

    @Autowired
    private FeishuResourceDownloadService feishuResourceDownloadService;

    @Autowired
    private MinioStorageService minioStorageService;

    /**
     * 架构亮点：使用 fixedDelay 而非 fixedRate
     * 保证上一批大文件彻底转存完毕后，再等待 60 秒执行下一次。
     * 防止网络极差时，下载任务堆积导致应用服务器内存被撑爆 (OOM)。
     */
    @Scheduled(fixedDelay = 60000)
    public void syncPendingFiles() {
        //获取待同步文件（每次限量 20 个，平滑处理，削峰填谷）
        List<SysFile> pendingFiles = sysFileService.listPendingSyncFiles(20);

        for (SysFile pendingFile : pendingFiles) {
            try {
                //状态机预占：将状态改为 "同步中"，防止集群多节点重复下载同一文件
                sysFileService.markSyncing(pendingFile.getId());

                // 架构亮点：流式直传 (Try-with-resources)
                // feishuResourceDownloadService 应该返回的是 InputStream，
                // 我们不把文件全加载到内存，而是直接把这根 "水管" 接到 MinIO 的上传口，极大地节省了服务器内存！
                try (DownloadedFileResource resource = feishuResourceDownloadService.downloadResource(pendingFile)) {

                    // 构建 S3 标准的多租户隔离对象路径
                    String objectName = buildObjectName(pendingFile, resource.getFileName());

                    // 执行 MinIO 流式上传
                    ObjectStorageResult result = minioStorageService.upload(
                            objectName,
                            resource.getInputStream(),
                            resource.getContentLength(),
                            resource.getContentType()
                    );
                    if (result.objectSize() <= 0) {
                        throw new IllegalStateException("飞书资源为空，未同步文件内容");
                    }

                    // 落库更新：保存 MinIO 返回的永久访问链接，并将状态改为 "已完成"
                    sysFileService.markSyncSuccess(pendingFile.getId(), result.storagePath(), result.accessUrl(), result.objectSize());
                }
            } catch (Exception e) {
                // 容错兜底：发生网络波动或飞书接口限流时，标记为失败。
                // 配合重试次数限制，后续可再次捞起重试。
                sysFileService.markSyncFailed(pendingFile.getId());
            }
        }
    }

    /**
     * 架构规范：构建标准 SaaS 对象存储路径 (Object Key)
     * 格式: feishu/{tenantId}/{groupId}/{YYYYMMDD}/{messageId}-{fileName}
     * 优势:
     * 1. 物理隔离：不同租户、群组的数据完全分开，方便日后按租户统计容量计费或进行数据合规销毁。
     * 2. 避免冲突：即便同名文件，加上 messageId 也能保证绝对唯一。
     */
    private String buildObjectName(SysFile sysFile, String fileName) {
        String tenantId = sanitizePathSegment(sysFile.getTenantId(), "tenant");
        String groupId = sysFile.getGroupId() == null ? "group" : String.valueOf(sysFile.getGroupId());
        String datePath = LocalDate.now().format(DATE_FORMATTER);
        String safeFileName = sanitizeFileName(fileName);
        //TODO: 后面接入其他平台的资源，这里先写死飞书
        return "feishu/" + tenantId + "/" + groupId + "/" + datePath + "/" + sysFile.getMessageId() + "-" + safeFileName;
    }

    /**
     * 安全防御：路径净化
     * 防止 "路径穿越" 攻击 (Directory Traversal, 如 ../../../etc/passwd)
     */
    private String sanitizePathSegment(String value, String fallback) {
        if (value == null || value.isBlank()) {
            return fallback;
        }
        // 只允许字母、数字、点、下划线、中划线，其余全部替换为 "_"
        return value.replaceAll("[^a-zA-Z0-9._-]", "_");
    }

    /**
     * 安全防御：文件名净化
     * 剔除 Windows/Linux 文件系统和 HTTP 协议中不支持的非法字符，保证 URL 访问的安全性和合法性。
     */
    private String sanitizeFileName(String fileName) {
        if (fileName == null || fileName.isBlank()) {
            return "resource.bin"; // 兜底处理无后缀的纯二进制流
        }
        return fileName.replaceAll("[\\\\/:*?\"<>|]", "_");
    }
}
