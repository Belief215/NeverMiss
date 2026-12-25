package com.nevermiss.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.InsightFilterType;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.dto.GroupCreateDTO;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.dto.RawMessageCreateDTO;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.model.mapper.ExtractedItemMapper;
import com.nevermiss.model.mapper.RawMessageMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.query.HistoryQuery;
import com.nevermiss.model.query.HomeTodayKeyTaskQuery;
import com.nevermiss.model.query.HomeWorkScheduleQuery;
import com.nevermiss.model.query.InsightQuery;
import com.nevermiss.model.vo.ExtractedItemVO;
import com.nevermiss.model.vo.FileInfoVO;
import com.nevermiss.model.vo.GroupVO;
import com.nevermiss.model.vo.HistoryStatsVO;
import com.nevermiss.model.vo.InsightContextMessageVO;
import com.nevermiss.model.vo.InsightStatsVO;
import com.nevermiss.service.FeishuResourceDownloadService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.MinioStorageService;
import com.nevermiss.service.model.DownloadedFileResource;
import com.nevermiss.service.model.ObjectStorageResult;
import com.nevermiss.service.resource.PlatformResourceDownloaderRegistry;
import org.springframework.beans.BeanUtils;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.YearMonth;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * 群组业务实现类
 * 负责群组管理、原始消息存储、关键信息（任务/日程）提取及查询
 */
@Service
public class GroupServiceImpl implements GroupService {

    /**
     * 无可见群组时使用的哨兵值：命中该 group_id 的可能性为零，
     * 从而让查询返回空结果，而不是退化为"查询全部数据"。
     */
    static final Long NO_VISIBLE_GROUP_ID = -1L;

    private static final DateTimeFormatter FILE_TIME_FORMATTER = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    private static final DateTimeFormatter FILE_OBJECT_DATE_FORMATTER = DateTimeFormatter.BASIC_ISO_DATE;

    @Autowired
    private SysGroupMapper sysGroupMapper;
    @Autowired
    private RawMessageMapper rawMessageMapper;
    @Autowired
    private SysUserMapper sysUserMapper;
    @Autowired
    private ExtractedItemMapper extractedItemMapper;
    @Autowired
    private SysFileMapper sysFileMapper;
    @Autowired
    private MinioStorageService minioStorageService;
    @Autowired
    private com.nevermiss.model.mapper.GeneratedDocumentMapper generatedDocumentMapper;

    /** 参考文件选择器单次扫描上限（每类来源），防止内存合并时拉取过多。 */
    private static final int PICKER_SCAN_LIMIT = 500;
    @Autowired(required = false)
    private PlatformResourceDownloaderRegistry resourceDownloaderRegistry;
    @Autowired(required = false)
    private FeishuResourceDownloadService feishuResourceDownloadService;

    /**
     * 创建新群组
     */
    @Override
    public Long createGroup(GroupCreateDTO groupCreateDTO) {
        SysGroup sysGroup = new SysGroup();
        BeanUtils.copyProperties(groupCreateDTO, sysGroup);
        sysGroup.setCreatedAt(LocalDateTime.now());
        sysGroup.setUpdatedAt(LocalDateTime.now());
        sysGroup.setId(null); // 确保主键由数据库生成
        sysGroupMapper.insert(sysGroup);
        return sysGroup.getId();
    }

    /**
     * 幂等写入群组基础信息：已存在则更新，不存在才插入。
     *
     * <p>与 {@link #createGroup} 的区别只在「已存在」时的行为——后者无条件
     * INSERT，会在 `uk_platform_chatid` 上撞键。同步路径必须走本方法。
     */
    @Override
    public Long upsertGroup(GroupCreateDTO groupCreateDTO) {
        SysGroup existing = sysGroupMapper.selectByPlatformAndChatId(
                groupCreateDTO.getPlatformType(), groupCreateDTO.getOpenChatId());
        if (existing == null) {
            return createGroup(groupCreateDTO);
        }
        // 只更新来源侧可变的字段；主键、租户、平台与群聊 ID 属身份，不覆盖。
        SysGroup update = new SysGroup();
        update.setId(existing.getId());
        update.setName(groupCreateDTO.getName());
        update.setMemberCount(groupCreateDTO.getMemberCount());
        update.setAvatarUrl(groupCreateDTO.getAvatarUrl());
        update.setOwnerId(groupCreateDTO.getOwnerId());
        update.setOwnerName(groupCreateDTO.getOwnerName());
        update.setStatus(groupCreateDTO.getStatus());
        update.setUpdatedAt(LocalDateTime.now());
        sysGroupMapper.updateById(update);
        return existing.getId();
    }

    /**
     * 获取详情
     */
    @Override
    public GroupVO getGroupById(Long groupId) {
        SysGroup sysGroup = sysGroupMapper.selectById(groupId);
        if (sysGroup == null) {
            return null;
        }
        GroupVO groupVO = new GroupVO();
        BeanUtils.copyProperties(sysGroup, groupVO);
        return groupVO;
    }

    /**
     * 保存来自 IM 端的原始消息
     */
    @Override
    public Long saveMessage(RawMessageCreateDTO rawMessageCreateDTO) {
        RawMessage rawMessage = new RawMessage();
        BeanUtils.copyProperties(rawMessageCreateDTO, rawMessage);
        rawMessage.setCreatedAt(LocalDateTime.now());
        rawMessage.setUpdatedAt(LocalDateTime.now());
        rawMessageMapper.insert(rawMessage);
        return rawMessage.getId();
    }

    /**
     * 获取尚未被 AI 处理提取的消息列表
     */
    @Override
    public List<RawMessage> getPendingMessages() {
        return rawMessageMapper.getPendingMessages();
    }

    /**
     * 根据第三方平台 OpenId 换取系统用户名（兼容旧单参调用）
     */
    @Override
    public String getUserNameByOpenId(String openId) {
        return sysUserMapper.getUserNameByOpenId(openId);
    }

    /**
     * 按平台类型 + OpenID 换取系统用户名，避免多平台同 ID 碰撞。
     */
    @Override
    public String getUserNameByOpenId(Integer platformType, String openId) {
        if (platformType == null) {
            return sysUserMapper.getUserNameByOpenId(openId);
        }
        return sysUserMapper.getUserNameByPlatformAndOpenId(platformType, openId);
    }

    /**
     * 批量更新原始消息的处理状态（如：已提取、提取失败等）
     */
    @Override
    public void updateProcessedStatus(List<RawMessage> messages, int processed) {
        for (RawMessage message : messages) {
            rawMessageMapper.updateProcessedStatus(message.getId(), processed);
        }
    }

