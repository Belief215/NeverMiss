package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.Result;
import com.nevermiss.ingestion.webhook.WebhookSignatureVerifier;
import com.nevermiss.model.vo.webhook.WebhookInboundAckVO;
import com.nevermiss.service.WebhookSourceService;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 通用入站 Webhook 接收端点（Fail-closed HMAC-SHA256 签名校验，直接返回标准 HTTP 状态码）。
 */
@RestController
@RequestMapping("/webhooks/inbound")
public class WebhookInboundController {

    private final WebhookSourceService webhookSourceService;

    public WebhookInboundController(WebhookSourceService webhookSourceService) {
        this.webhookSourceService = webhookSourceService;
    }

    @PostMapping(value = "/{sourceKey}", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<Result<WebhookInboundAckVO>> ingest(
            @PathVariable String sourceKey,
            @RequestHeader(value = WebhookSignatureVerifier.HEADER_TIMESTAMP, required = false) String timestamp,
            @RequestHeader(value = WebhookSignatureVerifier.HEADER_SIGNATURE, required = false) String signature,
            @RequestBody(required = false) byte[] rawBody
    ) {
        try {
            WebhookInboundAckVO ack = webhookSourceService.ingest(sourceKey, timestamp, signature, rawBody);
            return ResponseEntity.ok(Result.success(ack));
        } catch (BusinessException ex) {
            HttpStatus status = HttpStatus.resolve(ex.getCode());
            if (status == null) {
                status = HttpStatus.BAD_REQUEST;
            }
            return ResponseEntity.status(status).body(Result.error(status.value(), ex.getMessage()));
        }
    }
}
