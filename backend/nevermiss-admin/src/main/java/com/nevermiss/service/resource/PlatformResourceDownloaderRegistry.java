package com.nevermiss.service.resource;

import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.service.model.DownloadedFileResource;
import org.springframework.stereotype.Component;

import java.util.EnumMap;
import java.util.List;
import java.util.Map;

/**
 * 平台资源下载器注册中心：按 {@link PlatformType} 动态路由具体平台适配器。
 */
@Component
public class PlatformResourceDownloaderRegistry {

    private final Map<PlatformType, PlatformResourceDownloader> downloaders = new EnumMap<>(PlatformType.class);

    public PlatformResourceDownloaderRegistry(List<PlatformResourceDownloader> downloaderList) {
        if (downloaderList != null) {
            for (PlatformResourceDownloader downloader : downloaderList) {
                if (downloader != null && downloader.supportedPlatform() != null) {
                    downloaders.put(downloader.supportedPlatform(), downloader);
                }
            }
        }
    }

    public boolean supports(Integer platformTypeCode) {
        PlatformType platformType = PlatformType.fromCode(platformTypeCode);
        return platformType != null && downloaders.containsKey(platformType);
    }

    /**
     * 返回全部已注册资源下载器的平台码列表，供 {@code FileSyncJob} 在 SQL 层定向拉取待同步文件，
     * 防止不支持资源下载的平台记录（如历史 Webhook 记录）占满分页造成全局队头阻塞。
     */
    public List<Integer> supportedPlatformCodes() {
        return downloaders.keySet().stream()
                .map(PlatformType::getCode)
                .toList();
    }

    public DownloadedFileResource downloadResource(SysFile sysFile) {
        if (sysFile == null) {
            throw new IllegalArgumentException("SysFile must not be null");
        }
        PlatformType platformType = PlatformType.fromCode(sysFile.getPlatformType());
        if (platformType == null || !downloaders.containsKey(platformType)) {
            throw new IllegalArgumentException(
                    "No resource downloader registered for platformType=" + sysFile.getPlatformType());
        }
        return downloaders.get(platformType).downloadResource(sysFile);
    }
}
