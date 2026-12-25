package com.nevermiss.service.impl;

import cn.hutool.http.ContentType;
import cn.hutool.json.JSONObject;
import cn.hutool.json.JSONUtil;
import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.service.FeishuResourceDownloadService;
import com.nevermiss.service.model.DownloadedFileResource;
import com.nevermiss.service.resource.PlatformResourceDownloader;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;

/**
 * 飞书 OpenAPI 资源流式下载引擎 (超级抽水机)
 * 职责：
 * 安全、合规地向飞书服务器请求获取群文件/图片的二进制流。
 * 维护和自动续期飞书 Tenant Access Token (租户凭证)。
 * 采用零拷贝/极低内存的 InputStream 管道模式，支撑超大文件的极速穿透。
 */
@Service
public class FeishuResourceDownloadServiceImpl implements FeishuResourceDownloadService, PlatformResourceDownloader {

    @Override
    public PlatformType supportedPlatform() {
        return PlatformType.FEISHU;
    }

    private static final String FEISHU_API_BASE = "https://open.feishu.cn";
    //飞书自建应用获取内部租户凭证的固定路由
    private static final String TENANT_TOKEN_PATH = "/open-apis/auth/v3/tenant_access_token/internal";

    // 架构亮点：复用 Java 11+ 原生的高性能 HttpClient
    //它是线程安全的，全局单例即可，避免了频繁创建连接池的开销
    private final HttpClient httpClient = HttpClient.newBuilder().build();
    @Value("${feishu.app-id}")
    private String appId;

    @Value("${feishu.app-secret}")
    private String appSecret;
    // 性能优化：Token 本地缓存
    // volatile 保证多线程下的内存可见性，防止并发下的缓存不一致
    private volatile String cachedTenantAccessToken;
    private volatile Instant tokenExpiresAt = Instant.EPOCH;

