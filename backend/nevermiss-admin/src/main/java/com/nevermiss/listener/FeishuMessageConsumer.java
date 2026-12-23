package com.nevermiss.listener;

import com.nevermiss.model.dto.RawMessageCreateDTO;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.service.GroupService;
import org.apache.commons.codec.digest.DigestUtils;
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
 * 飞书消息异步消费网关 (Redis Stream Consumer)
 * 职责：
 * 异步拉取 webhook 写入 Redis 的原始消息，彻底解耦飞书的推送与本地的落库。
 * L1 级清洗：无情过滤低价值闲聊（“收到”、“好的”），节约后续 AI 算力与 Token 成本。
 * 结构化入库：将过滤后的高质量数据转化为 DTO，落入 MySQL (raw_message) 等待 系统调度。
 */
@Component
public class FeishuMessageConsumer {
    // 必须与生产端 (FeishuMessageServiceImpl) 保持完全一致的 Topic
    private static final String STREAM_KEY = "feishu:message:stream";
    // 消费组名称：天然支持分布式部署，多个节点共用一个 Group 时，消息会被负载均衡
    private static final String GROUP_NAME = "worker_group_1";
    // 消费者名称：建议在集群环境下使用 UUID 或机器 IP 动态生成，当前单机模式写死即可
    private static final String CONSUMER_NAME = "worker_1";

    @Autowired
    private RedissonClient redissonClient;

    @Autowired
    private SysGroupMapper sysGroupMapper;

    @Autowired
    private GroupService groupService;

    /**
     * 容器启动时初始化消费组
     * 保证 Redis 中存在该 Stream 和 Group，防止初次读取时报错
     */
    public void initStreamGroup() {
        RStream<String, String> stream = redissonClient.getStream(STREAM_KEY);
        try {
            // makeStream() 表示如果 stream 不存在则自动创建
            stream.createGroup(StreamCreateGroupArgs.name(GROUP_NAME).makeStream());
        } catch (Exception e) {
            // BUSYGROUP 表示消费组已存在，是正常现象，忽略即可
            if (e.getMessage() == null || !e.getMessage().contains("BUSYGROUP")) {
                System.err.println("初始化 Stream 消费组失败: " + e.getMessage());
            }
        }
    }

    /**
     * 脉冲式拉取：每 3 秒去 Redis 看一眼有没有新消息
     * fixedDelay 保证了上一波处理完再等3秒，不会因为处理慢而导致线程堆积
     */
    @Scheduled(fixedDelay = 3000)
    public void consumeMessages() {
        RStream<String, String> stream = redissonClient.getStream(STREAM_KEY);

        // 【拉取消息】从消费组中读取尚未被交付 (neverDelivered) 的消息，每次最多咬下 10 条
        Map<StreamMessageId, Map<String, String>> messages = stream.readGroup(
                GROUP_NAME,
                CONSUMER_NAME,
                StreamReadGroupArgs.neverDelivered().count(10)
        );

        if (messages == null || messages.isEmpty()) {
            return; // 队列为空，岁月静好
        }

        List<StreamMessageId> ackIds = new ArrayList<>();

        // 【解析与 L1 清洗】
        for (Map.Entry<StreamMessageId, Map<String, String>> entry : messages.entrySet()) {
            StreamMessageId redisId = entry.getKey();
            Map<String, String> fieldMap = entry.getValue();
            try {
                String messageType = fieldMap.getOrDefault("message_type", "text");
                String text = fieldMap.get("text");

                // L1 防御阵线：如果是毫无营养的文本废话，直接丢弃，但必须加进 ACK 列表！
                if (isLowValueText(messageType, text)) {
                    ackIds.add(redisId);
                    continue;
                }

                // 【组装实体】将 Map 转换为强类型的 DTO
                RawMessageCreateDTO dto = new RawMessageCreateDTO();
                dto.setMessageId(fieldMap.get("message_id"));
                // 将飞书的 chat_id 翻译为我们系统的业务主键 group_id
                dto.setGroupId(sysGroupMapper.selectGroupIdByChatId(
                        fieldMap.get("platform_type"),
                        fieldMap.get("chat_id")
                ));

                //核心多模态元数据注入
                dto.setText(text);
                dto.setMessageType(messageType);
                dto.setImageKey(fieldMap.get("image_key"));
                dto.setFileKey(fieldMap.get("file_key"));
                dto.setFileName(fieldMap.get("file_name"));
                dto.setSenderOpenId(fieldMap.get("sender_open_id"));
                dto.setTenantId(fieldMap.get("tenant_id"));
                dto.setPlatformType(Integer.parseInt(fieldMap.get("platform_type")));
                dto.setIdempotencyKey(fieldMap.get("idempotency_key")); // 极重要：防止 MySQL 唯一索引冲突
                dto.setParentId(fieldMap.getOrDefault("parent_id", ""));
                dto.setEventId(fieldMap.getOrDefault("event_id", ""));
                dto.setRawPayload(fieldMap.get("raw_payload")); // 留存原始案发现场，方便排查

                // 【哈希指纹】计算文本的 SHA-256，用于后续可能的严格去重
                if (text != null && !text.isBlank()) {
                    dto.setTextHash(DigestUtils.sha256Hex(text));
                }

                //落盘 MySQL
                groupService.saveMessage(dto);

                // 只有成功落库的消息，才允许被 ACK
                ackIds.add(redisId);

            } catch (Exception e) {
                // 如果单条消息处理失败，不要把它加进 ackIds
                // 这样 Redis 依然保留这条消息为 Pending 状态，后续可以通过 XPENDING 机制进行死信恢复
                System.err.println("处理消息失败, RedisID: " + redisId + ", error: " + e.getMessage());
            }
        }

        //【批量确认】告诉 Redis："这批消息我吃进肚子里了，你可以删掉了"
        if (!ackIds.isEmpty()) {
            stream.ack(GROUP_NAME, ackIds.toArray(new StreamMessageId[0]));
        }
    }

    /**
     * L1 智能文本过滤器
     * 规则：
     * 1. 如果不是纯文本 (如图片、文件)，一律视为高价值资产，放行！
     * 2. 文本长度小于 2 或是常见的无脑回复，直接斩杀！
     */
    private boolean isLowValueText(String messageType, String text) {
        if (!"text".equalsIgnoreCase(messageType)) {
            return false; // 文件和图片绝对不能被当废话扔掉！
        }
        if (text == null || text.trim().length() < 2) {
            return true; // 过滤单个字符或空消息
        }
        String normalized = text.trim();
        return "收到".equals(normalized) || "好的".equals(normalized) || "ok".equalsIgnoreCase(normalized);
    }
}