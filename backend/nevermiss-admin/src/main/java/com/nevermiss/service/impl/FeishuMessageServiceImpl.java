package com.nevermiss.service.impl;

import com.lark.oapi.core.utils.Jsons;
import com.lark.oapi.event.EventDispatcher;
import com.lark.oapi.event.cardcallback.P2CardActionTriggerHandler;
import com.lark.oapi.event.cardcallback.P2URLPreviewGetHandler;
import com.lark.oapi.event.cardcallback.model.CallBackToast;
import com.lark.oapi.event.cardcallback.model.P2CardActionTrigger;
import com.lark.oapi.event.cardcallback.model.P2CardActionTriggerResponse;
import com.lark.oapi.event.cardcallback.model.P2URLPreviewGet;
import com.lark.oapi.event.cardcallback.model.P2URLPreviewGetResponse;
import com.lark.oapi.event.cardcallback.model.URLPreviewGetInline;
import com.lark.oapi.service.contact.v3.model.GetUserReq;
import com.lark.oapi.service.contact.v3.model.GetUserResp;
import com.lark.oapi.service.contact.v3.model.User;
import com.lark.oapi.service.im.ImService;
import com.lark.oapi.service.im.v1.model.GetChatMembersReq;
import com.lark.oapi.service.im.v1.model.GetChatMembersResp;
import com.lark.oapi.service.im.v1.model.GetChatMembersRespBody;
import com.lark.oapi.service.im.v1.model.GetChatReq;
import com.lark.oapi.service.im.v1.model.GetChatResp;
import com.lark.oapi.service.im.v1.model.GetChatRespBody;
import com.lark.oapi.service.im.v1.model.ListMember;
import com.lark.oapi.service.im.v1.model.P2ChatMemberBotAddedV1;
import com.lark.oapi.service.im.v1.model.P2MessageReceiveV1;
import com.lark.oapi.ws.Client;
import com.nevermiss.model.dto.GroupCreateDTO;
import com.nevermiss.model.dto.UserGroupRelationCreateDTO;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.entity.SysUserGroupRelation;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.mapper.SysUserGroupRelationMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.vo.GroupVO;
import com.nevermiss.service.FeishuMessageService;
import com.nevermiss.service.GroupService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.redisson.api.RStream;
import org.redisson.api.RedissonClient;
import org.redisson.api.stream.StreamAddArgs;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.util.HashMap;
import java.util.Map;

/**
 * 飞书消息与事件核心接入服务
 * 职责：
 * 1. 监听飞书的实时事件（WebSocket长连接）
 * 2. 处理群聊信息同步、人员同步
 * 3. 接收聊天消息，并作为"生产者"将元数据丢入 Redis Stream，实现削峰填谷
 */
@Service
public class FeishuMessageServiceImpl implements FeishuMessageService {

    // Redis 消息队列的 Topic 名称，消费者侧会监听这个 Key
    private static final String STREAM_KEY = "feishu:message:stream";
    private static final ObjectMapper OBJECT_MAPPER = new ObjectMapper();

    @Value("${feishu.app-id}")
    private String appId;

    @Value("${feishu.app-secret}")
    private String appSecret;

    @Autowired
    private RedissonClient redissonClient;

    @Autowired
    private SysGroupMapper sysGroupMapper;

    @Autowired
    private SysUserMapper sysUserMapper;

    @Autowired
    private SysUserGroupRelationMapper sysUserGroupRelationMapper;

    @Autowired
    private GroupService groupService;

    // 飞书长连接客户端 (用于接收事件)
    private Client client;
    // 飞书 API 客户端 (用于主动调用，如获取群信息)
    private com.lark.oapi.Client apiClient;

    /**
     * 核心事件路由引擎 (EventDispatcher)
     * 在这里注册所有需要监听的飞书回调事件
     */
    private final EventDispatcher eventHandler = EventDispatcher.newBuilder("", "")

