package com.nevermiss.ingestion;

import org.redisson.api.StreamMessageId;

import java.util.List;
import java.util.Map;

/**
 * 统一入站消息队列网关（屏蔽具体 Stream Key 与 Redisson API）。
 */
public interface InboundMessageGateway {

    /**
     * 初始化消费组（幂等）。
     */
    void initStreamGroup();

    /**
     * 将规范化消息投递至统一入站队列，返回队列消息 ID。
     */
    String publish(NormalizedInboundMessage message);

    /**
     * 从消费组拉取尚未投递的消息批次。
     */
    Map<StreamMessageId, Map<String, String>> readNextBatch(int maxCount);

    /**
     * 批量确认已成功处理（或经 L1 清洗丢弃）的消息。
     */
    void acknowledge(List<StreamMessageId> ids);
}