    /**
     * 批量保存从 AI 中提取出的任务/日程项
     */
    @Override
    public void saveBatch(List<ExtractedItem> extractedItems) {
        for (ExtractedItem extractedItem : extractedItems) {
            extractedItem.setCreatedAt(LocalDateTime.now());
            extractedItem.setUpdatedAt(LocalDateTime.now());
            extractedItemMapper.insert(extractedItem);
        }
    }

    @Override
    public List<ExtractedItem> applyAiExtractionResults(List<AiExtractedItemResultDTO> results, Long groupId, String tenantId) {
        if (results == null || results.isEmpty()) {
            return Collections.emptyList();
        }
        validateAiResults(results);
        List<ExtractedItem> affectedItems = new ArrayList<>();
        for (AiExtractedItemResultDTO result : results) {
            Integer action = result.getAction() == null ? 0 : result.getAction();
            if (action == 0) {
                ExtractedItem inserted = toNewExtractedItem(result, groupId, tenantId);
                extractedItemMapper.insert(inserted);
                affectedItems.add(inserted);
                continue;
            }
            ExtractedItem target = findValidAiTarget(result.getTargetId(), groupId, tenantId);
            if (target == null) {
                throw new IllegalStateException("AI lifecycle target is outside the current group or tenant");
            }
            mergeAiResultIntoTarget(target, result, action);
            extractedItemMapper.updateById(target);
            affectedItems.add(target);
        }
        return affectedItems;
    }

    private void validateAiResults(List<AiExtractedItemResultDTO> results) {
        for (AiExtractedItemResultDTO result : results) {
            if (result == null) {
                throw new IllegalStateException("AI lifecycle result must not be null");
            }
            int action = result.getAction() == null ? 0 : result.getAction();
            if (action < 0 || action > 2) {
                throw new IllegalStateException("AI lifecycle action is unsupported");
            }
            if (action == 0 && result.getTargetId() != null) {
                throw new IllegalStateException("new AI lifecycle result cannot have a target");
            }
            if (action != 0 && result.getTargetId() == null) {
                throw new IllegalStateException("existing AI lifecycle result requires a target");
            }
        }
    }

    private ExtractedItem toNewExtractedItem(AiExtractedItemResultDTO result, Long groupId, String tenantId) {
        ExtractedItem item = new ExtractedItem();
        item.setTenantId(tenantId);
        item.setGroupId(groupId);
        item.setSourceMsgIds(nonNullList(result.getSourceMsgIds()));
        item.setOwners(nonNullList(result.getOwners()));
        item.setItemType(result.getItemType());
        item.setTitle(result.getTitle());
        item.setContent(result.getContent());
        item.setPriority(result.getPriority());
        item.setDueTime(result.getDueTime());
        item.setAiReasoning(result.getAiReasoning());
        item.setImportancePercentage(result.getImportancePercentage());
        item.setTag(result.getTag());
        item.setFileCount(result.getFileCount() == null ? 0 : result.getFileCount());
        item.setStatus(0);
        item.setCreatedAt(LocalDateTime.now());
        item.setUpdatedAt(LocalDateTime.now());
        return item;
    }

    private ExtractedItem findValidAiTarget(Long targetId, Long groupId, String tenantId) {
        if (targetId == null || groupId == null || tenantId == null || tenantId.isBlank()) {
            return null;
        }
        ExtractedItem target = extractedItemMapper.selectById(targetId);
        if (target == null
                || !groupId.equals(target.getGroupId())
                || !tenantId.equals(target.getTenantId())
                || target.getStatus() != 0) {
            return null;
        }
        return target;
    }

    private void mergeAiResultIntoTarget(ExtractedItem target, AiExtractedItemResultDTO result, Integer action) {
        target.setSourceMsgIds(mergeStringLists(target.getSourceMsgIds(), result.getSourceMsgIds()));
        if (result.getOwners() != null && !result.getOwners().isEmpty()) {
            target.setOwners(result.getOwners());
        } else if (target.getOwners() == null) {
            target.setOwners(Collections.emptyList());
        }
        if (hasText(result.getItemType())) {
            target.setItemType(result.getItemType());
        }
        if (hasText(result.getTitle())) {
            target.setTitle(result.getTitle());
        }
        if (hasText(result.getContent())) {
            target.setContent(result.getContent());
        }
        if (hasText(result.getPriority())) {
            target.setPriority(result.getPriority());
        }
        if (result.getDueTime() != null) {
            target.setDueTime(result.getDueTime());
        }
        if (hasText(result.getAiReasoning())) {
            target.setAiReasoning(result.getAiReasoning());
        }
        if (result.getImportancePercentage() != null) {
            target.setImportancePercentage(result.getImportancePercentage());
        }
        if (hasText(result.getTag())) {
            target.setTag(result.getTag());
        }
        if (result.getFileCount() != null) {
            target.setFileCount(result.getFileCount());
        } else if (target.getFileCount() == null) {
            target.setFileCount(0);
        }
        if (action == 2) {
            target.setStatus(1);
        }
        target.setUpdatedAt(LocalDateTime.now());
    }

    private List<String> mergeStringLists(List<String> current, List<String> incoming) {
        LinkedHashMap<String, Boolean> merged = new LinkedHashMap<>();
        if (current != null) {
            current.stream().filter(this::hasText).forEach(value -> merged.put(value, Boolean.TRUE));
        }
        if (incoming != null) {
            incoming.stream().filter(this::hasText).forEach(value -> merged.put(value, Boolean.TRUE));
        }
        return new ArrayList<>(merged.keySet());
    }

    private List<String> nonNullList(List<String> values) {
        return values == null ? Collections.emptyList() : values;
    }

    private boolean hasText(String value) {
        return value != null && !value.isBlank();
    }