            // 消息卡片交互事件 (如点击了某张卡片的按钮)
            .onP2CardActionTrigger(new P2CardActionTriggerHandler() {
                @Override
                public P2CardActionTriggerResponse handle(P2CardActionTrigger event) {
                    System.out.printf("[P2CardActionTrigger] %s%n", Jsons.DEFAULT.toJson(event.getEvent()));
                    P2CardActionTriggerResponse resp = new P2CardActionTriggerResponse();
                    CallBackToast toast = new CallBackToast();
                    toast.setType("info");
                    toast.setContent("card action received");
                    resp.setToast(toast);
                    return resp;
                }
            })

            // URL 预览事件 (群里发链接时触发)
            .onP2URLPreviewGet(new P2URLPreviewGetHandler() {
                @Override
                public P2URLPreviewGetResponse handle(P2URLPreviewGet event) {
                    System.out.printf("[P2URLPreviewGet] %s%n", Jsons.DEFAULT.toJson(event.getEvent()));
                    P2URLPreviewGetResponse resp = new P2URLPreviewGetResponse();
                    URLPreviewGetInline inline = new URLPreviewGetInline();
                    inline.setTitle("preview from java sdk");
                    resp.setInline(inline);
                    return resp;
                }
            })

            //机器人被拉入群聊事件 (自动化入库的核心)
            .onP2ChatMemberBotAddedV1(new ImService.P2ChatMemberBotAddedV1Handler() {
                @Override
                public void handle(P2ChatMemberBotAddedV1 event) {
                    String chatId = extractBotAddedChatId(event.getEvent());

                    // 机器人进群后，立刻主动去拉取群基础信息和群成员，完成系统内的数据初始化
                    fetchAndSaveGroupInfo(chatId);
                    addGroupMember(chatId);
                }
            })

            //接收到新消息事件 (系统最核心的数据源)
            .onP2MessageReceiveV1(new ImService.P2MessageReceiveV1Handler() {
                @Override
                public void handle(P2MessageReceiveV1 event) {
                    Map<String, String> entries = buildMessageStreamEntries(
                            event.getEvent().getMessage(),
                            event.getEvent().getSender()
                    );
                    // 将轻量级的元数据丢入 Redis Stream
                    // 由消费者去异步拉取、存库以及下载文件
                    RStream<String, String> redissonStream = redissonClient.getStream(STREAM_KEY);
                    redissonStream.add(StreamAddArgs.entries(entries));
                }
            })
            .build();

    /**
     * 启动飞书 WebSocket 监听服务
     * 在 Spring Boot 启动完成后调用
     */
    @Override
    public void startService() {
        client = new Client.Builder(appId, appSecret)
                .eventHandler(eventHandler)
                .build();
        client.start();
    }

    /**
     * 从机器人入群事件载荷中提取必填 chatId（缺失或为空时失败）。
     */
    String extractBotAddedChatId(Object eventPayload) {
        JsonNode eventNode = OBJECT_MAPPER.valueToTree(eventPayload);
        return requireText(eventNode, "chatId");
    }

    /**
     * 将飞书消息与发送者载荷解析为写入 Redis Stream 的字段 Map。
     * 必填字段（messageId / tenantKey / senderId.openId / chatId）缺失时显式抛错。
     */
    Map<String, String> buildMessageStreamEntries(Object messagePayload, Object senderPayload) {
        JsonNode messageJson = OBJECT_MAPPER.valueToTree(messagePayload);
        JsonNode senderJson = OBJECT_MAPPER.valueToTree(senderPayload);
        String rawContent = optText(messageJson, "content", "{}");
        JsonNode contentJson = parseContent(rawContent);

        // 提取核心元数据（必填字段缺失即失败）
        String messageId = requireText(messageJson, "messageId");
        String tenantId = requireText(senderJson, "tenantKey");
        String senderOpenId = requireText(requireObject(senderJson, "senderId"), "openId");
        String chatId = requireText(messageJson, "chatId");
        String messageType = optText(messageJson, "messageType", "text");
        String parentId = optText(messageJson, "parentId", ""); // 飞书盖楼回复的关联ID

        // 提取多模态数据 (文本/图片/文件)
        String text = optText(contentJson, "text", null);
        String imageKey = optText(contentJson, "image_key", null);
        String fileKey = optText(contentJson, "file_key", null);
        String fileName = optText(contentJson, "file_name", null);

        // 组装要发送到 Redis Stream 的 Map 载荷
        Map<String, String> entries = new HashMap<>();
        entries.put("tenant_id", tenantId);
        entries.put("chat_id", chatId);
        entries.put("idempotency_key", tenantId + ":" + messageId); // 幂等键，防止飞书重发导致重复入库
        entries.put("platform_type", "1"); // 1 代表飞书
        entries.put("message_id", messageId);
        entries.put("sender_open_id", senderOpenId);
        entries.put("message_type", messageType);
        entries.put("raw_payload", messageJson.toString()); // 保留原始 JSON 备用

        // 动态塞入多模态字段，不为空才放入，节约内存
        if (text != null && !text.isBlank()) entries.put("text", text);
        if (imageKey != null && !imageKey.isBlank()) entries.put("image_key", imageKey);
        if (fileKey != null && !fileKey.isBlank()) entries.put("file_key", fileKey);
        if (fileName != null && !fileName.isBlank()) entries.put("file_name", fileName);
        if (!parentId.isEmpty()) entries.put("parent_id", parentId);
        System.out.println("messageType=" + messageType + ", content=" + optText(messageJson, "content", ""));
        return entries;
    }

