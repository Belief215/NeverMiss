package com.nevermiss.model.mapper;
import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.ExtractedItem;
import org.apache.ibatis.annotations.*;

import java.time.LocalDateTime;
import java.util.List;

/**
 * <p>
 * AI结构化产出Mapper接口
 * </p>
 *
 * @author nevermiss
 * @since 2026-03-24
 */
@Mapper
public interface ExtractedItemMapper extends BaseMapper<ExtractedItem> {

    /**
     * 根据群组ID查询产物列表
     *
     * @param groupId 群组ID
     * @param limit 限制条数
     * @return 产物列表
     */
    @Select("SELECT * FROM extracted_item WHERE group_id = #{groupId} ORDER BY created_at DESC LIMIT #{limit}")
    List<ExtractedItem> selectByGroupId(@Param("groupId") Long groupId, @Param("limit") Integer limit);

    /**
     * 根据群组ID和产物类型查询列表
     *
     * @param groupId 群组ID
     * @param itemType 产物类型
     * @param limit 限制条数
     * @return 产物列表
     */
    @Select("SELECT * FROM extracted_item WHERE group_id = #{groupId} AND item_type = #{itemType} ORDER BY created_at DESC LIMIT #{limit}")
    List<ExtractedItem> selectByGroupIdAndItemType(@Param("groupId") Long groupId,
                                                   @Param("itemType") String itemType,
                                                   @Param("limit") Integer limit);

    /**
     * 根据状态查询产物列表
     *
     * @param status 状态（0-待处理, 1-已处理/已归档）
     * @param limit 限制条数
     * @return 产物列表
     */
    @Select("SELECT * FROM extracted_item WHERE status = #{status} ORDER BY created_at DESC LIMIT #{limit}")
    List<ExtractedItem> selectByStatus(@Param("status") Integer status, @Param("limit") Integer limit);

    /**
     * 查询某个群组下待处理的产物
     *
     * @param groupId 群组ID
     * @param limit 限制条数
     * @return 待处理产物列表
     */
    @Select("SELECT * FROM extracted_item WHERE group_id = #{groupId} AND status = 0 ORDER BY created_at DESC LIMIT #{limit}")
    List<ExtractedItem> selectPendingByGroupId(@Param("groupId") Long groupId, @Param("limit") Integer limit);

    /**
     * 根据优先级查询产物列表
     *
     * @param priority 优先级（P0 / P1 / P2）
     * @param limit 限制条数
     * @return 产物列表
     */
    @Select("SELECT * FROM extracted_item WHERE priority = #{priority} ORDER BY created_at DESC LIMIT #{limit}")
    List<ExtractedItem> selectByPriority(@Param("priority") String priority, @Param("limit") Integer limit);

    /**
     * 根据标签查询产物列表
     *
     * @param tag 标签
     * @param limit 限制条数
     * @return 产物列表
     */
    @Select("SELECT * FROM extracted_item WHERE tag = #{tag} ORDER BY created_at DESC LIMIT #{limit}")
    List<ExtractedItem> selectByTag(@Param("tag") String tag, @Param("limit") Integer limit);

    /**
     * 查询指定时间范围内到期的任务/日程
     *
     * @param startTime 开始时间
     * @param endTime 结束时间
     * @return 即将到期的产物列表
     */
    @Select("SELECT * FROM extracted_item WHERE due_time BETWEEN #{startTime} AND #{endTime} ORDER BY due_time ASC")
    List<ExtractedItem> selectByDueTimeRange(@Param("startTime") LocalDateTime startTime,
                                             @Param("endTime") LocalDateTime endTime);

    /**
     * 查询已过期但未处理的任务/日程
     *
     * @param now 当前时间
     * @return 已过期未处理列表
     */
    @Select("SELECT * FROM extracted_item WHERE due_time IS NOT NULL AND due_time < #{now} AND status = 0 ORDER BY due_time ASC")
    List<ExtractedItem> selectExpiredPendingItems(@Param("now") LocalDateTime now);

    /**
     * 统计群组下产物数量
     *
     * @param groupId 群组ID
     * @return 产物数量
     */
    @Select("SELECT COUNT(*) FROM extracted_item WHERE group_id = #{groupId}")
    Long countByGroupId(@Param("groupId") Long groupId);

    /**
     * 统计群组下指定类型产物数量
     *
     * @param groupId 群组ID
     * @param itemType 产物类型
     * @return 产物数量
     */
    @Select("SELECT COUNT(*) FROM extracted_item WHERE group_id = #{groupId} AND item_type = #{itemType}")
    Long countByGroupIdAndItemType(@Param("groupId") Long groupId, @Param("itemType") String itemType);

    /**
     * 统计指定状态的产物数量
     *
     * @param status 状态
     * @return 产物数量
     */
    @Select("SELECT COUNT(*) FROM extracted_item WHERE status = #{status}")
    Long countByStatus(@Param("status") Integer status);

    /**
     * 查询最新生成的产物
     *
     * @param limit 限制条数
     * @return 最新产物列表
     */
    @Select("SELECT * FROM extracted_item ORDER BY created_at DESC LIMIT #{limit}")
    List<ExtractedItem> selectLatestItems(@Param("limit") Integer limit);

    /**
     * 更新产物状态
     *
     * @param id 主键ID
     * @param status 状态（0-待处理, 1-已处理/已归档）
     * @return 更新记录数
     */
    @Update("UPDATE extracted_item SET status = #{status}, updated_at = NOW() WHERE id = #{id}")
    int updateStatus(@Param("id") Long id, @Param("status") Integer status);

    /**
     * 更新产物优先级
     *
     * @param id 主键ID
     * @param priority 优先级
     * @return 更新记录数
     */
    @Update("UPDATE extracted_item SET priority = #{priority}, updated_at = NOW() WHERE id = #{id}")
    int updatePriority(@Param("id") Long id, @Param("priority") String priority);
    /**
     * 更新文件数量
     * @param id 主键ID
     * @param fileCount 文件数量
     */
    @Update("UPDATE extracted_item SET file_count = #{fileCount}, updated_at = NOW() WHERE id = #{id}")
    void updateFileCountById(@Param("id") Long id, @Param("fileCount") int fileCount);

    /**
     * 获取没有标记完成的总结任务
     * @return List<ExtractedItem>
     */
    @Select("SELECT * FROM extracted_item WHERE status = 0 AND tag IS NULL")
    List<ExtractedItem> getPendingSummaryTasks();

    /**
     * Assistant internal tool: group-scoped listing restricted to item types.
     *
     * <p>Ordered by importance then recency. The type filter is what separates
     * "查任务" from "查洞察": the two tools used to share one unfiltered query,
     * so both returned the identical set and the assistant answered with
     * overlapping tasks and insights. {@code itemType} receives the caller's
     * whitelist (TASK/SCHEDULE vs INSIGHT) and must never be empty.
     */
    @Select("""
            <script>
            SELECT * FROM extracted_item
            WHERE group_id IN
            <foreach collection="groupIds" item="gid" open="(" separator="," close=")">#{gid}</foreach>
            AND item_type IN
            <foreach collection="itemTypes" item="type" open="(" separator="," close=")">#{type}</foreach>
            ORDER BY importance_percentage DESC, created_at DESC
            LIMIT #{limit}
            </script>
            """)
    List<ExtractedItem> selectForAssistant(@Param("groupIds") List<Long> groupIds,
                                           @Param("itemTypes") List<String> itemTypes,
                                           @Param("limit") Integer limit);
}
