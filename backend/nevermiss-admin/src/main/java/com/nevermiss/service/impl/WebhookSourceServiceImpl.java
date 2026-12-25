package com.nevermiss.service.impl;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.config.WebhookIngestionProperties;
import com.nevermiss.ingestion.InboundMessageGateway;
import com.nevermiss.ingestion.NormalizedInboundMessage;
import com.nevermiss.ingestion.webhook.WebhookMessageAdapter;
import com.nevermiss.ingestion.webhook.WebhookSecretCipher;
import com.nevermiss.ingestion.webhook.WebhookSignatureVerifier;
import com.nevermiss.model.dto.webhook.WebhookInboundPayload;
import com.nevermiss.model.dto.webhook.WebhookSecretRotateDTO;
import com.nevermiss.model.dto.webhook.WebhookSourceCreateDTO;
import com.nevermiss.model.dto.webhook.WebhookSourceStatusUpdateDTO;
import com.nevermiss.model.entity.InboundWebhookSource;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.entity.SysUserGroupRelation;
import com.nevermiss.model.mapper.InboundWebhookSourceMapper;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.mapper.SysUserGroupRelationMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.vo.webhook.WebhookInboundAckVO;
import com.nevermiss.model.vo.webhook.WebhookSourceSecretVO;
import com.nevermiss.model.vo.webhook.WebhookSourceVO;
import com.nevermiss.service.WebhookSourceService;
import org.apache.commons.codec.digest.DigestUtils;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.HexFormat;
import java.util.List;
import java.util.Objects;

/**
 * 通用 Webhook 入站地基服务实现。
 *
 * <p>职责：
 * <ul>
 *   <li>管理账号下的 Webhook 入站源（同步创建/关联 Webhook 平台身份、群组与监控关系）；</li>
 *   <li>提供 256-bit 随机签名密钥生成与宽限期双密钥平滑轮换（仅创建/轮换时明文返回一次）；</li>
 *   <li>对外部 {@code POST /webhooks/inbound/{sourceKey}} 执行 Fail-closed 校验（总开关、体积限制、来源启用态、防重放时间戳、HMAC-SHA256 常量时间验签），
 *       并将载荷通过 {@link WebhookMessageAdapter} 规范化后投递至统一 {@link InboundMessageGateway}。</li>
 * </ul>
 */
@Service
public class WebhookSourceServiceImpl implements WebhookSourceService {

    public static final String INBOUND_ENDPOINT_PREFIX = "/webhooks/inbound/";
    private static final int MAX_NAME_LENGTH = 128;
    private static final int MAX_TENANT_ID_LENGTH = 64;
    private static final int MAX_NICKNAME_LENGTH = 64;
    private static final SecureRandom SECURE_RANDOM = new SecureRandom();

    private final InboundWebhookSourceMapper inboundWebhookSourceMapper;
    private final SysAccountMapper sysAccountMapper;
    private final SysUserMapper sysUserMapper;
    private final SysGroupMapper sysGroupMapper;
    private final SysUserGroupRelationMapper sysUserGroupRelationMapper;
    private final WebhookSignatureVerifier signatureVerifier;
    private final WebhookSecretCipher secretCipher;
    private final WebhookMessageAdapter webhookMessageAdapter;
    private final InboundMessageGateway inboundMessageGateway;
    private final WebhookIngestionProperties properties;
    private final ObjectMapper objectMapper;
    private final Clock clock;

    @Autowired
    public WebhookSourceServiceImpl(
            InboundWebhookSourceMapper inboundWebhookSourceMapper,
            SysAccountMapper sysAccountMapper,
            SysUserMapper sysUserMapper,
            SysGroupMapper sysGroupMapper,
            SysUserGroupRelationMapper sysUserGroupRelationMapper,
            WebhookSignatureVerifier signatureVerifier,
            WebhookSecretCipher secretCipher,
            WebhookMessageAdapter webhookMessageAdapter,
            InboundMessageGateway inboundMessageGateway,
            WebhookIngestionProperties properties,
            ObjectMapper objectMapper
    ) {
        this(
                inboundWebhookSourceMapper,
                sysAccountMapper,
                sysUserMapper,
                sysGroupMapper,
                sysUserGroupRelationMapper,
                signatureVerifier,
                secretCipher,
                webhookMessageAdapter,
                inboundMessageGateway,
                properties,
                objectMapper,
                Clock.systemDefaultZone()
        );
    }