    /**
     * 安全地解析飞书的 Content JSON 字符串；非法内容兜底为空对象。
     */
    JsonNode parseContent(String content) {
        if (content == null || content.isBlank()) {
            return OBJECT_MAPPER.createObjectNode();
        }
        try {
            JsonNode node = OBJECT_MAPPER.readTree(content);
            return (node != null && node.isObject()) ? node : OBJECT_MAPPER.createObjectNode();
        } catch (Exception ignored) {
            return OBJECT_MAPPER.createObjectNode();
        }
    }

    private static String requireText(JsonNode node, String field) {
        if (node == null || !node.hasNonNull(field)) {
            throw new IllegalArgumentException("Missing required field: " + field);
        }
        String value = node.get(field).asText();
        if (value == null || value.isEmpty()) {
            throw new IllegalArgumentException("Empty required field: " + field);
        }
        return value;
    }

    private static JsonNode requireObject(JsonNode node, String field) {
        if (node == null || !node.hasNonNull(field) || !node.get(field).isObject()) {
            throw new IllegalArgumentException("Missing required object field: " + field);
        }
        return node.get(field);
    }

    private static String optText(JsonNode node, String field, String defaultValue) {
        if (node == null || !node.hasNonNull(field)) {
            return defaultValue;
        }
        return node.get(field).asText(defaultValue);
    }

