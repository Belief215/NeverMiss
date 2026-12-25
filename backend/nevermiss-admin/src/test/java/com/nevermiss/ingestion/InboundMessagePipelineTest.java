package com.nevermiss.ingestion;

import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.ingestion.feishu.FeishuMessageAdapter;
import com.nevermiss.ingestion.webhook.WebhookMessageAdapter;
import com.nevermiss.listener.FileSyncJob;
import com.nevermiss.model.dto.RawMessageCreateDTO;
import com.nevermiss.model.dto.webhook.WebhookInboundPayload;
import com.nevermiss.model.entity.InboundWebhookSource;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.model.DownloadedFileResource;
import com.nevermiss.service.resource.PlatformResourceDownloader;
import com.nevermiss.service.resource.PlatformResourceDownloaderRegistry;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DuplicateKeyException;

import java.io.ByteArrayInputStream;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class InboundMessagePipelineTest {

    @Test
    void feishuAndWebhookAdaptersProduceUnifiedCollisionFreeCanonicalMessages() {
        FeishuMessageAdapter feishuAdapter = new FeishuMessageAdapter();
        Map<String, Object> feishuMsg = Map.of(
                "messageId", "om_123",
                "chatId", "oc_group_1",
                "messageType", "text",
                "content", "{\"text\":\"飞书群任务：周五前发版\"}"
        );
        Map<String, Object> feishuSender = Map.of(
                "tenantKey", "tenant-1",
                "senderId", Map.of("openId", "ou_alice")
        );
        NormalizedInboundMessage fromFeishu = feishuAdapter.adapt(
                new FeishuMessageAdapter.FeishuRawEvent(feishuMsg, feishuSender)
        );

        assertEquals(PlatformType.FEISHU, fromFeishu.platformType());
        assertEquals("tenant-1:om_123", fromFeishu.idempotencyKey());
        assertEquals("om_123", fromFeishu.messageId());

        WebhookMessageAdapter webhookAdapter = new WebhookMessageAdapter();
        InboundWebhookSource sourceA = webhookSource("whk_aaa", "tenant-1", 1001L);
        InboundWebhookSource sourceB = webhookSource("whk_bbb", "tenant-1", 1002L);

        WebhookInboundPayload payload = new WebhookInboundPayload();
        payload.setMessageId("1001");
        payload.setText("请在明天下午三点前完成 M5 联调验收");
        payload.setSenderId("bot-1");

        NormalizedInboundMessage fromWhA = webhookAdapter.adapt(
                new WebhookMessageAdapter.WebhookEventContext(sourceA, payload, "{}")
        );
        NormalizedInboundMessage fromWhB = webhookAdapter.adapt(
                new WebhookMessageAdapter.WebhookEventContext(sourceB, payload, "{}")
        );

        // 两个不同 Webhook 源发相同的短 messageId 不会碰撞
        assertEquals(PlatformType.WEBHOOK, fromWhA.platformType());
        assertEquals(1001L, fromWhA.resolvedGroupId());
        assertNotEquals(fromWhA.messageId(), fromWhB.messageId());
        assertNotEquals(fromWhA.idempotencyKey(), fromWhB.idempotencyKey());

        // Redis Stream 往返序列化无损
        NormalizedInboundMessage roundTrip = NormalizedInboundMessage.fromStreamEntries(fromWhA.toStreamEntries());
        assertEquals(fromWhA.platformType(), roundTrip.platformType());
        assertEquals(fromWhA.resolvedGroupId(), roundTrip.resolvedGroupId());
        assertEquals(fromWhA.messageId(), roundTrip.messageId());
        assertEquals(fromWhA.idempotencyKey(), roundTrip.idempotencyKey());
        assertEquals(fromWhA.text(), roundTrip.text());
    }

    @Test
    void processorAppliesL1FilterAndHandlesDuplicatesIdempotently() {
        List<RawMessageCreateDTO> saved = new ArrayList<>();
        SysGroupMapper groupMapper = (SysGroupMapper) Proxy.newProxyInstance(
                SysGroupMapper.class.getClassLoader(),
                new Class<?>[]{SysGroupMapper.class},
                (proxy, method, args) -> "selectGroupIdByChatId".equals(method.getName()) ? 88L : null
        );
        GroupService groupService = (GroupService) Proxy.newProxyInstance(
                GroupService.class.getClassLoader(),
                new Class<?>[]{GroupService.class},
                (proxy, method, args) -> {
                    if ("saveMessage".equals(method.getName())) {
                        RawMessageCreateDTO dto = (RawMessageCreateDTO) args[0];
                        boolean exists = saved.stream().anyMatch(x -> x.getIdempotencyKey().equals(dto.getIdempotencyKey()));
                        if (exists) {
                            throw new DuplicateKeyException("duplicate idempotency_key");
                        }
                        saved.add(dto);
                    }
                    return null;
                }
        );

        InboundMessageProcessor processor = new InboundMessageProcessor(groupMapper, groupService);

        NormalizedInboundMessage noise = sampleWebhookMessage("m-noise", "text", "收到");
        assertEquals(InboundMessageProcessor.Outcome.FILTERED_LOW_VALUE, processor.process(noise));
        assertTrue(saved.isEmpty());

        NormalizedInboundMessage valuable = sampleWebhookMessage("m-val", "text", "请在周五前提交上线方案");
        assertEquals(InboundMessageProcessor.Outcome.SAVED, processor.process(valuable));
        assertEquals(InboundMessageProcessor.Outcome.DUPLICATE, processor.process(valuable));
        assertEquals(1, saved.size());
        assertEquals(PlatformType.WEBHOOK.getCode(), saved.get(0).getPlatformType());
        assertNotEquals(null, saved.get(0).getTextHash());

        NormalizedInboundMessage fileMsg = sampleWebhookMessage("m-file", "file", null);
        assertEquals(InboundMessageProcessor.Outcome.SAVED, processor.process(fileMsg));
        assertEquals(2, saved.size());
    }

    @Test
    void resourceDownloaderRegistryRoutesByPlatformAndFileSyncUsesPlatformSlug() throws Exception {
        PlatformResourceDownloader feishuDownloader = new PlatformResourceDownloader() {
            @Override
            public PlatformType supportedPlatform() {
                return PlatformType.FEISHU;
            }

            @Override
            public DownloadedFileResource downloadResource(SysFile sysFile) {
                return new DownloadedFileResource(
                        new ByteArrayInputStream("ok".getBytes()),
                        2L,
                        "text/plain",
                        "demo.txt"
                );
            }
        };

        PlatformResourceDownloaderRegistry registry = new PlatformResourceDownloaderRegistry(List.of(feishuDownloader));
        assertTrue(registry.supports(PlatformType.FEISHU.getCode()));
        assertFalse(registry.supports(PlatformType.WEBHOOK.getCode()));
        assertEquals(List.of(PlatformType.FEISHU.getCode()), registry.supportedPlatformCodes());

        // 校验 WebhookMessageAdapter 显式拒绝附件消息类型（附件链路明确未成立）
        WebhookMessageAdapter webhookAdapter = new WebhookMessageAdapter();
        InboundWebhookSource whSource = webhookSource("whk_att", "t-1", 20L);
        for (String type : List.of("file", "image", "folder")) {
            WebhookInboundPayload p = new WebhookInboundPayload();
            p.setMessageId("m-" + type);
            p.setMessageType(type);
            p.setFileName("demo.pdf");
            assertThrows(IllegalArgumentException.class,
                    () -> webhookAdapter.adapt(new WebhookMessageAdapter.WebhookEventContext(whSource, p, "{}")));
        }

        // 校验 SysFileServiceImpl 不会为无下载器/无资源 key 的 Webhook 消息创建 sync_status=0 孤立记录
        com.nevermiss.service.impl.SysFileServiceImpl sysFileServiceImpl = new com.nevermiss.service.impl.SysFileServiceImpl();
        org.springframework.test.util.ReflectionTestUtils.setField(sysFileServiceImpl, "resourceDownloaderRegistry", registry);

        com.nevermiss.model.entity.RawMessage webhookFileMsg = new com.nevermiss.model.entity.RawMessage();
        webhookFileMsg.setPlatformType(PlatformType.WEBHOOK.getCode());
        webhookFileMsg.setMessageType("file");
        webhookFileMsg.setFileName("report.pdf");
        assertFalse(Boolean.TRUE.equals(
                org.springframework.test.util.ReflectionTestUtils.invokeMethod(sysFileServiceImpl, "isDownloadableResource", webhookFileMsg)
        ));

        com.nevermiss.model.entity.RawMessage feishuFileMsg = new com.nevermiss.model.entity.RawMessage();
        feishuFileMsg.setPlatformType(PlatformType.FEISHU.getCode());
        feishuFileMsg.setMessageType("file");
        feishuFileMsg.setFileKey("file_v3_123");
        assertTrue(Boolean.TRUE.equals(
                org.springframework.test.util.ReflectionTestUtils.invokeMethod(sysFileServiceImpl, "isDownloadableResource", feishuFileMsg)
        ));

        SysFile feishuFile = new SysFile();
        feishuFile.setPlatformType(PlatformType.FEISHU.getCode());
        feishuFile.setTenantId("t-1");
        feishuFile.setGroupId(10L);
        feishuFile.setMessageId("om_1");
        assertEquals("demo.txt", registry.downloadResource(feishuFile).getFileName());

        SysFile webhookFile = new SysFile();
        webhookFile.setPlatformType(PlatformType.WEBHOOK.getCode());
        webhookFile.setTenantId("t-1");
        webhookFile.setGroupId(20L);
        webhookFile.setMessageId("wh:whk_1:m1");
        assertThrows(IllegalArgumentException.class, () -> registry.downloadResource(webhookFile));

        // 校验 FileSyncJob 对象路径前缀按平台 slug 动态生成（不再硬编码 feishu/）
        FileSyncJob job = new FileSyncJob();
        Method buildObjectName = FileSyncJob.class.getDeclaredMethod("buildObjectName", SysFile.class, String.class);
        buildObjectName.setAccessible(true);
        String feishuObj = (String) buildObjectName.invoke(job, feishuFile, "report.pdf");
        String webhookObj = (String) buildObjectName.invoke(job, webhookFile, "report.pdf");
        assertTrue(feishuObj.startsWith("feishu/t-1/10/"));
        assertTrue(webhookObj.startsWith("webhook/t-1/20/"));
    }

    private static InboundWebhookSource webhookSource(String key, String tenantId, Long groupId) {
        InboundWebhookSource src = new InboundWebhookSource();
        src.setSourceKey(key);
        src.setTenantId(tenantId);
        src.setGroupId(groupId);
        src.setPlatformType(PlatformType.WEBHOOK.getCode());
        src.setStatus(1);
        return src;
    }

    private static NormalizedInboundMessage sampleWebhookMessage(String id, String type, String text) {
        return new NormalizedInboundMessage(
                PlatformType.WEBHOOK,
                "tenant-1",
                "wh_whk_demo",
                501L,
                "wh:whk_demo:" + id,
                "wh:whk_demo:bot",
                type,
                text,
                null,
                null,
                null,
                "",
                "",
                "webhook:tenant-1:wh_whk_demo:" + id,
                "{}"
        );
    }
}
