package com.nevermiss.service;

import com.nevermiss.model.dto.webhook.WebhookSecretRotateDTO;
import com.nevermiss.model.dto.webhook.WebhookSourceCreateDTO;
import com.nevermiss.model.dto.webhook.WebhookSourceStatusUpdateDTO;
import com.nevermiss.model.vo.webhook.WebhookInboundAckVO;
import com.nevermiss.model.vo.webhook.WebhookSourceSecretVO;
import com.nevermiss.model.vo.webhook.WebhookSourceVO;

import java.util.List;

/**
 * 通用 Webhook 入站地基服务：来源配置管理、密钥轮换与 Fail-closed 签名验收入站。
 */
public interface WebhookSourceService {

    WebhookSourceSecretVO createSource(Long accountId, WebhookSourceCreateDTO request);

    List<WebhookSourceVO> listSources(Long accountId);

    WebhookSourceSecretVO rotateSecret(Long accountId, Long sourceId, WebhookSecretRotateDTO request);

    WebhookSourceVO updateStatus(Long accountId, Long sourceId, WebhookSourceStatusUpdateDTO request);

    WebhookInboundAckVO ingest(String sourceKey, String timestampHeader, String signatureHeader, byte[] rawBody);
}
