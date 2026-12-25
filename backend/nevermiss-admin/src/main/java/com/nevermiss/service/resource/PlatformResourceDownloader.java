package com.nevermiss.service.resource;

import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.service.model.DownloadedFileResource;

/**
 * 跨平台文件/图片资源下载策略接口。
 *
 * <p>每个需要从外部平台拉取二进制附件的适配对象实现本接口并声明
 * {@link #supportedPlatform()}，由 {@link PlatformResourceDownloaderRegistry}
 * 按 {@code sys_file.platform_type} 路由，彻底解耦 {@code FileSyncJob} 对飞书的硬绑定。
 */
public interface PlatformResourceDownloader {

    PlatformType supportedPlatform();

    DownloadedFileResource downloadResource(SysFile sysFile);
}
