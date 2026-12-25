package com.nevermiss.service.impl;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.config.WebhookIngestionProperties;
import com.nevermiss.ingestion.InboundMessageGateway;
import com.nevermiss.ingestion.NormalizedInboundMessage;
import com.nevermiss.ingestion.webhook.WebhookMessageAdapter;
import com.nevermiss.ingestion.webhook.WebhookSecretCipher;
import com.nevermiss.ingestion.webhook.WebhookSignatureVerifier;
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
import org.junit.jupiter.api.Test;
import org.redisson.api.StreamMessageId;

import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class WebhookSourceServiceImplTest {

    @Test
    void createSourceBootstrapsIdentityGroupRelationAndNeverLeaksSecretInList() {
        State state = new State();
        state.addAccount(900L, "测试主账号", 1);
        WebhookSourceServiceImpl service = newService(state, new WebhookIngestionProperties());

        WebhookSourceCreateDTO req1 = new WebhookSourceCreateDTO();
        req1.setName("研发告警 Webhook");
        WebhookSourceSecretVO created1 = service.createSource(900L, req1);

        assertNotNull(created1.getId());
        assertTrue(created1.getSourceKey().startsWith("whk_"));
        assertEquals("/webhooks/inbound/" + created1.getSourceKey(), created1.getEndpointPath());
        assertTrue(created1.getSigningSecret().startsWith("whsec_"));
        assertTrue(created1.getSecretPreview().startsWith("whsec_****"));
        assertNotEquals(created1.getSigningSecret(), created1.getSecretPreview());
        // 数据库存储行必须为 AES-256-GCM 密文，绝不明文落库
        InboundWebhookSource stored1 = state.sourcesById.get(created1.getId());
        assertTrue(WebhookSecretCipher.isEncrypted(stored1.getActiveSecret()));
        assertFalse(stored1.getActiveSecret().contains(created1.getSigningSecret()));
        assertFalse(stored1.getActiveSecret().contains("whsec_"));
        assertEquals(PlatformType.WEBHOOK.getCode(), created1.getPlatformType());
        assertEquals("Webhook", created1.getPlatformTypeDesc());
        assertEquals(1, created1.getSecretVersion());
        assertEquals(Boolean.TRUE, created1.getEnabled());

        // 同租户再建一个 Webhook 源，应复用同一个 Webhook 平台身份
        WebhookSourceCreateDTO req2 = new WebhookSourceCreateDTO();
        req2.setName("客户反馈 Webhook");
        WebhookSourceSecretVO created2 = service.createSource(900L, req2);
        assertEquals(created1.getPlatformIdentityId(), created2.getPlatformIdentityId());
        assertNotEquals(created1.getGroupId(), created2.getGroupId());

        // 显式指定另一租户，应创建独立平台身份避免跨租户冲突
        WebhookSourceCreateDTO req3 = new WebhookSourceCreateDTO();
        req3.setName("外部伙伴租户 Webhook");
        req3.setTenantId("tenant_partner_b");
        WebhookSourceSecretVO created3 = service.createSource(900L, req3);
        assertNotEquals(created1.getPlatformIdentityId(), created3.getPlatformIdentityId());
        assertEquals("tenant_partner_b", created3.getTenantId());

        // 列表查询仅返回脱敏 VO，永不暴露明文密钥
        List<WebhookSourceVO> list = service.listSources(900L);
        assertEquals(3, list.size());
        for (WebhookSourceVO vo : list) {
            assertFalse(vo instanceof WebhookSourceSecretVO);
            assertTrue(vo.getSecretPreview().startsWith("whsec_****"));
        }
        assertEquals(3, state.relations.size());
        assertTrue(state.relations.stream().allMatch(SysUserGroupRelation::isMonitoringEnabled));
    }

    @Test
    void rotateSecretSupportsGraceWindowAndImmediateInvalidation() {
        State state = new State();
        state.addAccount(900L, "测试主账号", 1);
        WebhookSourceServiceImpl service = newService(state, new WebhookIngestionProperties());

        WebhookSourceCreateDTO createDTO = new WebhookSourceCreateDTO();
        createDTO.setName("轮换验证群");
        WebhookSourceSecretVO created = service.createSource(900L, createDTO);
        String secretV1 = created.getSigningSecret();

        // 轮换为 v2，保留 60 分钟宽限期
        WebhookSecretRotateDTO rotateGrace = new WebhookSecretRotateDTO();
        rotateGrace.setGracePeriodMinutes(60);
        WebhookSourceSecretVO rotatedV2 = service.rotateSecret(900L, created.getId(), rotateGrace);
        String secretV2 = rotatedV2.getSigningSecret();
        assertEquals(2, rotatedV2.getSecretVersion());
        assertNotEquals(secretV1, secretV2);
        assertNotNull(rotatedV2.getPreviousSecretExpiresAt());
        // 轮换后新旧两槽均以密文落库
        InboundWebhookSource storedV2 = state.sourcesById.get(created.getId());
        assertTrue(WebhookSecretCipher.isEncrypted(storedV2.getActiveSecret()));
        assertTrue(WebhookSecretCipher.isEncrypted(storedV2.getPreviousSecret()));
        assertFalse(storedV2.getActiveSecret().contains(secretV2));
        assertFalse(storedV2.getPreviousSecret().contains(secretV1));

        // 宽限期内：v1 与 v2 均可验签通过
        WebhookInboundAckVO ackWithV1 = signedIngest(service, state.clock.get(), created.getSourceKey(), secretV1, "msg-v1");
        assertEquals("previous", ackWithV1.getMatchedKeySlot());
        WebhookInboundAckVO ackWithV2 = signedIngest(service, state.clock.get(), created.getSourceKey(), secretV2, "msg-v2");
        assertEquals("active", ackWithV2.getMatchedKeySlot());

        // 推进时钟超过 60 分钟：v1 失效，v2 仍有效
        state.advanceSeconds(61 * 60);
        BusinessException expiredEx = assertThrows(
                BusinessException.class,
                () -> signedIngest(service, state.clock.get(), created.getSourceKey(), secretV1, "msg-v1-expired")
        );
        assertEquals(401, expiredEx.getCode());
        WebhookInboundAckVO ackAfterGrace = signedIngest(service, state.clock.get(), created.getSourceKey(), secretV2, "msg-v2-still-ok");
        assertEquals("active", ackAfterGrace.getMatchedKeySlot());

        // 立即作废轮换（gracePeriodMinutes = 0）：v2 立刻失效，v3 生效
        WebhookSecretRotateDTO immediate = new WebhookSecretRotateDTO();
        immediate.setGracePeriodMinutes(0);
        WebhookSourceSecretVO rotatedV3 = service.rotateSecret(900L, created.getId(), immediate);
        String secretV3 = rotatedV3.getSigningSecret();
        assertEquals(3, rotatedV3.getSecretVersion());
        assertNull(rotatedV3.getPreviousSecretExpiresAt());
        assertNull(state.sourcesById.get(created.getId()).getPreviousSecret());

        BusinessException revokedV2 = assertThrows(
                BusinessException.class,
                () -> signedIngest(service, state.clock.get(), created.getSourceKey(), secretV2, "msg-v2-revoked")
        );
        assertEquals(401, revokedV2.getCode());
        assertEquals("active", signedIngest(service, state.clock.get(), created.getSourceKey(), secretV3, "msg-v3").getMatchedKeySlot());
    }

    @Test
    void enforcesOwnershipStatusToggleAndFailClosedGuards() {
        State state = new State();
        state.addAccount(900L, "账号A", 1);
        state.addAccount(901L, "账号B", 1);
        WebhookIngestionProperties props = new WebhookIngestionProperties();
        props.setMaxPayloadBytes(256);
        WebhookSourceServiceImpl service = newService(state, props);

        WebhookSourceCreateDTO req = new WebhookSourceCreateDTO();
        req.setName("隔离测试群");
        WebhookSourceSecretVO created = service.createSource(900L, req);

        // 跨账号禁止轮换密钥与修改状态
        assertEquals(401, assertThrows(BusinessException.class,
                () -> service.rotateSecret(901L, created.getId(), null)).getCode());
        WebhookSourceStatusUpdateDTO disable = new WebhookSourceStatusUpdateDTO();
        disable.setEnabled(false);
        assertEquals(401, assertThrows(BusinessException.class,
                () -> service.updateStatus(901L, created.getId(), disable)).getCode());

        // 正常投递并写入外部发送者 profile（accountId 必须为 null，不可登录）
        WebhookInboundAckVO ack = signedIngest(service, state.clock.get(), created.getSourceKey(), created.getSigningSecret(), "m-ok");
        assertTrue(ack.getAccepted());
        assertEquals(1, state.published.size());
        NormalizedInboundMessage published = state.published.get(0);
        assertEquals(PlatformType.WEBHOOK, published.platformType());
        assertEquals(created.getGroupId(), published.resolvedGroupId());
        SysUser senderProfile = state.findUserByPlatformAndOpenId(PlatformType.WEBHOOK.getCode(), published.senderOpenId());
        assertNotNull(senderProfile);
        assertNull(senderProfile.getAccountId());
        assertEquals(2, senderProfile.getStatus());
        assertEquals("研发机器人", senderProfile.getNickname());

        // 禁用来源后同步关闭群组，后续签名请求一律返回 401
        WebhookSourceVO disabledVo = service.updateStatus(900L, created.getId(), disable);
        assertEquals(Boolean.FALSE, disabledVo.getEnabled());
        assertEquals(0, state.groupsById.get(created.getGroupId()).getStatus());
        assertEquals(401, assertThrows(BusinessException.class,
                () -> signedIngest(service, state.clock.get(), created.getSourceKey(), created.getSigningSecret(), "m-disabled")).getCode());

        // 超大请求体返回 413
        byte[] oversized = new byte[300];
        assertEquals(413, assertThrows(BusinessException.class,
                () -> service.ingest(created.getSourceKey(), "1", "sha256=abc", oversized)).getCode());

        // 关闭全局开关返回 403
        props.setEnabled(false);
        assertEquals(403, assertThrows(BusinessException.class,
                () -> service.ingest(created.getSourceKey(), "1", "sha256=abc", "{}".getBytes(StandardCharsets.UTF_8))).getCode());
    }

    @Test
    void rejectsCreateWithoutMasterKeyAndRejectsUnsupportedWebhookAttachmentTypes() {
        State state = new State();
        state.addAccount(900L, "账号A", 1);

        // 主密钥未配置时 Fail-closed 拒绝建源，不落任何明文或群组记录
        WebhookIngestionProperties unconfiguredProps = new WebhookIngestionProperties();
        unconfiguredProps.setSecretEncryptionKey("");
        WebhookSourceServiceImpl unconfiguredService = newServiceWithExactProps(state, unconfiguredProps);
        WebhookSourceCreateDTO req = new WebhookSourceCreateDTO();
        req.setName("未配置密钥群");
        assertEquals(500, assertThrows(BusinessException.class, () -> unconfiguredService.createSource(900L, req)).getCode());
        assertTrue(state.sourcesById.isEmpty());
        assertTrue(state.groupsById.isEmpty());

        // 配置主密钥后创建成功，但传入 image/file/folder 附件消息必须明确返回 400 拒绝
        WebhookSourceServiceImpl service = newService(state, new WebhookIngestionProperties());
        WebhookSourceSecretVO created = service.createSource(900L, req);
        for (String unsupportedType : List.of("file", "image", "folder")) {
            String body = "{\"messageId\":\"att-" + unsupportedType + "\",\"messageType\":\"" + unsupportedType + "\",\"fileName\":\"a.pdf\"}";
            byte[] raw = body.getBytes(StandardCharsets.UTF_8);
            long ts = state.clock.get().instant().getEpochSecond();
            String sig = WebhookSignatureVerifier.sign(created.getSigningSecret(), ts, raw);
            BusinessException ex = assertThrows(
                    BusinessException.class,
                    () -> service.ingest(created.getSourceKey(), String.valueOf(ts), sig, raw)
            );
            assertEquals(400, ex.getCode());
        }
        assertTrue(state.published.isEmpty());
    }

    private WebhookInboundAckVO signedIngest(
            WebhookSourceServiceImpl service,
            Clock clock,
            String sourceKey,
            String secret,
            String msgId
    ) {
        String body = "{\"messageId\":\"" + msgId + "\",\"text\":\"请在明天下班前提交联调报告\",\"senderId\":\"ci-1\",\"senderName\":\"研发机器人\"}";
        byte[] raw = body.getBytes(StandardCharsets.UTF_8);
        long ts = clock.instant().getEpochSecond();
        String sig = WebhookSignatureVerifier.sign(secret, ts, raw);
        return service.ingest(sourceKey, String.valueOf(ts), sig, raw);
    }

    private WebhookSourceServiceImpl newService(State state, WebhookIngestionProperties props) {
        if (props.getSecretEncryptionKey() == null || props.getSecretEncryptionKey().isBlank()) {
            props.setSecretEncryptionKey("test-only-webhook-enc-key-32bytes!!");
        }
        return newServiceWithExactProps(state, props);
    }

    private WebhookSourceServiceImpl newServiceWithExactProps(State state, WebhookIngestionProperties props) {
        Clock delegatingClock = new Clock() {
            @Override
            public ZoneId getZone() {
                return state.clock.get().getZone();
            }

            @Override
            public Clock withZone(ZoneId zone) {
                return state.clock.get().withZone(zone);
            }

            @Override
            public Instant instant() {
                return state.clock.get().instant();
            }
        };

        InboundMessageGateway fakeGateway = new InboundMessageGateway() {
            @Override
            public void initStreamGroup() {
            }

            @Override
            public String publish(NormalizedInboundMessage message) {
                state.published.add(message);
                return "1700000000000-" + state.published.size();
            }

            @Override
            public Map<StreamMessageId, Map<String, String>> readNextBatch(int maxCount) {
                return Map.of();
            }

            @Override
            public void acknowledge(List<StreamMessageId> ids) {
            }
        };

        return new WebhookSourceServiceImpl(
                sourceMapper(state),
                accountMapper(state),
                userMapper(state),
                groupMapper(state),
                relationMapper(state),
                new WebhookSignatureVerifier(),
                new WebhookSecretCipher(props),
                new WebhookMessageAdapter(),
                fakeGateway,
                props,
                new ObjectMapper(),
                delegatingClock
        );
    }

    private InboundWebhookSourceMapper sourceMapper(State state) {
        return (InboundWebhookSourceMapper) Proxy.newProxyInstance(
                InboundWebhookSourceMapper.class.getClassLoader(),
                new Class<?>[]{InboundWebhookSourceMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "insert" -> {
                        InboundWebhookSource src = (InboundWebhookSource) args[0];
                        if (src.getId() == null) {
                            src.setId(state.seq.incrementAndGet());
                        }
                        state.sourcesById.put(src.getId(), src);
                        state.sourcesByKey.put(src.getSourceKey(), src);
                        yield 1;
                    }
                    case "selectById" -> state.sourcesById.get((Long) args[0]);
                    case "selectBySourceKey" -> state.sourcesByKey.get((String) args[0]);
                    case "selectByAccountId" -> state.sourcesById.values().stream()
                            .filter(s -> Objects.equals(s.getAccountId(), args[0]))
                            .toList();
                    case "updateRotatedSecret" -> {
                        Long id = (Long) args[0];
                        Long accountId = (Long) args[1];
                        InboundWebhookSource src = state.sourcesById.get(id);
                        if (src == null || !Objects.equals(src.getAccountId(), accountId)) {
                            yield 0;
                        }
                        src.setActiveSecret((String) args[2]);
                        src.setPreviousSecret((String) args[3]);
                        src.setPreviousSecretExpiresAt((LocalDateTime) args[4]);
                        src.setSecretVersion((Integer) args[5]);
                        src.setSecretRotatedAt((LocalDateTime) args[6]);
                        src.setUpdatedAt((LocalDateTime) args[7]);
                        yield 1;
                    }
                    case "updateStatusByIdAndAccount" -> {
                        Long id = (Long) args[0];
                        Long accountId = (Long) args[1];
                        InboundWebhookSource src = state.sourcesById.get(id);
                        if (src == null || !Objects.equals(src.getAccountId(), accountId)) {
                            yield 0;
                        }
                        src.setStatus((Integer) args[2]);
                        src.setUpdatedAt((LocalDateTime) args[3]);
                        yield 1;
                    }
                    case "toString" -> "InboundWebhookSourceMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysAccountMapper accountMapper(State state) {
        return (SysAccountMapper) Proxy.newProxyInstance(
                SysAccountMapper.class.getClassLoader(),
                new Class<?>[]{SysAccountMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "selectById" -> state.accounts.get((Long) args[0]);
                    case "toString" -> "SysAccountMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysUserMapper userMapper(State state) {
        return (SysUserMapper) Proxy.newProxyInstance(
                SysUserMapper.class.getClassLoader(),
                new Class<?>[]{SysUserMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "insert" -> {
                        SysUser user = (SysUser) args[0];
                        if (user.getId() == null) {
                            user.setId(state.seq.incrementAndGet());
                        }
                        state.usersById.put(user.getId(), user);
                        yield 1;
                    }
                    case "updateById" -> {
                        SysUser user = (SysUser) args[0];
                        state.usersById.put(user.getId(), user);
                        yield 1;
                    }
                    case "selectActiveByAccountId" -> state.usersById.values().stream()
                            .filter(u -> Objects.equals(u.getAccountId(), args[0])
                                    && (u.getStatus() == null || u.getStatus() != 0))
                            .toList();
                    case "selectByPlatformAndOpenId" -> state.findUserByPlatformAndOpenId((Integer) args[0], (String) args[1]);
                    case "toString" -> "SysUserMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysGroupMapper groupMapper(State state) {
        return (SysGroupMapper) Proxy.newProxyInstance(
                SysGroupMapper.class.getClassLoader(),
                new Class<?>[]{SysGroupMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "insert" -> {
                        SysGroup group = (SysGroup) args[0];
                        if (group.getId() == null) {
                            group.setId(state.seq.incrementAndGet());
                        }
                        state.groupsById.put(group.getId(), group);
                        yield 1;
                    }
                    case "updateStatus" -> {
                        SysGroup group = state.groupsById.get((Long) args[0]);
                        if (group != null) {
                            group.setStatus((Integer) args[1]);
                            yield 1;
                        }
                        yield 0;
                    }
                    case "toString" -> "SysGroupMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private SysUserGroupRelationMapper relationMapper(State state) {
        return (SysUserGroupRelationMapper) Proxy.newProxyInstance(
                SysUserGroupRelationMapper.class.getClassLoader(),
                new Class<?>[]{SysUserGroupRelationMapper.class},
                (proxy, method, args) -> switch (method.getName()) {
                    case "insert" -> {
                        SysUserGroupRelation rel = (SysUserGroupRelation) args[0];
                        if (rel.getId() == null) {
                            rel.setId(state.seq.incrementAndGet());
                        }
                        state.relations.add(rel);
                        yield 1;
                    }
                    case "toString" -> "SysUserGroupRelationMapperFake";
                    default -> defaultValue(method.getReturnType());
                }
        );
    }

    private static Object defaultValue(Class<?> returnType) {
        if (!returnType.isPrimitive()) {
            return null;
        }
        if (returnType.equals(boolean.class)) {
            return false;
        }
        if (returnType.equals(char.class)) {
            return '\0';
        }
        return 0;
    }

    private static final class State {
        private final AtomicLong seq = new AtomicLong(1000L);
        private final AtomicReference<Clock> clock = new AtomicReference<>(
                Clock.fixed(Instant.parse("2026-12-25T08:00:00Z"), ZoneId.systemDefault())
        );
        private final Map<Long, SysAccount> accounts = new HashMap<>();
        private final Map<Long, SysUser> usersById = new HashMap<>();
        private final Map<Long, SysGroup> groupsById = new HashMap<>();
        private final List<SysUserGroupRelation> relations = new ArrayList<>();
        private final Map<Long, InboundWebhookSource> sourcesById = new HashMap<>();
        private final Map<String, InboundWebhookSource> sourcesByKey = new HashMap<>();
        private final List<NormalizedInboundMessage> published = new ArrayList<>();

        void addAccount(Long id, String nickname, int status) {
            SysAccount account = new SysAccount();
            account.setId(id);
            account.setNickname(nickname);
            account.setMobile("13800138" + (id % 1000));
            account.setStatus(status);
            accounts.put(id, account);
        }

        void advanceSeconds(long seconds) {
            Clock current = clock.get();
            clock.set(Clock.fixed(current.instant().plusSeconds(seconds), current.getZone()));
        }

        SysUser findUserByPlatformAndOpenId(Integer platformType, String openId) {
            return usersById.values().stream()
                    .filter(u -> Objects.equals(u.getPlatformType(), platformType)
                            && Objects.equals(u.getOpenId(), openId))
                    .findFirst()
                    .orElse(null);
        }
    }
}