    /**
     * 获取洞察统计数据
     * 包括：今日新增洞察、待办的高优先级任务（P0/P1）、累计已分析的原始消息数（raw_message.processed = 2）
     */
    @Override
    public InsightStatsVO getStats(List<Long> groupIds) {
        InsightStatsVO stats = new InsightStatsVO();
        if (groupIds == null || groupIds.isEmpty()) {
            stats.setTodayInsightCount(0L);
            stats.setHighPriorityCount(0L);
            stats.setProcessedMessageCount(0L);
            return stats;
        }

        // 1. 统计今日新增洞察
        LambdaQueryWrapper<ExtractedItem> todayWrapper = new LambdaQueryWrapper<>();
        todayWrapper.in(ExtractedItem::getGroupId, groupIds)
                .ge(ExtractedItem::getCreatedAt, LocalDate.now().atStartOfDay());
        stats.setTodayInsightCount(extractedItemMapper.selectCount(todayWrapper));

        // 2. 统计待处理的高优先级 (P0/P1)
        LambdaQueryWrapper<ExtractedItem> highPriorityWrapper = new LambdaQueryWrapper<>();
        highPriorityWrapper.in(ExtractedItem::getGroupId, groupIds)
                .in(ExtractedItem::getPriority, Arrays.asList("P0", "P1"))
                .eq(ExtractedItem::getStatus, 0); // 0 为未完成
        stats.setHighPriorityCount(extractedItemMapper.selectCount(highPriorityWrapper));

        // 3. 统计累计已分析的原始消息数（命中 raw_message.idx_group_status (group_id, processed)）
        LambdaQueryWrapper<RawMessage> analyzedMessageWrapper = new LambdaQueryWrapper<>();
        analyzedMessageWrapper.in(RawMessage::getGroupId, groupIds)
                .eq(RawMessage::getProcessed, 2); // 2 为 AI 处理成功
        stats.setProcessedMessageCount(rawMessageMapper.selectCount(analyzedMessageWrapper));
        return stats;
    }

    /**
     * 洞察列表分页查询
     * 支持多种过滤类型：全部、截止日期排序、任务、紧急、文件、日程
     */
    @Override
    public PageDTO<ExtractedItemVO> queryInsightResultList(InsightQuery query, List<Long> groupIds) {
        InsightFilterType filterType = query.getFilterType() == null
                ? InsightFilterType.ALL
                : query.getFilterType();
        long current = (query.getCurrent() == null || query.getCurrent() <= 0) ? 1L : query.getCurrent();
        long size = (query.getSize() == null || query.getSize() <= 0) ? 10L : query.getSize();
        Page<ExtractedItem> page = new Page<>(current, size);
        LambdaQueryWrapper<ExtractedItem> queryWrapper = new LambdaQueryWrapper<>();
        // 基础条件：属于指定群组且状态为待处理
        queryWrapper.in(ExtractedItem::getGroupId, groupIds)
                .eq(ExtractedItem::getStatus, 0);
        // 动态过滤
        switch (filterType) {
            case DEADLINE: // 有截止日期的按时间正序（最近的在前）
                queryWrapper.isNotNull(ExtractedItem::getDueTime)
                        .orderByAsc(ExtractedItem::getDueTime);
                break;
            case TASK: // 过滤任务类型
                queryWrapper.eq(ExtractedItem::getItemType, "TASK");
                break;
            case URGENT: // 过滤高优先级
                queryWrapper.in(ExtractedItem::getPriority, "P0", "P1");
                break;
            case FILE: // 过滤文件
                queryWrapper.eq(ExtractedItem::getItemType, "FILE");
                break;
            case SCHEDULE: // 过滤日程
                queryWrapper.eq(ExtractedItem::getItemType, "SCHEDULE");
                break;
            case ALL:
            default: // 默认按创建时间倒序
                queryWrapper.orderByDesc(ExtractedItem::getCreatedAt);
                break;
        }

        Page<ExtractedItem> resultPage = extractedItemMapper.selectPage(page, queryWrapper);
        return PageDTO.create(resultPage, this::toExtractedItemVO);
    }

    @Override
    public PageDTO<ExtractedItemVO> queryHistoryItems(HistoryQuery query) {
        Page<ExtractedItem> page = new Page<>(query.getCurrentSafe(), query.getSizeSafe());
        Page<ExtractedItem> resultPage = extractedItemMapper.selectPage(page, buildHistoryWrapper(query));
        return PageDTO.create(resultPage, this::toExtractedItemVO);
    }

    @Override
    public HistoryStatsVO queryHistoryStats(HistoryQuery query) {
        List<ExtractedItem> items = extractedItemMapper.selectList(buildHistoryWrapper(query));

        long recordCount = items.size();
        long fileCount = items.stream()
                .filter(item -> "FILE".equals(item.getItemType()))
                .count();
        long groupCount = items.stream()
                .map(ExtractedItem::getGroupId)
                .filter(Objects::nonNull)
                .distinct()
                .count();

        // 跨条目去重：多条条目可能引用同一条原始消息，直接累加长度会虚高
        // （实测某日累加 16 条而实际仅 4 条，见 Spec 7.1 约束 2）。
        Set<String> distinctMessageIds = new HashSet<>();
        for (ExtractedItem item : items) {
            if (item.getSourceMsgIds() == null) {
                continue;
            }
            for (String messageId : item.getSourceMsgIds()) {
                if (messageId != null && !messageId.isBlank()) {
                    distinctMessageIds.add(messageId);
                }
            }
        }

        return new HistoryStatsVO(recordCount, fileCount, groupCount, (long) distinctMessageIds.size());
    }

    /**
     * 构造历史页查询条件：群组范围 + 类型 + 关键词 + 时间范围，按创建时间倒序。
     *
     * <p>与 {@code queryInsightResultList} 的关键区别：**不限制 status**——历史页需要
     * 包含已处理条目，而洞察中心只展示待处理。检索仅覆盖标题 / 内容，首期不含原始
     * 消息全文（见 Spec 7.5）。
     */
    private LambdaQueryWrapper<ExtractedItem> buildHistoryWrapper(HistoryQuery query) {
        LambdaQueryWrapper<ExtractedItem> wrapper = new LambdaQueryWrapper<>();

        List<Long> groupIds = query.getGroupIds();
        if (groupIds == null || groupIds.isEmpty()) {
            // 无可见群组时返回空结果，而不是退化为查询全部数据。
            wrapper.eq(ExtractedItem::getGroupId, NO_VISIBLE_GROUP_ID);
            return wrapper;
        }
        wrapper.in(ExtractedItem::getGroupId, groupIds);

        List<String> types = query.getTypes();
        if (types != null && !types.isEmpty()) {
            List<String> normalised = types.stream()
                    .filter(Objects::nonNull)
                    .map(String::trim)
                    .filter(type -> !type.isEmpty())
                    .collect(Collectors.toList());
            if (!normalised.isEmpty()) {
                wrapper.in(ExtractedItem::getItemType, normalised);
            }
        }

        String keyword = query.getKeyword();
        if (keyword != null && !keyword.isBlank()) {
            String trimmed = keyword.trim();
            wrapper.and(inner -> inner
                    .like(ExtractedItem::getTitle, trimmed)
                    .or()
                    .like(ExtractedItem::getContent, trimmed));
        }

        if (query.getFrom() != null) {
            wrapper.ge(ExtractedItem::getCreatedAt, query.getFrom().atStartOfDay());
        }
        if (query.getTo() != null) {
            // 含当日：以次日零点作为开区间上界
            wrapper.lt(ExtractedItem::getCreatedAt, query.getTo().plusDays(1).atStartOfDay());
        }

        wrapper.orderByDesc(ExtractedItem::getCreatedAt);
        return wrapper;
    }