    /**
     * 核心水泵：将飞书文件转化为本地可用的 InputStream 数据流
     */
    @Override
    public DownloadedFileResource downloadResource(SysFile sysFile) {
        // 平台校验防呆
        if (sysFile.getPlatformType() == null || sysFile.getPlatformType() != 1) {
            throw new IllegalArgumentException("Only Feishu resources are supported in the current sync job");
        }
        // 飞书的 API 很傲娇，图片和普通文件参数名不一样，这里做抹平处理
        String resourceType = resolveResourceType(sysFile);
        String messageId = resolveMessageId(sysFile);
        String resourceKey = resolveResourceKey(sysFile, resourceType);

        // 构建严格符合飞书规范的下载 URL
        String requestUrl = FEISHU_API_BASE + "/open-apis/im/v1/messages/"
                + messageId
                + "/resources/"
                + resourceKey
                + "?type="
                + encodeQueryParam(resourceType);

        try {
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create(requestUrl))
                    .timeout(Duration.ofSeconds(30))
                    // 动态注入带鉴权的 Bearer Token
                    .header("Authorization", "Bearer " + getTenantAccessToken())
                    .GET()
                    .build();

            // 内存防爆核心：BodyHandlers.ofInputStream()
            // 绝不将 response 转为 byte[] 或是 String，而是仅仅拿到 HTTP 响应的 TCP Socket 输入流！
            // 把抽水机的管子递给调用方 (FileSyncJob)，让它去慢慢抽，不占咱们当前线程的内存。
            HttpResponse<InputStream> response = httpClient.send(request, HttpResponse.BodyHandlers.ofInputStream());

            // 异常拦截与溯源
            if (response.statusCode() < 200 || response.statusCode() >= 300) {
                try (InputStream errorStream = response.body()) {
                    String errorBody = new String(errorStream.readAllBytes(), StandardCharsets.UTF_8);
                    throw new IllegalStateException("Feishu resource download failed, status=" + response.statusCode() + ", body=" + errorBody);
                }
            }

            // 提取飞书在 Header 里告诉我们的文件元数据
            String contentType = response.headers().firstValue("Content-Type").orElse("application/octet-stream");
            long contentLength = parseContentLength(response.headers().firstValue("Content-Length"));
            String fileName = sysFile.getFileName();
            if (fileName == null || fileName.isBlank()) {
                fileName = defaultFileName(sysFile, resourceType);
            }

            // 包装后送往下一站：对象存储
            return new DownloadedFileResource(response.body(), contentLength, contentType, fileName);
        } catch (Exception e) {
            throw new IllegalStateException("Failed to download Feishu resource for sysFileId=" + sysFile.getId(), e);
        }
    }

    /**
     * 获取 Token 的核心方法
     */
    private synchronized String getTenantAccessToken() throws IOException, InterruptedException {
        // 如果 Token 还没过期，直接走本地内存，省掉一次极其耗时的网络请求！
        if (cachedTenantAccessToken != null && Instant.now().isBefore(tokenExpiresAt)) {
            return cachedTenantAccessToken;
        }

        // Token 过期或初次启动，向飞书发起认证请求
        JSONObject body = new JSONObject();
        body.set("app_id", appId);
        body.set("app_secret", appSecret);

        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(FEISHU_API_BASE + TENANT_TOKEN_PATH))
                .timeout(Duration.ofSeconds(15))
                .header("Content-Type", ContentType.JSON.toString())
                .POST(HttpRequest.BodyPublishers.ofString(JSONUtil.toJsonStr(body)))
                .build();

        HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString());
        String responseText = response.body();

        if (response.statusCode() < 200 || response.statusCode() >= 300) {
            throw new IllegalStateException("Failed to get Feishu tenant access token, status=" + response.statusCode() + ", body=" + responseText);
        }

        JSONObject jsonResponse = JSONUtil.parseObj(responseText);
        int code = jsonResponse.getInt("code", -1);
        if (code != 0) {
            throw new IllegalStateException("Failed to get Feishu tenant access token: " + responseText);
        }

        // 缓存成功拿到的 Token
        cachedTenantAccessToken = jsonResponse.getStr("tenant_access_token");
        int expireSeconds = jsonResponse.getInt("expire", 7200);

        //架构细节：防止时间差带来的坑，强行让 Token 提前 2 分钟失效，保证取出的 Token 绝对可用
        tokenExpiresAt = Instant.now().plusSeconds(Math.max(60, expireSeconds - 120L));

        return cachedTenantAccessToken;
    }

    //根据文件对象的文件类型，返回对应的资源类型
    private String resolveResourceType(SysFile sysFile) {
        if ("image".equalsIgnoreCase(sysFile.getFileType())) {
            return "image";
        }
        if ("file".equalsIgnoreCase(sysFile.getFileType())) {
            return "file"; // 包含普通文件、视频、压缩包等
        }
        throw new IllegalArgumentException("Unsupported Feishu resource type: " + sysFile.getFileType());
    }

    private String resolveMessageId(SysFile sysFile) {
        if (sysFile.getMessageId() == null || sysFile.getMessageId().isBlank()) {
            throw new IllegalArgumentException("Missing messageId for sysFileId=" + sysFile.getId());
        }
        return sysFile.getMessageId();
    }

    //根据文件对象和资源类型，返回对应的资源 Key
    private String resolveResourceKey(SysFile sysFile, String resourceType) {
        if ("image".equals(resourceType)) {
            if (sysFile.getImageKey() == null || sysFile.getImageKey().isBlank()) {
                throw new IllegalArgumentException("Missing imageKey for sysFileId=" + sysFile.getId());
            }
            return sysFile.getImageKey();
        }

        if (sysFile.getFileKey() == null || sysFile.getFileKey().isBlank()) {
            throw new IllegalArgumentException("Missing fileKey for sysFileId=" + sysFile.getId());
        }
        return sysFile.getFileKey();
    }

    // 尝试解析 Content-Length 头
    private long parseContentLength(Optional<String> headerValue) {
        if (headerValue.isEmpty()) {
            return -1L;
        }
        try {
            return Long.parseLong(headerValue.get());
        } catch (NumberFormatException e) {
            return -1L;
        }
    }

    /**
     * 兜底命名策略，防止文件上传云端后变成无格式的鬼样子
     */
    private String defaultFileName(SysFile sysFile, String resourceType) {
        String suffix = "image".equals(resourceType) ? ".bin" : ".dat";
        return sysFile.getMessageId() + suffix;
    }

    /**
     * URL 安全编码，防止中文文件名或特殊符号导致 HTTP 400 异常
     */
    private String encodeQueryParam(String value) {
        return java.net.URLEncoder.encode(value, StandardCharsets.UTF_8);
    }
}
