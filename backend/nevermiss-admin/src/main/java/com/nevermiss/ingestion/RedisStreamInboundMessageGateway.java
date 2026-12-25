package com.nevermiss.ingestion;

import org.redisson.api.RStream;
import org.redisson.api.RedissonClient;
import org.redisson.api.StreamMessageId;
import org.redisson.api.stream.StreamAddArgs;
import org.redisson.api.stream.StreamCreateGroupArgs;
import org.redisson.api.stream.StreamReadGroupArgs;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.util.Collections;
import java.util.List;
import java.util.Map;

/**
 * 基于 Redis Stream 的统一入站网关实现（通用 Webhook、飞书及未来所有适配器共用）。
 */
@Component
public class RedisStreamInboundMessageGateway implements InboundMessageGateway {

    private final RedissonClient redissonClient;
    private final String streamKey;
    private final String groupName;
    private final String consumerName;

    public RedisStreamInboundMessageGateway(
            RedissonClient redissonClient,
            @Value("${nevermiss.ingestion.stream-key:nevermiss:inbound:stream}") String streamKey,
            @Value("${nevermiss.ingestion.consumer-group:nevermiss_inbound_workers}") String groupName,
            @Value("${nevermiss.ingestion.consumer-name:worker_1}") String consumerName
    ) {
        this.redissonClient = redissonClient;
        this.streamKey = streamKey;
        this.groupName = groupName;
        this.consumerName = consumerName;
    }

    @Override
    public void initStreamGroup() {
        RStream<String, String> stream = redissonClient.getStream(streamKey);
        if (stream == null) {
            return;
        }
        try {
            stream.createGroup(StreamCreateGroupArgs.name(groupName).makeStream());
        } catch (Exception e) {
            if (e.getMessage() == null || !e.getMessage().contains("BUSYGROUP")) {
                System.err.println("初始化统一入站 Stream 消费组失败: " + e.getMessage());
            }
        }
    }

    @Override
    public String publish(NormalizedInboundMessage message) {
        RStream<String, String> stream = redissonClient.getStream(streamKey);
        if (stream == null) {
            throw new IllegalStateException("Redis Stream unavailable for key=" + streamKey);
        }
        StreamMessageId id = stream.add(StreamAddArgs.entries(message.toStreamEntries()));
        return id == null ? "" : id.toString();
    }

    @Override
    public Map<StreamMessageId, Map<String, String>> readNextBatch(int maxCount) {
        RStream<String, String> stream = redissonClient.getStream(streamKey);
        if (stream == null) {
            return Collections.emptyMap();
        }
        try {
            Map<StreamMessageId, Map<String, String>> messages = stream.readGroup(
                    groupName,
                    consumerName,
                    StreamReadGroupArgs.neverDelivered().count(Math.max(1, maxCount))
            );
            return messages == null ? Collections.emptyMap() : messages;
        } catch (Exception e) {
            if (e.getMessage() != null && e.getMessage().contains("NOGROUP")) {
                initStreamGroup();
                return Collections.emptyMap();
            }
            throw e;
        }
    }

    @Override
    public void acknowledge(List<StreamMessageId> ids) {
        if (ids == null || ids.isEmpty()) {
            return;
        }
        RStream<String, String> stream = redissonClient.getStream(streamKey);
        if (stream == null) {
            return;
        }
        stream.ack(groupName, ids.toArray(new StreamMessageId[0]));
    }
}