    @Override
    public List<InsightContextMessageVO> queryInsightContext(
            Long extractedItemId,
            List<Long> groupIds,
            String tenantId,
            List<String> currentOpenIds
    ) {
        if (extractedItemId == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "洞察ID不能为空");
        }

        ExtractedItem extractedItem = extractedItemMapper.selectById(extractedItemId);
        if (extractedItem == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "洞察不存在");
        }
        if (tenantId != null && !Objects.equals(extractedItem.getTenantId(), tenantId)) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "无权查看该洞察上下文");
        }

        if (groupIds == null || !groupIds.contains(extractedItem.getGroupId())) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "无权查看该群聊上下文");
        }

        List<RawMessage> rawMessages = queryRawMessagesBySourceIds(extractedItem.getSourceMsgIds());
        if (rawMessages.isEmpty()) {
            rawMessages = queryFileContextByTitle(extractedItem, extractedItem.getTenantId());
        }

        return rawMessages.stream()
                .filter(Objects::nonNull)
                .filter(rawMessage -> Objects.equals(rawMessage.getTenantId(), extractedItem.getTenantId()))
                .filter(rawMessage -> Objects.equals(rawMessage.getGroupId(), extractedItem.getGroupId()))
                .sorted((left, right) -> {
                    LocalDateTime leftTime = left.getCreatedAt();
                    LocalDateTime rightTime = right.getCreatedAt();
                    if (leftTime == null && rightTime == null) {
                        return 0;
                    }
                    if (leftTime == null) {
                        return 1;
                    }
                    if (rightTime == null) {
                        return -1;
                    }
                    return leftTime.compareTo(rightTime);
                })
                .map(rawMessage -> toInsightContextMessageVO(rawMessage, currentOpenIds))
                .collect(Collectors.toList());
    }

    @Override
    public void archiveInsightTask(Long extractedItemId, List<Long> groupIds) {
        if (extractedItemId == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "洞察ID不能为空");
        }
        ExtractedItem extractedItem = extractedItemMapper.selectById(extractedItemId);
        if (extractedItem == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "洞察不存在");
        }
        if (groupIds == null || !groupIds.contains(extractedItem.getGroupId())) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权操作该洞察");
        }
        if (extractedItem.getStatus() == 1) {
            return;
        }
        extractedItemMapper.updateStatus(extractedItemId, 1);
    }

    private List<RawMessage> queryRawMessagesBySourceIds(List<String> sourceMsgIds) {
        if (sourceMsgIds == null || sourceMsgIds.isEmpty()) {
            return Collections.emptyList();
        }
        Map<Long, RawMessage> rawMessageMap = new LinkedHashMap<>();
        for (String sourceMsgId : sourceMsgIds) {
            if (sourceMsgId == null || sourceMsgId.isBlank()) {
                continue;
            }
            RawMessage byMessageId = rawMessageMapper.selectByMessageId(sourceMsgId);
            if (byMessageId != null) {
                rawMessageMap.put(byMessageId.getId(), byMessageId);
                continue;
            }
            Long rawMessageId = parseLong(sourceMsgId);
            if (rawMessageId != null) {
                RawMessage byId = rawMessageMapper.selectById(rawMessageId);
                if (byId != null) {
                    rawMessageMap.put(byId.getId(), byId);
                }
            }
        }
        return new ArrayList<>(rawMessageMap.values());
    }

    private List<RawMessage> queryFileContextByTitle(ExtractedItem extractedItem, String tenantId) {
        if (!"FILE".equalsIgnoreCase(extractedItem.getItemType()) || extractedItem.getTitle() == null || extractedItem.getTitle().isBlank()) {
            return Collections.emptyList();
        }

        LambdaQueryWrapper<RawMessage> queryWrapper = new LambdaQueryWrapper<>();
        queryWrapper.eq(RawMessage::getTenantId, tenantId)
                .eq(RawMessage::getGroupId, extractedItem.getGroupId())
                .eq(RawMessage::getMessageType, "file")
                .like(RawMessage::getFileName, normalizeFileContextTitle(extractedItem.getTitle()))
                .orderByAsc(RawMessage::getCreatedAt)
                .last("LIMIT 5");

        return rawMessageMapper.selectList(queryWrapper);
    }

    private String normalizeFileContextTitle(String title) {
        return title.replace("文件上传", "").trim();
    }

    private Long parseLong(String value) {
        try {
            return Long.valueOf(value);
        } catch (NumberFormatException ignored) {
            return null;
        }
    }

    /**
     * 首页：今日重点任务查询
     * 条件：P0级别 + 待完成 + 截止时间在今天之内
     */
    @Override
    public PageDTO<ExtractedItemVO> queryExtractedItems(HomeTodayKeyTaskQuery query) {
        long current = (query.getCurrent() == null || query.getCurrent() <= 0) ? 1L : query.getCurrent();
        long size = (query.getSize() == null || query.getSize() <= 0) ? 5L : query.getSize();

        List<Long> groupIds = resolveHomeGroupIds(query.getGroupIds(), query.getUserId());
        if (groupIds == null || groupIds.isEmpty()) {
            return PageDTO.empty(current, size);
        }

        LocalDateTime start = LocalDate.now().atStartOfDay();
        LocalDateTime end = start.plusDays(1);

        Page<ExtractedItem> page = new Page<>(current, size);
        LambdaQueryWrapper<ExtractedItem> queryWrapper = new LambdaQueryWrapper<>();
        queryWrapper.in(ExtractedItem::getGroupId, groupIds)
                .eq(ExtractedItem::getStatus, 0)
                .eq(ExtractedItem::getPriority, "P0")
                .ge(ExtractedItem::getDueTime, start) // >= 今天 00:00
                .lt(ExtractedItem::getDueTime, end)   // < 明天 00:00
                .orderByAsc(ExtractedItem::getDueTime)
                .orderByDesc(ExtractedItem::getCreatedAt);

        Page<ExtractedItem> resultPage = extractedItemMapper.selectPage(page, queryWrapper);
        return PageDTO.create(resultPage, this::toExtractedItemVO);
    }

    /**
     * 首页：工作计划查询
     * 根据指定日期获取当天的所有任务/日程
     */
    @Override
    public List<ExtractedItemVO> queryWorkSchedule(HomeWorkScheduleQuery query) {
        List<Long> groupIds = resolveHomeGroupIds(query.getGroupIds(), query.getUserId());
        if (groupIds == null || groupIds.isEmpty()) {
            return Collections.emptyList();
        }

        String normalizedDate = query.getDate().trim();
        LocalDateTime start;
        LocalDateTime end;

        if (normalizedDate.length() == 7) {
            YearMonth targetMonth = YearMonth.parse(normalizedDate);
            start = targetMonth.atDay(1).atStartOfDay();
            end = targetMonth.plusMonths(1).atDay(1).atStartOfDay();
        } else {
            LocalDate targetDate = LocalDate.parse(normalizedDate);
            start = targetDate.atStartOfDay();
            end = start.plusDays(1);
        }

        LambdaQueryWrapper<ExtractedItem> queryWrapper = new LambdaQueryWrapper<>();
        queryWrapper.in(ExtractedItem::getGroupId, groupIds)
                .ge(ExtractedItem::getDueTime, start)
                .lt(ExtractedItem::getDueTime, end)
                .orderByAsc(ExtractedItem::getDueTime)
                .orderByDesc(ExtractedItem::getCreatedAt);

        return extractedItemMapper.selectList(queryWrapper).stream()
                .map(this::toExtractedItemVO)
                .collect(Collectors.toList());
    }

    @Override
    public List<FileInfoVO> queryRecentFiles(List<Long> groupIds) {
        if (groupIds == null || groupIds.isEmpty()) {
            return Collections.emptyList();
        }

        LocalDateTime start = LocalDate.now().atStartOfDay();
        LocalDateTime end = start.plusDays(1);

        LambdaQueryWrapper<SysFile> queryWrapper = new LambdaQueryWrapper<>();
        queryWrapper.in(SysFile::getGroupId, groupIds)
                .ge(SysFile::getCreatedAt, start)
                .lt(SysFile::getCreatedAt, end)
                .eq(SysFile::getSyncStatus, 2)
                .orderByDesc(SysFile::getCreatedAt);

        return sysFileMapper.selectList(queryWrapper).stream()
                .map(this::toFileInfoVO)
                .collect(Collectors.toList());
    }

    /**
     * 可供指定为参考文件的文件。
     *
     * <p>合并两类来源：群聊收到的文件（{@code sys_file}）与助理生成的文件
     * （{@code generated_document}）。若不合并，用户无法把刚生成的文件再次作为
     * 参考——而"基于上次的产出继续改"是真实用法。
     *
     * <p>两类各自分页会破坏分页语义，因此统一在内存中按时间合并后再切页。
     * 数据量受 creator 上限约束（单次最多各取 {@link #PICKER_SCAN_LIMIT} 条）。
     */
    @Override
    public PageDTO<FileInfoVO> queryFilesForPicker(List<Long> groupIds, String keyword, int current, int size) {
        int page = Math.max(1, current);
        int pageSize = Math.min(Math.max(1, size), 100);

        // 账号维度的生成物不依赖群组可见性；群组文件需要范围。两者都为空才真正无结果。
        boolean hasGroups = groupIds != null && !groupIds.isEmpty();

        List<FileInfoVO> merged = new ArrayList<>();

        if (hasGroups) {
            LambdaQueryWrapper<SysFile> wrapper = pickerWrapper(groupIds, keyword)
                    .orderByDesc(SysFile::getCreatedAt)
                    .last("LIMIT " + PICKER_SCAN_LIMIT);
            sysFileMapper.selectList(wrapper).stream()
                    .map(this::toFileInfoVO)
                    .forEach(merged::add);
        }

        // requireAccountId 在无登录态时抛异常；此处由拦截器保证已登录，
        // 但仍包一层以免把内部异常暴露给调用方
        Long accountId = null;
        try {
            accountId = com.nevermiss.common.security.CurrentUserContext.requireAccountId();
        } catch (RuntimeException ignored) {
            // 无登录态时只返回群聊文件，不因此让整个列表失败
        }
        if (accountId != null) {
            LambdaQueryWrapper<com.nevermiss.model.entity.GeneratedDocument> genWrapper =
                    new LambdaQueryWrapper<>();
            genWrapper.eq(com.nevermiss.model.entity.GeneratedDocument::getAccountId, accountId);
            if (keyword != null && !keyword.isBlank()) {
                genWrapper.like(com.nevermiss.model.entity.GeneratedDocument::getFileName, keyword.trim());
            }
            genWrapper.orderByDesc(com.nevermiss.model.entity.GeneratedDocument::getCreatedAt)
                    .last("LIMIT " + PICKER_SCAN_LIMIT);
            generatedDocumentMapper.selectList(genWrapper).stream()
                    .map(this::toFileInfoVO)
                    .forEach(merged::add);
        }

        // 按时间倒序合并（uploadTime 为统一格式的字符串，可直接比较）
        merged.sort((a, b) -> {
            String ta = a.getUploadTime() == null ? "" : a.getUploadTime();
            String tb = b.getUploadTime() == null ? "" : b.getUploadTime();
            return tb.compareTo(ta);
        });

        int from = Math.min((page - 1) * pageSize, merged.size());
        int to = Math.min(from + pageSize, merged.size());
        PageDTO<FileInfoVO> dto = new PageDTO<>();
        dto.setPageIndex((long) page);
        dto.setPageSize((long) pageSize);
        dto.setTotal((long) merged.size());
        dto.setPages((long) Math.ceil((double) merged.size() / pageSize));
        dto.setRows(new ArrayList<>(merged.subList(from, to)));
        return dto;
    }

    /**
     * 模板选择的查询条件。
     *
     * <p>只返回已同步完成的文件（{@code sync_status = 2}）：未同步的文件在
     * 对象存储里没有字节，选中它们必然失败。
     *
     * <p>范围限定必须由调用方保证——此处的 {@code groupIds} 来自账号可见范围，
     * 绝不接受客户端直传。
     */
    private LambdaQueryWrapper<SysFile> pickerWrapper(List<Long> groupIds, String keyword) {
        LambdaQueryWrapper<SysFile> wrapper = new LambdaQueryWrapper<>();
        wrapper.in(SysFile::getGroupId, groupIds)
                .eq(SysFile::getSyncStatus, 2);
        if (keyword != null && !keyword.isBlank()) {
            wrapper.like(SysFile::getFileName, keyword.trim());
        }
        return wrapper;
    }

    private List<Long> resolveHomeGroupIds(List<Long> groupIds, Long userId) {
        if (groupIds != null) {
            return groupIds;
        }
        return Collections.emptyList();
    }

    @Override
    public List<ExtractedItem> queryDailySummarySourceItems(List<Long> groupIds) {
        return queryDailySummarySourceItemsByScope(groupIds, null);
    }

    @Override
    public List<ExtractedItem> queryDailySummarySourceItems(List<Long> groupIds, String tenantId) {
        return queryDailySummarySourceItemsByScope(groupIds, tenantId);
    }

    private List<ExtractedItem> queryDailySummarySourceItemsByScope(List<Long> groupIds, String tenantId) {
        if (groupIds == null || groupIds.isEmpty()) {
            return Collections.emptyList();
        }

        LocalDateTime start = LocalDate.now().atStartOfDay();
        LocalDateTime end = start.plusDays(1);

        LambdaQueryWrapper<ExtractedItem> queryWrapper = new LambdaQueryWrapper<>();
        if (tenantId != null && !tenantId.isBlank()) {
            queryWrapper.eq(ExtractedItem::getTenantId, tenantId);
        }
        queryWrapper.in(ExtractedItem::getGroupId, groupIds)
                .and(wrapper -> wrapper
                        .ge(ExtractedItem::getCreatedAt, start)
                        .lt(ExtractedItem::getCreatedAt, end)
                        .or()
                        .ge(ExtractedItem::getDueTime, start)
                        .lt(ExtractedItem::getDueTime, end))
                .orderByDesc(ExtractedItem::getImportancePercentage)
                .orderByAsc(ExtractedItem::getDueTime)
                .orderByDesc(ExtractedItem::getCreatedAt)
                .last("LIMIT 30");

        return extractedItemMapper.selectList(queryWrapper);
    }

    @Override
    public String downloadFile(Long fileId, List<Long> groupIds) {
        SysFile sysFile = getAccountScopedFile(fileId, groupIds);
        return downloadSyncedFile(sysFile);
    }

    private String downloadSyncedFile(SysFile sysFile) {
        if (sysFile.getSyncStatus() == null || sysFile.getSyncStatus() != 2) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件尚未同步完成，暂时无法下载");
        }

        if (sysFile.getStoragePath() != null && !sysFile.getStoragePath().isBlank()) {
            if (!minioStorageService.objectExists(sysFile.getStoragePath())) {
                sysFile.setSyncStatus(3);
                sysFile.setUpdatedAt(LocalDateTime.now());
                sysFileMapper.updateById(sysFile);
                throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件对象不存在，请重新同步");
            }
            return minioStorageService.generatePresignedGetUrl(sysFile.getStoragePath());
        }

        if (sysFile.getAccessUrl() == null || sysFile.getAccessUrl().isBlank()) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "文件下载地址不存在");
        }

        return sysFile.getAccessUrl();
    }

    @Override
    public String resyncFile(Long fileId, List<Long> groupIds) {
        SysFile sysFile = getAccountScopedFile(fileId, groupIds);
        return resyncTenantFile(sysFile);
    }

    /**
     * 删除群文件——**仅群聊所有者**。
     *
     * <p>权限判定分两层，缺一不可：
     * <ol>
     *   <li>先确认该文件在当前账号的**可见范围内**（复用既有的群组校验）。
     *       否则任何群主都能删别人群里的文件——这是最容易写错的地方。</li>
     *   <li>再确认当前账号绑定的平台身份中，有人的 open_id 等于该群
     *       {@code sys_group.owner_id}。</li>
     * </ol>
     *
     * <p>群主身份是**平台侧**的（飞书 open_id），与 NeverMiss 账号不是一回事；
     * 一个主账号可能绑定多个平台身份，只要其中一个是群主即可。
     */
    @Override
    public void deleteGroupFile(Long accountId, Long fileId, List<Long> groupIds) {
        // 第一层：文件必须在该账号可见范围内（越权防线）。
        SysFile sysFile = getAccountScopedFile(fileId, groupIds);

        SysGroup group = sysGroupMapper.selectById(sysFile.getGroupId());
        if (group == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件所属群组不存在");
        }

        String ownerId = group.getOwnerId();
        if (ownerId == null || ownerId.isBlank()) {
            // 群主未知时**拒绝删除**，而不是放行：宁可让群主稍后重试，
            // 也不能因为"不知道谁是群主"就把删除权开放给所有人。
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(),
                    "该群尚未同步群主信息，暂时无法删除群文件");
        }

        // 第二层：当前账号必须有一个同平台身份就是群主。
        if (!isGroupOwner(accountId, group.getPlatformType(), ownerId)) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(),
                    "只有群聊所有者才能删除群文件");
        }

        // 先删存储、再删记录：理由与生成物删除相同——反序会在存储失败时
        // 留下无人认领的孤儿对象。
        if (sysFile.getStoragePath() != null && !sysFile.getStoragePath().isBlank()) {
            minioStorageService.remove(sysFile.getStoragePath());
        }
        sysFileMapper.deleteById(sysFile.getId());
    }

    /** 当前账号绑定的任一同平台身份是否即该群主（平台均非空时强校验同平台，防止跨平台冒充）。 */
    private boolean isGroupOwner(Long accountId, Integer groupPlatformType, String ownerOpenId) {
        List<SysUser> identities = sysUserMapper.selectActiveByAccountId(accountId);
        if (identities == null || identities.isEmpty()) {
            return false;
        }
        for (SysUser identity : identities) {
            boolean samePlatform = groupPlatformType == null
                    || identity.getPlatformType() == null
                    || Objects.equals(groupPlatformType, identity.getPlatformType());
            if (samePlatform && ownerOpenId.equals(identity.getOpenId())) {
                return true;
            }
        }
        return false;
    }

    private String resyncTenantFile(SysFile sysFile) {
        if (sysFile.getSyncStatus() != null && sysFile.getSyncStatus() == 1) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件正在同步中，请稍后重试");
        }
        validateFileCanResync(sysFile);

        try {
            sysFile.setSyncStatus(1);
            sysFile.setUpdatedAt(LocalDateTime.now());
            sysFileMapper.updateById(sysFile);

            try (DownloadedFileResource resource = downloadPlatformResource(sysFile)) {
                String objectName = buildFileObjectName(sysFile, resource.getFileName());
                ObjectStorageResult result = minioStorageService.upload(
                        objectName,
                        resource.getInputStream(),
                        resource.getContentLength(),
                        resource.getContentType()
                );
                if (result.objectSize() <= 0) {
                    throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "文件重新同步失败：来源平台资源为空，未恢复文件内容");
                }

                sysFile.setStoragePath(result.storagePath());
                sysFile.setAccessUrl(result.accessUrl());
                sysFile.setFileSize(result.objectSize());
                sysFile.setSyncStatus(2);
                sysFile.setUpdatedAt(LocalDateTime.now());
                sysFileMapper.updateById(sysFile);

                return minioStorageService.generatePresignedGetUrl(result.storagePath());
            }
        } catch (BusinessException e) {
            markFileSyncFailed(sysFile);
            throw e;
        } catch (Exception e) {
            markFileSyncFailed(sysFile);
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "文件重新同步失败：" + e.getMessage());
        }
    }

    private DownloadedFileResource downloadPlatformResource(SysFile sysFile) {
        if (resourceDownloaderRegistry != null) {
            return resourceDownloaderRegistry.downloadResource(sysFile);
        }
        if (feishuResourceDownloadService != null
                && Integer.valueOf(PlatformType.FEISHU.getCode()).equals(sysFile.getPlatformType())) {
            return feishuResourceDownloadService.downloadResource(sysFile);
        }
        throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "当前来源平台暂不支持重新同步文件");
    }

    private void validateFileCanResync(SysFile sysFile) {
        boolean supported = resourceDownloaderRegistry != null
                ? resourceDownloaderRegistry.supports(sysFile.getPlatformType())
                : Integer.valueOf(PlatformType.FEISHU.getCode()).equals(sysFile.getPlatformType());
        if (!supported) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "当前来源平台暂不支持重新同步文件");
        }
        if (sysFile.getMessageId() == null || sysFile.getMessageId().isBlank()) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件缺少原始消息ID，无法重新同步");
        }
        if ("image".equalsIgnoreCase(sysFile.getFileType())) {
            if (sysFile.getImageKey() == null || sysFile.getImageKey().isBlank()) {
                throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "图片缺少平台资源Key，无法重新同步");
            }
            return;
        }
        if ("file".equalsIgnoreCase(sysFile.getFileType())) {
            if (sysFile.getFileKey() == null || sysFile.getFileKey().isBlank()) {
                throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件缺少平台资源Key，无法重新同步");
            }
            return;
        }
        throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "不支持的文件类型，无法重新同步");
    }

    private SysFile getAccountScopedFile(Long fileId, List<Long> groupIds) {
        if (fileId == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件ID不能为空");
        }
        if (groupIds == null || groupIds.isEmpty()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权操作该文件");
        }

        SysFile sysFile = sysFileMapper.selectById(fileId);
        if (sysFile == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "文件不存在");
        }
        validateAccountCanAccessFileGroup(groupIds, sysFile);
        return sysFile;
    }

    private void validateAccountCanAccessFileGroup(List<Long> groupIds, SysFile sysFile) {
        if (sysFile.getGroupId() == null) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "文件缺少群组归属，无法校验权限");
        }
        if (!groupIds.contains(sysFile.getGroupId())) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权操作该群组文件");
        }

        SysGroup group = sysGroupMapper.selectById(sysFile.getGroupId());
        if (group == null) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "文件群组不存在，无法校验权限");
        }
        if (!Objects.equals(group.getTenantId(), sysFile.getTenantId())
                || !Objects.equals(group.getPlatformType(), sysFile.getPlatformType())) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "文件来源与群组来源不一致");
        }
    }

    private void markFileSyncFailed(SysFile sysFile) {
        sysFile.setSyncStatus(3);
        sysFile.setUpdatedAt(LocalDateTime.now());
        sysFileMapper.updateById(sysFile);
    }

    private String buildFileObjectName(SysFile sysFile, String fileName) {
        String platformSlug = sanitizePathSegment(PlatformType.slugOf(sysFile.getPlatformType()), "unknown");
        String tenantId = sanitizePathSegment(sysFile.getTenantId(), "tenant");
        String groupId = sysFile.getGroupId() == null ? "group" : String.valueOf(sysFile.getGroupId());
        String datePath = LocalDate.now().format(FILE_OBJECT_DATE_FORMATTER);
        String safeFileName = sanitizeFileName(fileName);
        return platformSlug + "/" + tenantId + "/" + groupId + "/" + datePath + "/" + sysFile.getMessageId() + "-" + safeFileName;
    }

    private String sanitizePathSegment(String value, String fallback) {
        if (value == null || value.isBlank()) {
            return fallback;
        }
        return value.replaceAll("[^a-zA-Z0-9._-]", "_");
    }

    private String sanitizeFileName(String fileName) {
        if (fileName == null || fileName.isBlank()) {
            return "resource.bin";
        }
        return fileName.replaceAll("[\\\\/:*?\"<>|]", "_");
    }

    /**
     * 获取待汇总总结的项（用于后台定时器触发总结逻辑）
     */
    @Override
    public List<ExtractedItem> getPendingExtractedItems() {
        LambdaQueryWrapper<ExtractedItem> wrapper = new LambdaQueryWrapper<>();
        wrapper.eq(ExtractedItem::getStatus, 0)
                .orderByDesc(ExtractedItem::getUpdatedAt)
                .orderByDesc(ExtractedItem::getCreatedAt)
                .last("LIMIT 500");
        return extractedItemMapper.selectList(wrapper);
    }

    @Override
    public List<ExtractedItem> getPendingExtractedItems(Long groupId, int limit) {
        if (groupId == null) {
            return Collections.emptyList();
        }
        int boundedLimit = Math.max(1, Math.min(limit, 100));
        LambdaQueryWrapper<ExtractedItem> wrapper = new LambdaQueryWrapper<>();
        wrapper.eq(ExtractedItem::getGroupId, groupId)
                .eq(ExtractedItem::getStatus, 0)
                .orderByDesc(ExtractedItem::getUpdatedAt)
                .orderByDesc(ExtractedItem::getCreatedAt)
                .last("LIMIT " + boundedLimit);
        return extractedItemMapper.selectList(wrapper);
    }

    @Override
    public List<RawMessage> getMessagesByMessageIds(Long groupId, List<String> messageIds) {
        if (groupId == null || messageIds == null || messageIds.isEmpty()) {
            return Collections.emptyList();
        }
        Set<String> seenMessageIds = new HashSet<>();
        List<RawMessage> messages = new ArrayList<>();
        for (String messageId : messageIds) {
            if (messageId == null || messageId.isBlank() || !seenMessageIds.add(messageId)) {
                continue;
            }
            RawMessage message = rawMessageMapper.selectByMessageId(messageId);
            if (message != null && groupId.equals(message.getGroupId())) {
                messages.add(message);
            }
        }
        messages.sort(Comparator
                .comparing(RawMessage::getCreatedAt, Comparator.nullsLast(Comparator.naturalOrder()))
                .thenComparing(RawMessage::getId, Comparator.nullsLast(Comparator.naturalOrder())));
        return messages;
    }

    /**
     * 实体类转 VO 包装类
     * 补充业务描述字段：群组名、平台名称、任务状态说明、是否超期等
     */
    private ExtractedItemVO toExtractedItemVO(ExtractedItem item) {
        ExtractedItemVO vo = new ExtractedItemVO();
        BeanUtils.copyProperties(item, vo);

        vo.setTaskCreationTime(item.getCreatedAt());
        // 计算关联的消息数量（避免前端处理 null）
        vo.setMsgCount(item.getSourceMsgIds() == null ? 0 : item.getSourceMsgIds().size());
        vo.setDone(item.getStatus() == 1);
        vo.setStatusDesc(item.getStatus() == 0 ? "待处理" : "已处理");
        vo.setUrgent(item.isHighPriority());
        // 校验是否超期：有截止日期且早于当前时间
        vo.setExpired(item.getDueTime() != null && item.getDueTime().isBefore(LocalDateTime.now()));

        // 补充群组和平台信息
        vo.setGroupName(sysGroupMapper.selectNameById(item.getGroupId()));
        PlatformType platformType = sysGroupMapper.selectPlatformTypeById(item.getGroupId());
        vo.setPlatformType(platformType == null ? "未知" : platformType.getDesc());
        return vo;
    }

    private InsightContextMessageVO toInsightContextMessageVO(RawMessage rawMessage, List<String> currentOpenIds) {
        InsightContextMessageVO vo = new InsightContextMessageVO();
        vo.setMessageId(rawMessage.getMessageId());
        vo.setSenderOpenId(rawMessage.getSenderOpenId());
        vo.setSenderName(resolveSenderName(rawMessage.getPlatformType(), rawMessage.getSenderOpenId()));
        vo.setMessageType(rawMessage.getMessageType());
        vo.setFileName(rawMessage.getFileName());
        vo.setFileKey(rawMessage.getFileKey());
        vo.setImageKey(rawMessage.getImageKey());
        vo.setCreatedAt(rawMessage.getCreatedAt());
        vo.setTimeText(formatContextTime(rawMessage.getCreatedAt()));
        vo.setIsMe(currentOpenIds != null && currentOpenIds.contains(rawMessage.getSenderOpenId()));
        vo.setContent(resolveContextContent(rawMessage));
        return vo;
    }

    private String resolveSenderName(Integer platformType, String senderOpenId) {
        if (senderOpenId == null || senderOpenId.isBlank()) {
            return "群聊成员";
        }
        String userName = getUserNameByOpenId(platformType, senderOpenId);
        return userName == null || userName.isBlank() ? "群聊成员" : userName;
    }

    private String resolveContextContent(RawMessage rawMessage) {
        if (rawMessage.getText() != null && !rawMessage.getText().isBlank()) {
            return rawMessage.getText();
        }
        if (rawMessage.getFileName() != null && !rawMessage.getFileName().isBlank()) {
            return "[" + nullToFallback(rawMessage.getMessageType(), "文件") + "] " + rawMessage.getFileName();
        }
        if (rawMessage.getMessageType() != null && !rawMessage.getMessageType().isBlank()) {
            return "[" + rawMessage.getMessageType() + "]";
        }
        return "";
    }

    private String nullToFallback(String value, String fallback) {
        return value == null || value.isBlank() ? fallback : value;
    }

    private String formatContextTime(LocalDateTime createdAt) {
        if (createdAt == null) {
            return "";
        }
        return createdAt.format(DateTimeFormatter.ofPattern("HH:mm"));
    }

    private FileInfoVO toFileInfoVO(SysFile sysFile) {
        FileInfoVO vo = new FileInfoVO();
        vo.setId(sysFile.getId());
        vo.setName(sysFile.getFileName());
        vo.setSize(formatFileSize(sysFile.getFileSize()));
        vo.setGroupName(sysGroupMapper.selectNameById(sysFile.getGroupId()));
        vo.setType(sysFile.getFileType());
        vo.setSource("GROUP");
        if (sysFile.getCreatedAt() != null) {
            vo.setUploadTime(sysFile.getCreatedAt().format(FILE_TIME_FORMATTER));
        }
        return vo;
    }

    /** 生成物映射为同样的形状，仅来源不同。 */
    private FileInfoVO toFileInfoVO(com.nevermiss.model.entity.GeneratedDocument doc) {
        FileInfoVO vo = new FileInfoVO();
        vo.setId(doc.getId());
        vo.setName(doc.getFileName());
        vo.setSize(formatFileSize(doc.getFileSize()));
        vo.setType(doc.getKind());
        vo.setSource("GENERATED");
        if (doc.getGroupId() != null) {
            vo.setGroupName(sysGroupMapper.selectNameById(doc.getGroupId()));
        }
        if (doc.getCreatedAt() != null) {
            vo.setUploadTime(doc.getCreatedAt().format(FILE_TIME_FORMATTER));
        }
        return vo;
    }

    private String formatFileSize(Long fileSize) {
        if (fileSize == null || fileSize < 0) {
            return "--";
        }
        if (fileSize < 1024) {
            return fileSize + "B";
        }
        if (fileSize < 1024 * 1024) {
            return String.format("%.1fKB", fileSize / 1024.0);
        }
        if (fileSize < 1024L * 1024 * 1024) {
            return String.format("%.1fMB", fileSize / (1024.0 * 1024));
        }
        return String.format("%.1fGB", fileSize / (1024.0 * 1024 * 1024));
    }
}