    /**
     * 主动调用飞书 OpenAPI 获取群聊详情，并将其注册到我们系统的 sys_group 表中
     * @param openChatId 飞书群组ID
     */
    private void fetchAndSaveGroupInfo(String openChatId) {
        try {
            GetChatReq request = GetChatReq.newBuilder().chatId(openChatId).build();
            apiClient = new com.lark.oapi.Client.Builder(appId, appSecret).build();
            GetChatResp response = apiClient.im().chat().get(request);

            if (response.getCode() != 0) {
                System.out.println("获取群聊信息失败: " + response.getCode() + ", msg: " + response.getMsg());
                return;
            }

            GetChatRespBody chatInfo = response.getData();

            // 组装 Group DTO 落库
            GroupCreateDTO createDto = new GroupCreateDTO();
            createDto.setTenantId(chatInfo.getTenantKey());
            createDto.setPlatformType(1);
            createDto.setOpenChatId(openChatId);
            createDto.setName(chatInfo.getName());
            createDto.setMemberCount(chatInfo.getUserCount() != null ? Integer.valueOf(chatInfo.getUserCount()) : 0);
            createDto.setAvatarUrl(chatInfo.getAvatar());
            createDto.setStatus(1);

            // 群主：平台群聊 ≠ NeverMiss 账号，这里只留平台侧身份。
            // 权限判定只看 ownerId；ownerName 仅用于群聊卡片展示。解析失败
            // 不影响同步（宁可不显示群主，也不要让整个同步失败）。
            createDto.setOwnerId(chatInfo.getOwnerId());
            createDto.setOwnerName(resolveOwnerName(chatInfo.getOwnerId()));

            // 必须用 upsert：createGroup 是无条件 INSERT，而同一群二次同步
            // （机器人重复进群、或为补齐群主信息重新拉取）会撞唯一键。
            Long groupId = groupService.upsertGroup(createDto);
            GroupVO groupVo = groupService.getGroupById(groupId);
            if (groupVo != null) {
                System.out.println("群组已同步: " + groupVo.getName());
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    /**
     * 解析群主显示名。
     *
     * <p>先用库内已有的用户档案（群成员同步时会补齐昵称），查不到再问飞书。
     * 两步都可能失败——群主未必是已同步成员，飞书也可能因权限拒绝——
     * 因此**任何失败都只返回 null**，不抛异常：群主名字缺失只影响展示，
     * 不应让群信息同步整体失败。权限判定不依赖该字段。
     */
    private String resolveOwnerName(String ownerOpenId) {
        if (ownerOpenId == null || ownerOpenId.isBlank()) {
            return null;
        }
        try {
            String local = groupService.getUserNameByOpenId(ownerOpenId);
            if (local != null && !local.isBlank()) {
                return local;
            }
        } catch (Exception e) {
            System.err.println("查询群主本地档案失败: openId=" + ownerOpenId + ", msg=" + e.getMessage());
        }
        try {
            User owner = fetchUserDetailByOpenId(ownerOpenId);
            return owner == null ? null : owner.getName();
        } catch (Exception e) {
            System.err.println("获取群主飞书资料失败: openId=" + ownerOpenId + ", msg=" + e.getMessage());
            return null;
        }
    }

    /**
     * 批量拉取飞书群成员，并将用户以及“用户-群组”的订阅关系入库
     * 这是实现“千人千面”权限隔离的底层保障
     * @param openChatId 飞书群组ID
     */
    public void addGroupMember(String openChatId) {
        try {
            GetChatMembersReq request = GetChatMembersReq.newBuilder().chatId(openChatId).build();
            apiClient = new com.lark.oapi.Client.Builder(appId, appSecret).build();
            GetChatMembersResp response = apiClient.im().chatMembers().get(request);

            if (response.getCode() != 0) {
                System.err.println("获取群成员失败: " + response.getCode() + ", msg: " + response.getMsg());
                return;
            }

            GetChatMembersRespBody data = response.getData();
            SysGroup sysGroup = sysGroupMapper.selectByPlatformAndChatId(1, openChatId);
            if (sysGroup == null) {
                System.err.println("未找到对应群组: " + openChatId);
                return;
            }

            ListMember[] members = data.getItems();
            if (members == null || members.length == 0) {
                return;
            }

            Long groupId = sysGroup.getId();
            for (ListMember member : members) {
                try {
                    String openId = member.getMemberId();
                    String tenantId = member.getTenantKey();
                    String name = member.getName();
                    if (openId == null || openId.isBlank()) continue;

                    User feishuUser = fetchUserDetailByOpenId(openId);

                    // 同步用户信息 (若不存在则创建)
                    SysUser sysUser = sysUserMapper.selectByPlatformAndOpenId(1, openId);
                    Long userId;
                    if (sysUser == null) {
                        sysUser = new SysUser();
                        sysUser.setTenantId(tenantId);
                        sysUser.setPlatformType(1);
                        sysUser.setOpenId(openId);
                        sysUser.setStatus(2);
                        applyFeishuUserProfile(sysUser, feishuUser, name, openId);
                        sysUserMapper.insert(sysUser);
                    } else if (applyFeishuUserProfile(sysUser, feishuUser, name, openId)) {
                        sysUserMapper.updateById(sysUser);
                    }
                    userId = sysUser.getId();

                    // 建立多对多的关联关系 (sys_user_group_relation)
                    SysUserGroupRelation existingRelation =
                            sysUserGroupRelationMapper.selectByUserAndGroup(userId, groupId);
                    if (existingRelation == null) {
                        UserGroupRelationCreateDTO relationDTO = new UserGroupRelationCreateDTO();
                        relationDTO.setUserId(userId);
                        relationDTO.setGroupId(groupId);
                        relationDTO.setIsMonitoring(0); // 默认不开启监控，留给用户自行开启
                        SysUserGroupRelation relation = relationDTO.toEntity();
                        sysUserGroupRelationMapper.insert(relation);
                    }
                } catch (Exception e) {
                    System.err.println("处理单体群成员失败: " + e.getMessage());
                }
            }

            // 更新群人数缓存
            sysGroup.setMemberCount(members.length);
            sysGroupMapper.updateById(sysGroup);

        } catch (Exception e) {
            System.err.println("同步群成员全局异常: " + e.getMessage());
        }
    }

    /**
     * 飞书“获取用户信息”接口：
     * GET /open-apis/contact/v3/users/{user_id}?user_id_type=open_id
     * 用于在机器人进群同步成员时补齐手机号，支撑当前手机号登录。
     */
    private User fetchUserDetailByOpenId(String openId) {
        try {
            GetUserReq request = GetUserReq.newBuilder()
                    .userId(openId)
                    .userIdType("open_id")
                    .departmentIdType("open_department_id")
                    .build();

            apiClient = new com.lark.oapi.Client.Builder(appId, appSecret).build();
            GetUserResp response = apiClient.contact().v3().user().get(request);
            if (response.getCode() != 0) {
                System.err.println("获取飞书用户详情失败: openId=" + openId
                        + ", code=" + response.getCode()
                        + ", msg=" + response.getMsg());
                return null;
            }
            return response.getData() == null ? null : response.getData().getUser();
        } catch (Exception e) {
            System.err.println("获取飞书用户详情异常: openId=" + openId + ", msg=" + e.getMessage());
            return null;
        }
    }

    private boolean applyFeishuUserProfile(SysUser sysUser, User feishuUser, String fallbackName, String openId) {
        boolean changed = false;
        changed |= setIfChanged(sysUser::getNickname, sysUser::setNickname,
                firstNotBlank(feishuUser == null ? null : feishuUser.getName(), fallbackName, buildFallbackName(openId)));
        changed |= setIfChanged(sysUser::getUnionId, sysUser::setUnionId,
                feishuUser == null ? null : feishuUser.getUnionId());
        changed |= setIfChanged(sysUser::getEmail, sysUser::setEmail,
                firstNotBlank(feishuUser == null ? null : feishuUser.getEnterpriseEmail(), feishuUser == null ? null : feishuUser.getEmail()));
        changed |= setIfChanged(sysUser::getMobile, sysUser::setMobile,
                normalizeMobile(feishuUser == null ? null : feishuUser.getMobile()));
        changed |= setIfChanged(sysUser::getAvatarUrl, sysUser::setAvatarUrl,
                getAvatarUrl(feishuUser));
        return changed;
    }

    private String getAvatarUrl(User feishuUser) {
        if (feishuUser == null || feishuUser.getAvatar() == null) return null;
        return firstNotBlank(
                feishuUser.getAvatar().getAvatarOrigin(),
                feishuUser.getAvatar().getAvatar640(),
                feishuUser.getAvatar().getAvatar240(),
                feishuUser.getAvatar().getAvatar72()
        );
    }

    private String normalizeMobile(String mobile) {
        if (mobile == null) return null;
        String normalized = mobile.trim();
        if (normalized.startsWith("+86") && normalized.length() == 14) {
            return normalized.substring(3);
        }
        return normalized;
    }

    private String buildFallbackName(String openId) {
        if (openId == null || openId.isBlank()) return "飞书用户";
        return "user_" + openId.substring(Math.max(0, openId.length() - 8));
    }

    private String firstNotBlank(String... values) {
        if (values == null) return null;
        for (String value : values) {
            if (value != null && !value.isBlank()) {
                return value.trim();
            }
        }
        return null;
    }

    private boolean setIfChanged(java.util.function.Supplier<String> getter,
                                 java.util.function.Consumer<String> setter,
                                 String value) {
        if (value == null || value.isBlank()) return false;
        String current = getter.get();
        if (value.equals(current)) return false;
        setter.accept(value);
        return true;
    }
}