    WebhookSourceServiceImpl(
            InboundWebhookSourceMapper inboundWebhookSourceMapper,
            SysAccountMapper sysAccountMapper,
            SysUserMapper sysUserMapper,
            SysGroupMapper sysGroupMapper,
            SysUserGroupRelationMapper sysUserGroupRelationMapper,
            WebhookSignatureVerifier signatureVerifier,
            WebhookSecretCipher secretCipher,
            WebhookMessageAdapter webhookMessageAdapter,
            InboundMessageGateway inboundMessageGateway,
            WebhookIngestionProperties properties,
            ObjectMapper objectMapper,
            Clock clock
    ) {
        this.inboundWebhookSourceMapper = inboundWebhookSourceMapper;
        this.sysAccountMapper = sysAccountMapper;
        this.sysUserMapper = sysUserMapper;
        this.sysGroupMapper = sysGroupMapper;
        this.sysUserGroupRelationMapper = sysUserGroupRelationMapper;
        this.signatureVerifier = signatureVerifier;
        this.secretCipher = secretCipher;
        this.webhookMessageAdapter = webhookMessageAdapter;
        this.inboundMessageGateway = inboundMessageGateway;
        this.properties = properties;
        this.objectMapper = objectMapper;
        this.clock = clock;
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public WebhookSourceSecretVO createSource(Long accountId, WebhookSourceCreateDTO request) {
        if (accountId == null) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "当前账号未登录");
        }
        SysAccount account = sysAccountMapper.selectById(accountId);
        if (account == null || account.getStatus() == null || account.getStatus() != 1) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "当前账号不可用");
        }
        if (request == null || request.getName() == null || request.getName().isBlank()) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "Webhook 来源名称不能为空");
        }
        String name = request.getName().trim();
        if (name.length() > MAX_NAME_LENGTH) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "Webhook 来源名称长度不能超过 128 个字符");
        }

        String tenantId = resolveTenantId(accountId, request.getTenantId());
        LocalDateTime now = LocalDateTime.now(clock);
        SysUser webhookIdentity = ensureWebhookIdentity(account, tenantId, now);

        String sourceKey = "whk_" + randomHex(12);
        String plaintextSecret = "whsec_" + randomHex(32);
        // 先加密校验主密钥（Fail-closed）：主密钥缺失时事务中止，不落任何群组/来源明文数据
        String encryptedActiveSecret = secretCipher.encrypt(plaintextSecret);

        SysGroup group = new SysGroup();
        group.setTenantId(tenantId);
        group.setPlatformType(PlatformType.WEBHOOK.getCode());
        group.setOpenChatId("wh_" + sourceKey);
        group.setName(name);
        group.setMemberCount(1);
        group.setOwnerId(webhookIdentity.getOpenId());
        group.setOwnerName(webhookIdentity.getDisplayName());
        group.setStatus(1);
        group.setCreatedAt(now);
        group.setUpdatedAt(now);
        sysGroupMapper.insert(group);

        SysUserGroupRelation relation = new SysUserGroupRelation();
        relation.setUserId(webhookIdentity.getId());
        relation.setGroupId(group.getId());
        relation.setIsMonitoring(1);
        relation.setJoinTime(now);
        sysUserGroupRelationMapper.insert(relation);

        InboundWebhookSource source = new InboundWebhookSource();
        source.setAccountId(accountId);
        source.setTenantId(tenantId);
        source.setPlatformType(PlatformType.WEBHOOK.getCode());
        source.setSourceKey(sourceKey);
        source.setName(name);
        source.setGroupId(group.getId());
        source.setPlatformIdentityId(webhookIdentity.getId());
        source.setActiveSecret(encryptedActiveSecret);
        source.setSecretVersion(1);
        source.setStatus(1);
        source.setCreatedAt(now);
        source.setUpdatedAt(now);
        inboundWebhookSourceMapper.insert(source);

        return toSecretVO(source, plaintextSecret);
    }

    @Override
    public List<WebhookSourceVO> listSources(Long accountId) {
        if (accountId == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "当前账号不能为空");
        }
        return inboundWebhookSourceMapper.selectByAccountId(accountId).stream()
                .map(this::toVO)
                .toList();
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public WebhookSourceSecretVO rotateSecret(Long accountId, Long sourceId, WebhookSecretRotateDTO request) {
        if (accountId == null || sourceId == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "轮换参数不完整");
        }
        InboundWebhookSource source = requireOwnedSource(accountId, sourceId);

        int graceMinutes = (request == null || request.getGracePeriodMinutes() == null)
                ? properties.getDefaultRotationGraceMinutes()
                : request.getGracePeriodMinutes();
        if (graceMinutes < 0 || graceMinutes > properties.getMaxRotationGraceMinutes()) {
            throw new BusinessException(
                    ErrorCodeEnum.PARAM_ERROR.getCode(),
                    "旧密钥宽限期必须在 0 到 " + properties.getMaxRotationGraceMinutes() + " 分钟之间"
            );
        }

        LocalDateTime now = LocalDateTime.now(clock);
        String newPlaintextSecret = "whsec_" + randomHex(32);
        String encryptedNewSecret = secretCipher.encrypt(newPlaintextSecret);

        String nextPreviousEncryptedSecret = null;
        LocalDateTime nextPreviousExpiresAt = null;
        if (graceMinutes > 0 && source.getActiveSecret() != null && !source.getActiveSecret().isBlank()) {
            // 若旧密钥已是 enc:v1: 密文则直接沿用，若为存量明文则在轮换时自动升级加密落库
            nextPreviousEncryptedSecret = WebhookSecretCipher.isEncrypted(source.getActiveSecret())
                    ? source.getActiveSecret()
                    : secretCipher.encrypt(source.getActiveSecret());
            nextPreviousExpiresAt = now.plusMinutes(graceMinutes);
        }
        int nextVersion = (source.getSecretVersion() == null ? 1 : source.getSecretVersion()) + 1;

        int updated = inboundWebhookSourceMapper.updateRotatedSecret(
                source.getId(),
                accountId,
                encryptedNewSecret,
                nextPreviousEncryptedSecret,
                nextPreviousExpiresAt,
                nextVersion,
                now,
                now
        );
        if (updated != 1) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "轮换 Webhook 密钥失败");
        }

        source.setActiveSecret(encryptedNewSecret);
        source.setPreviousSecret(nextPreviousEncryptedSecret);
        source.setPreviousSecretExpiresAt(nextPreviousExpiresAt);
        source.setSecretVersion(nextVersion);
        source.setSecretRotatedAt(now);
        source.setUpdatedAt(now);
        return toSecretVO(source, newPlaintextSecret);
    }

    @Override
    @Transactional(rollbackFor = Exception.class)
    public WebhookSourceVO updateStatus(Long accountId, Long sourceId, WebhookSourceStatusUpdateDTO request) {
        if (accountId == null || sourceId == null || request == null || request.getEnabled() == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "状态更新参数不完整");
        }
        InboundWebhookSource source = requireOwnedSource(accountId, sourceId);
        int nextStatus = Boolean.TRUE.equals(request.getEnabled()) ? 1 : 0;
        LocalDateTime now = LocalDateTime.now(clock);

        int updated = inboundWebhookSourceMapper.updateStatusByIdAndAccount(source.getId(), accountId, nextStatus, now);
        if (updated != 1) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "更新 Webhook 来源状态失败");
        }
        sysGroupMapper.updateStatus(source.getGroupId(), nextStatus);

        source.setStatus(nextStatus);
        source.setUpdatedAt(now);
        return toVO(source);
    }

    @Override
    public WebhookInboundAckVO ingest(String sourceKey, String timestampHeader, String signatureHeader, byte[] rawBody) {
        if (!properties.isEnabled()) {
            throw new BusinessException(403, "Webhook 入站通道已关闭");
        }
        if (sourceKey == null || sourceKey.isBlank()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无效的 Webhook 来源");
        }
        if (rawBody == null || rawBody.length == 0) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "Webhook 请求体不能为空");
        }
        if (rawBody.length > properties.getMaxPayloadBytes()) {
            throw new BusinessException(413, "Webhook 请求体超过最大限制");
        }

        InboundWebhookSource source = inboundWebhookSourceMapper.selectBySourceKey(sourceKey.trim());
        if (source == null || !source.isEnabled()) {
            // 统一返回 401，避免通过差异化状态码枚举合法 sourceKey
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无效或已禁用的 Webhook 来源");
        }

        String activePlaintext = secretCipher.decrypt(source.getActiveSecret());
        String previousPlaintext = source.getPreviousSecret() == null ? null : secretCipher.decrypt(source.getPreviousSecret());
        WebhookSignatureVerifier.VerificationResult verification = signatureVerifier.verifySecrets(
                activePlaintext,
                previousPlaintext,
                source.getPreviousSecretExpiresAt(),
                timestampHeader,
                signatureHeader,
                rawBody,
                Instant.now(clock),
                properties.getTimestampToleranceSeconds()
        );
        if (!verification.valid()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "Webhook 签名校验失败: " + verification.reason());
        }

        String rawJson = new String(rawBody, StandardCharsets.UTF_8);
        WebhookInboundPayload payload;
        try {
            payload = objectMapper.readValue(rawJson, WebhookInboundPayload.class);
        } catch (JsonProcessingException ex) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "Webhook JSON 载荷格式无效");
        }
        if (payload == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "Webhook JSON 载荷不能为空");
        }

        NormalizedInboundMessage normalized;
        try {
            normalized = webhookMessageAdapter.adapt(
                    new WebhookMessageAdapter.WebhookEventContext(source, payload, rawJson)
            );
        } catch (IllegalArgumentException ex) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), ex.getMessage());
        }

        upsertExternalSenderProfile(source, normalized.senderOpenId(), payload.getSenderName());
        String streamId = inboundMessageGateway.publish(normalized);

        WebhookInboundAckVO ack = new WebhookInboundAckVO();
        ack.setAccepted(true);
        ack.setSourceKey(source.getSourceKey());
        ack.setGroupId(source.getGroupId());
        ack.setMessageId(normalized.messageId());
        ack.setIdempotencyKey(normalized.idempotencyKey());
        ack.setStreamId(streamId);
        ack.setMatchedKeySlot(verification.matchedKeySlot());
        return ack;
    }

    private InboundWebhookSource requireOwnedSource(Long accountId, Long sourceId) {
        InboundWebhookSource source = inboundWebhookSourceMapper.selectById(sourceId);
        if (source == null || !Objects.equals(source.getAccountId(), accountId)) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权操作该 Webhook 来源");
        }
        return source;
    }

    private String resolveTenantId(Long accountId, String requestedTenantId) {
        if (requestedTenantId != null && !requestedTenantId.isBlank()) {
            String trimmed = requestedTenantId.trim();
            if (trimmed.length() > MAX_TENANT_ID_LENGTH) {
                throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "tenantId 长度不能超过 64 个字符");
            }
            return trimmed;
        }
        List<SysUser> activeIdentities = sysUserMapper.selectActiveByAccountId(accountId);
        if (activeIdentities != null) {
            for (SysUser identity : activeIdentities) {
                if (identity != null && identity.getTenantId() != null && !identity.getTenantId().isBlank()) {
                    return identity.getTenantId();
                }
            }
        }
        return "tenant_acct_" + accountId;
    }

    private SysUser ensureWebhookIdentity(SysAccount account, String tenantId, LocalDateTime now) {
        List<SysUser> activeIdentities = sysUserMapper.selectActiveByAccountId(account.getId());
        if (activeIdentities != null) {
            for (SysUser identity : activeIdentities) {
                if (identity != null
                        && Objects.equals(identity.getPlatformType(), PlatformType.WEBHOOK.getCode())
                        && Objects.equals(identity.getTenantId(), tenantId)) {
                    return identity;
                }
            }
        }

        String identityOpenId = buildAccountIdentityOpenId(account.getId(), tenantId);
        SysUser existing = sysUserMapper.selectByPlatformAndOpenId(PlatformType.WEBHOOK.getCode(), identityOpenId);
        if (existing != null && Objects.equals(existing.getAccountId(), account.getId())) {
            return existing;
        }

        SysUser identity = new SysUser();
        identity.setAccountId(account.getId());
        identity.setTenantId(tenantId);
        identity.setPlatformType(PlatformType.WEBHOOK.getCode());
        identity.setOpenId(identityOpenId);
        identity.setNickname(resolveAccountDisplayName(account));
        identity.setAvatarUrl(account.getAvatarUrl());
        identity.setMobile(account.getMobile());
        identity.setStatus(1);
        identity.setCreatedAt(now);
        identity.setUpdatedAt(now);
        sysUserMapper.insert(identity);
        return identity;
    }

    private void upsertExternalSenderProfile(InboundWebhookSource source, String senderOpenId, String senderName) {
        if (senderOpenId == null || senderOpenId.isBlank() || senderName == null || senderName.isBlank()) {
            return;
        }
        String safeName = senderName.trim();
        if (safeName.length() > MAX_NICKNAME_LENGTH) {
            safeName = safeName.substring(0, MAX_NICKNAME_LENGTH);
        }

        SysUser existing = sysUserMapper.selectByPlatformAndOpenId(PlatformType.WEBHOOK.getCode(), senderOpenId);
        if (existing != null) {
            // 仅更新外部发送者档案（accountId 为空），避免改写平台绑定的主账号身份昵称
            if (existing.getAccountId() == null && !safeName.equals(existing.getNickname())) {
                existing.setNickname(safeName);
                existing.setUpdatedAt(LocalDateTime.now(clock));
                sysUserMapper.updateById(existing);
            }
            return;
        }

        SysUser profile = new SysUser();
        profile.setAccountId(null);
        profile.setTenantId(source.getTenantId());
        profile.setPlatformType(PlatformType.WEBHOOK.getCode());
        profile.setOpenId(senderOpenId);
        profile.setNickname(safeName);
        profile.setStatus(2);
        LocalDateTime now = LocalDateTime.now(clock);
        profile.setCreatedAt(now);
        profile.setUpdatedAt(now);
        try {
            sysUserMapper.insert(profile);
        } catch (DuplicateKeyException ignored) {
            // 并发投递触发唯一键竞争时直接忽略
        }
    }

    private WebhookSourceVO toVO(InboundWebhookSource source) {
        WebhookSourceVO vo = new WebhookSourceVO();
        fillVO(vo, source, resolveSecretPreview(source.getActiveSecret()));
        return vo;
    }

    private WebhookSourceSecretVO toSecretVO(InboundWebhookSource source, String plaintextSecret) {
        WebhookSourceSecretVO vo = new WebhookSourceSecretVO();
        fillVO(vo, source, maskSecret(plaintextSecret));
        vo.setSigningSecret(plaintextSecret);
        return vo;
    }

    private void fillVO(WebhookSourceVO vo, InboundWebhookSource source, String secretPreview) {
        vo.setId(source.getId());
        vo.setSourceKey(source.getSourceKey());
        vo.setEndpointPath(INBOUND_ENDPOINT_PREFIX + source.getSourceKey());
        vo.setName(source.getName());
        vo.setTenantId(source.getTenantId());
        vo.setGroupId(source.getGroupId());
        vo.setPlatformIdentityId(source.getPlatformIdentityId());
        vo.setPlatformType(source.getPlatformType());
        vo.setPlatformTypeDesc(PlatformType.descOf(source.getPlatformType()));
        vo.setSecretPreview(secretPreview);
        vo.setSecretVersion(source.getSecretVersion());
        vo.setSecretRotatedAt(source.getSecretRotatedAt());
        vo.setPreviousSecretExpiresAt(source.getPreviousSecretExpiresAt());
        vo.setEnabled(source.isEnabled());
        vo.setCreatedAt(source.getCreatedAt());
    }

    private String resolveSecretPreview(String storedSecret) {
        if (storedSecret == null || storedSecret.isBlank()) {
            return "****";
        }
        try {
            return maskSecret(secretCipher.decrypt(storedSecret));
        } catch (BusinessException ex) {
            return "whsec_****";
        }
    }

    public static String maskSecret(String secret) {
        if (secret == null || secret.length() <= 10) {
            return "****";
        }
        return "whsec_****" + secret.substring(secret.length() - 4);
    }

    public static String buildAccountIdentityOpenId(Long accountId, String tenantId) {
        String tenantHash = DigestUtils.sha256Hex(tenantId == null ? "" : tenantId).substring(0, 12);
        return "wh_acct_" + accountId + "_" + tenantHash;
    }

    private static String resolveAccountDisplayName(SysAccount account) {
        if (account.getNickname() != null && !account.getNickname().isBlank()) {
            String trimmed = account.getNickname().trim();
            return trimmed.length() <= MAX_NICKNAME_LENGTH ? trimmed : trimmed.substring(0, MAX_NICKNAME_LENGTH);
        }
        return "Webhook用户" + account.getId();
    }

    private static String randomHex(int byteLength) {
        byte[] bytes = new byte[byteLength];
        SECURE_RANDOM.nextBytes(bytes);
        return HexFormat.of().formatHex(bytes);
    }
}
