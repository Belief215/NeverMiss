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
import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.ingestion.InboundMessageGateway;
import com.nevermiss.ingestion.NormalizedInboundMessage;
import com.nevermiss.ingestion.feishu.FeishuMessageAdapter;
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
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.util.Map;

/**
 * 飞书平台适配服务（统一入站地基的适配对象之一）。
 *
 * <p>职责收敛为：
 * 1. 维护飞书 WebSocket 长连接事件监听；
 * 2. 同步飞书群聊与群成员通讯录档案；
 * 3. 通过 {@link FeishuMessageAdapter} 将飞书消息适配为 {@link NormalizedInboundMessage}，
 *    并投递至统一入站网关 {@link InboundMessageGateway}。
 */
@Service
public class FeishuMessageServiceImpl implements FeishuMessageService {

    private final FeishuMessageAdapter feishuMessageAdapter = new FeishuMessageAdapter();

    @Value("${feishu.app-id}")
    private String appId;

    @Value("${feishu.app-secret}")
    private String appSecret;

    @Autowired
    private InboundMessageGateway inboundMessageGateway;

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

            // 接收到新消息事件：通过 FeishuMessageAdapter 规范化后投递至统一入站网关
            .onP2MessageReceiveV1(new ImService.P2MessageReceiveV1Handler() {
                @Override
                public void handle(P2MessageReceiveV1 event) {
                    NormalizedInboundMessage normalized = feishuMessageAdapter.adapt(
                            event.getEvent().getMessage(),
                            event.getEvent().getSender()
                    );
                    inboundMessageGateway.publish(normalized);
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
        return feishuMessageAdapter.extractBotAddedChatId(eventPayload);
    }

    /**
     * 将飞书消息与发送者载荷适配为统一入站模型的 Stream 字段 Map（保留包内入口兼容单测）。
     */
    Map<String, String> buildMessageStreamEntries(Object messagePayload, Object senderPayload) {
        return feishuMessageAdapter.adapt(messagePayload, senderPayload).toStreamEntries();
    }

    /**
     * 安全地解析飞书的 Content JSON 字符串；非法内容兜底为空对象。
     */
    JsonNode parseContent(String content) {
        return feishuMessageAdapter.parseContent(content);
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
            String local = groupService.getUserNameByOpenId(PlatformType.FEISHU.getCode(), ownerOpenId);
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
