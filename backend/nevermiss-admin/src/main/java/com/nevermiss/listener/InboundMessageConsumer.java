package com.nevermiss.listener;

import com.nevermiss.ingestion.InboundMessageGateway;
import com.nevermiss.ingestion.InboundMessageProcessor;
import com.nevermiss.ingestion.NormalizedInboundMessage;
import org.redisson.api.StreamMessageId;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * 统一入站消息异步消费网关（Redis Stream Consumer）。
 *
 * <p>消费通用 Webhook 地基及所有平台适配器（如飞书）投递到统一 Stream 的
 * {@link NormalizedInboundMessage}，执行 L1 清洗、幂等落库 `raw_message` 并批量 ACK。
 */
@Component
public class InboundMessageConsumer {

    private static final int BATCH_SIZE = 20;

    @Autowired
    private InboundMessageGateway inboundMessageGateway;

    @Autowired
    private InboundMessageProcessor inboundMessageProcessor;

    public void initStreamGroup() {
        inboundMessageGateway.initStreamGroup();
    }

    @Scheduled(initialDelay = 3000, fixedDelay = 2000)
    public void consumeMessages() {
        Map<StreamMessageId, Map<String, String>> messages = inboundMessageGateway.readNextBatch(BATCH_SIZE);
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
                System.err.println("统一入站消费处理失败, RedisID: " + redisId + ", error: " + e.getMessage());
            }
        }

        inboundMessageGateway.acknowledge(ackIds);
    }
}
