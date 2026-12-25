package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.webhook.WebhookSecretRotateDTO;
import com.nevermiss.model.dto.webhook.WebhookSourceCreateDTO;
import com.nevermiss.model.dto.webhook.WebhookSourceStatusUpdateDTO;
import com.nevermiss.model.vo.webhook.WebhookSourceSecretVO;
import com.nevermiss.model.vo.webhook.WebhookSourceVO;
import com.nevermiss.service.WebhookSourceService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * 通用 Webhook 来源管理接口（需主账号 JWT 鉴权）。
 */
@RestController
@RequestMapping("/group-sources/webhooks")
public class WebhookSourceController {

    private final WebhookSourceService webhookSourceService;

    public WebhookSourceController(WebhookSourceService webhookSourceService) {
        this.webhookSourceService = webhookSourceService;
    }

    @PostMapping
    public Result<WebhookSourceSecretVO> createSource(@RequestBody WebhookSourceCreateDTO request) {
        return Result.success(webhookSourceService.createSource(CurrentUserContext.requireAccountId(), request));
    }

    @GetMapping
    public Result<List<WebhookSourceVO>> listSources() {
        return Result.success(webhookSourceService.listSources(CurrentUserContext.requireAccountId()));
    }

    @PostMapping("/{sourceId}/rotate-secret")
    public Result<WebhookSourceSecretVO> rotateSecret(
            @PathVariable Long sourceId,
            @RequestBody(required = false) WebhookSecretRotateDTO request
    ) {
        return Result.success(webhookSourceService.rotateSecret(
                CurrentUserContext.requireAccountId(),
                sourceId,
                request
        ));
    }

    @PutMapping("/{sourceId}/status")
    public Result<WebhookSourceVO> updateStatus(
            @PathVariable Long sourceId,
            @RequestBody WebhookSourceStatusUpdateDTO request
    ) {
        return Result.success(webhookSourceService.updateStatus(
                CurrentUserContext.requireAccountId(),
                sourceId,
                request
        ));
    }
}
