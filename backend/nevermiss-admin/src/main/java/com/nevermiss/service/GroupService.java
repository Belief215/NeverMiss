package com.nevermiss.service;

import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.dto.GroupCreateDTO;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.dto.RawMessageCreateDTO;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.RawMessage;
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

import java.util.List;

public interface GroupService {
    Long createGroup(GroupCreateDTO groupCreateDTO);

    /**
     * 幂等地写入群组基础信息：已存在则更新，不存在才插入。
     *
     * <p>`createGroup` 是无条件 INSERT，而 `sys_group` 有
     * `uk_platform_chatid(platform_type, open_chat_id)` 唯一键——同一个群
     * 二次同步会直接撞键。机器人重复进群、或为补齐群主信息而重新拉取时，
     * 都会走到这条路径，因此需要一个不会撞键的写法。
     *
     * @return 群组 ID（已存在时返回原 ID）
     */
    Long upsertGroup(GroupCreateDTO groupCreateDTO);

    GroupVO getGroupById(Long groupId);

    Long saveMessage(RawMessageCreateDTO rawMessageCreateDTO);

    List<RawMessage> getPendingMessages();

    String getUserNameByOpenId(String openId);

    default String getUserNameByOpenId(Integer platformType, String openId) {
        return getUserNameByOpenId(openId);
    }

    void updateProcessedStatus(List<RawMessage> messages, int processed);

    void saveBatch(List<ExtractedItem> extractedItems);

    List<ExtractedItem> applyAiExtractionResults(List<AiExtractedItemResultDTO> results, Long groupId, String tenantId);

    InsightStatsVO getStats(List<Long> groupIds );

    PageDTO<ExtractedItemVO> queryInsightResultList(InsightQuery query, List<Long> groupId);

    List<InsightContextMessageVO> queryInsightContext(
            Long extractedItemId,
            List<Long> groupIds,
            String tenantId,
            List<String> currentOpenIds);

    void archiveInsightTask(Long extractedItemId, List<Long> groupIds);

    PageDTO<ExtractedItemVO> queryExtractedItems(HomeTodayKeyTaskQuery query);

    List<ExtractedItemVO> queryWorkSchedule(HomeWorkScheduleQuery query);

    List<FileInfoVO> queryRecentFiles(List<Long> groupIds);

    /**
     * 查询群聊内的文件，支持关键词与分页，用于对话中选择模板。
     *
     * <p>与 {@link #queryRecentFiles} 的区别：后者限定"今日"，此处覆盖历史，
     * 否则用户无法选择昨天或更早收到的模板（见
     * {@code docs/specs/Assistant_Document_Generation.md} G5）。
     *
     * @param groupIds 可见群组范围；为空返回空列表
     * @param keyword  文件名关键词，可空
     * @param current  页码，从 1 开始
     * @param size     每页条数
     */
    PageDTO<FileInfoVO> queryFilesForPicker(List<Long> groupIds, String keyword, int current, int size);

    List<ExtractedItem> queryDailySummarySourceItems(List<Long> groupIds);

    List<ExtractedItem> queryDailySummarySourceItems(List<Long> groupIds, String tenantId);

    String downloadFile(Long fileId, List<Long> groupIds);

    String resyncFile(Long fileId, List<Long> groupIds);

    /**
     * 删除群文件。**仅群聊所有者**可删（见
     * `docs/specs/Assistant_Document_Generation_v2.md` §6.2）。
     *
     * <p>与生成物不同：群文件在群内共享，但删除权只归群主——普通成员能看能用，
     * 不能删。群主身份来自平台侧（`sys_group.owner_id`），**不是** NeverMiss 账号，
     * 因此判定用「当前账号绑定的平台身份 open_id」与群主 open_id 比对。
     *
     * @param accountId 当前主账号
     * @param fileId    群文件 ID
     * @param groupIds  当前账号可见群组（用于先确认该文件确实在其可见范围内）
     * @throws com.nevermiss.common.BusinessException 文件不存在、不在可见范围、
     *                                                或当前账号不是该群群主
     */
    void deleteGroupFile(Long accountId, Long fileId, List<Long> groupIds);

    List<ExtractedItem> getPendingExtractedItems();

    List<ExtractedItem> getPendingExtractedItems(Long groupId, int limit);

    List<RawMessage> getMessagesByMessageIds(Long groupId, List<String> messageIds);

    /**
     * 历史页：分页查询条目（含全部状态，不限待处理）。
     *
     * @see com.nevermiss.model.query.HistoryQuery
     */
    PageDTO<ExtractedItemVO> queryHistoryItems(HistoryQuery query);

    /**
     * 历史页：统计当前筛选范围内的记录数、文件数、来源群聊数、以及去重后的来源消息总数。
     *
     * <p>消息数必须跨条目去重：多条条目可能引用同一条原始消息，
     * 实测某日原始累加 16 条而去重后仅 4 条（见 Spec 7.1 约束 2）。
     */
    HistoryStatsVO queryHistoryStats(HistoryQuery query);

}
