package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.Result;
import com.nevermiss.config.WebhookIngestionProperties;
import com.nevermiss.ingestion.webhook.WebhookSignatureVerifier;
import com.nevermiss.model.vo.webhook.WebhookInboundAckVO;
import com.nevermiss.service.WebhookSourceService;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;

/**
 * 通用入站 Webhook 接收端点（体积前置限长读取 + Fail-closed HMAC-SHA256 签名校验，直接返回标准 HTTP 状态码）。
 *
 * <p>为避免未鉴权超大请求体在进入业务前被 {@code @RequestBody byte[]} 全量缓冲撑爆 JVM 堆内存，
 * 本端点直接读取 {@link HttpServletRequest} 字节流：先按 {@code Content-Length} 快速拒收（0 字节读取），
 * 再对分块传输（chunked）或虚报长度的流执行有界分片读取，一旦累计超过 {@code maxPayloadBytes} 立即中断并返回 HTTP 413。
 */
@RestController
@RequestMapping("/webhooks/inbound")
public class WebhookInboundController {

    private static final int READ_BUFFER_BYTES = 8192;

    private final WebhookSourceService webhookSourceService;
    private final WebhookIngestionProperties properties;

    public WebhookInboundController(
            WebhookSourceService webhookSourceService,
            WebhookIngestionProperties properties
    ) {
        this.webhookSourceService = webhookSourceService;
        this.properties = properties;
    }

    @PostMapping(value = "/{sourceKey}", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<Result<WebhookInboundAckVO>> ingest(
            @PathVariable String sourceKey,
            @RequestHeader(value = WebhookSignatureVerifier.HEADER_TIMESTAMP, required = false) String timestamp,
            @RequestHeader(value = WebhookSignatureVerifier.HEADER_SIGNATURE, required = false) String signature,
            HttpServletRequest request
    ) {
        try {
            if (!properties.isEnabled()) {
                throw new BusinessException(HttpStatus.FORBIDDEN.value(), "Webhook 入站通道已关闭");
            }
            int maxPayloadBytes = Math.max(1, properties.getMaxPayloadBytes());
            long declaredLength = resolveDeclaredContentLength(request);
            if (declaredLength > maxPayloadBytes) {
                throw new BusinessException(HttpStatus.PAYLOAD_TOO_LARGE.value(), "Webhook 请求体超过最大限制");
            }
            byte[] rawBody = readBoundedBody(request.getInputStream(), maxPayloadBytes);
            WebhookInboundAckVO ack = webhookSourceService.ingest(sourceKey, timestamp, signature, rawBody);
            return ResponseEntity.ok(Result.success(ack));
        } catch (BusinessException ex) {
            HttpStatus status = HttpStatus.resolve(ex.getCode());
            if (status == null) {
                status = HttpStatus.BAD_REQUEST;
            }
            return ResponseEntity.status(status).body(Result.error(status.value(), ex.getMessage()));
        } catch (IOException ex) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(Result.error(HttpStatus.BAD_REQUEST.value(), "读取 Webhook 请求体失败"));
        }
    }

    static long resolveDeclaredContentLength(HttpServletRequest request) {
        if (request == null) {
            return -1L;
        }
        long servletLength = request.getContentLengthLong();
        String header = request.getHeader("Content-Length");
        if (header != null && !header.isBlank()) {
            try {
                return Math.max(servletLength, Long.parseLong(header.trim()));
            } catch (NumberFormatException ignored) {
                return servletLength;
            }
        }
        return servletLength;
    }

    static byte[] readBoundedBody(InputStream inputStream, int maxBytes) throws IOException {
        if (inputStream == null) {
            return new byte[0];
        }
        int chunkSize = Math.min(READ_BUFFER_BYTES, Math.max(1, maxBytes));
        byte[] buffer = new byte[chunkSize];
        ByteArrayOutputStream out = new ByteArrayOutputStream(Math.min(4096, Math.max(64, maxBytes)));
        int totalRead = 0;
        int n;
        while ((n = inputStream.read(buffer)) != -1) {
            totalRead += n;
            if (totalRead > maxBytes) {
                throw new BusinessException(HttpStatus.PAYLOAD_TOO_LARGE.value(), "Webhook 请求体超过最大限制");
            }
            out.write(buffer, 0, n);
        }
        return out.toByteArray();
    }
}
