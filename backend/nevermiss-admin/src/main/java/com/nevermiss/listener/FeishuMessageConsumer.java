package com.nevermiss.listener;

import com.nevermiss.ingestion.InboundMessageProcessor;
import com.nevermiss.ingestion.NormalizedInboundMessage;
import org.redisson.api.RStream;
import org.redisson.api.RedissonClient;
import org.redisson.api.StreamMessageId;
import org.redisson.api.stream.StreamCreateGroupArgs;
import org.redisson.api.stream.StreamReadGroupArgs;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * 历史飞书 Stream (`feishu:message:stream`) 兼容排空消费者。
 *
 * <p>新架构下飞书适配器已统一投递到 {@link InboundMessageConsumer} 监听的通用入站流；
 * 保留本组件仅用于平滑排空升级前可能遗留在旧 Stream Key 中的消息，并复用同一个
 * {@link InboundMessageProcessor} 保证逻辑零分叉。
 */
@Component
public class FeishuMessageConsumer {
    private static final String LEGACY_STREAM_KEY = "feishu:message:stream";
    private static final String GROUP_NAME = "worker_group_1";
    private static final String CONSUMER_NAME = "worker_1";

    @Autowired
    private RedissonClient redissonClient;

    @Autowired
    private InboundMessageProcessor inboundMessageProcessor;

    public void initStreamGroup() {
        RStream<String, String> stream = redissonClient.getStream(LEGACY_STREAM_KEY);
        if (stream == null) {
            return;
        }
        try {
            stream.createGroup(StreamCreateGroupArgs.name(GROUP_NAME).makeStream());
        } catch (Exception e) {
            if (e.getMessage() == null || !e.getMessage().contains("BUSYGROUP")) {
                System.err.println("初始化历史飞书 Stream 消费组失败: " + e.getMessage());
            }
        }
    }

    @Scheduled(fixedDelay = 3000)
    public void consumeMessages() {
        RStream<String, String> stream = redissonClient.getStream(LEGACY_STREAM_KEY);
        if (stream == null) {
            return;
        }

        Map<StreamMessageId, Map<String, String>> messages = stream.readGroup(
                GROUP_NAME,
                CONSUMER_NAME,
                StreamReadGroupArgs.neverDelivered().count(10)
        );
        if (messages == null || messages.isEmpty()) {
            return;
        }

        List<StreamMessageId> ackIds = new ArrayList<>(messages.size());
        for (Map.Entry<StreamMessageId, Map<String, String>> entry : messages.entrySet()) {
            StreamMessageId redisId = entry.getKey();
            try {
                NormalizedInboundMessage normalized = NormalizedInboundMessage.fromStreamEntries(entry.getValue());
                inboundMessageProcessor.process(normalized);
                ackIds.add(redisId);
            } catch (Exception e) {
                System.err.println("排空历史飞书消息失败, RedisID: " + redisId + ", error: " + e.getMessage());
            }
        }

        if (!ackIds.isEmpty()) {
            stream.ack(GROUP_NAME, ackIds.toArray(new StreamMessageId[0]));
        }
    }
}
