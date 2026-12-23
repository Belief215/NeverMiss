package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.RawMessage;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;
import java.util.List;

/**
 * <p>
 * 原始消息Mapper接口
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Mapper
public interface RawMessageMapper extends BaseMapper<RawMessage> {
    
    /**
     * 根据幂等键查询消息
     * 
     * @param idempotencyKey 幂等键
     * @return 消息信息
     */
    @Select("SELECT * FROM raw_message WHERE idempotency_key = #{idempotencyKey}")
    RawMessage selectByIdempotencyKey(@Param("idempotencyKey") String idempotencyKey);
    
    /**
     * 根据消息ID查询消息
     * 
     * @param messageId 消息ID
     * @return 消息信息
     */
    @Select("SELECT * FROM raw_message WHERE message_id = #{messageId}")
    RawMessage selectByMessageId(@Param("messageId") String messageId);
    
    /**
     * 根据群组ID查询消息列表
     * 
     * @param groupId 群组ID
     * @param limit 限制条数
     * @return 消息列表
     */
    @Select("SELECT * FROM raw_message WHERE group_id = #{groupId} ORDER BY created_at DESC LIMIT #{limit}")
    List<RawMessage> selectByGroupId(@Param("groupId") Long groupId, @Param("limit") Integer limit);

    /**
     * 查询指定群组在某一时间范围内的原始消息，按时间正序返回，便于生成日报。
     */
    @Select("SELECT * FROM raw_message WHERE group_id = #{groupId} AND created_at BETWEEN #{startTime} AND #{endTime} ORDER BY created_at ASC")
    List<RawMessage> selectByGroupIdAndTimeRange(@Param("groupId") Long groupId,
                                                 @Param("startTime") LocalDateTime startTime,
                                                 @Param("endTime") LocalDateTime endTime);
    
    /**
     * 根据发送人查询消息列表
     * 
     * @param senderOpenId 发送人标识
     * @param limit 限制条数
     * @return 消息列表
     */
    @Select("SELECT * FROM raw_message WHERE sender_open_id = #{senderOpenId} ORDER BY created_at DESC LIMIT #{limit}")
    List<RawMessage> selectBySender(@Param("senderOpenId") String senderOpenId, @Param("limit") Integer limit);
    
    /**
     * 查询回复消息
     * 
     * @param parentId 父消息ID
     * @return 回复消息列表
     */
    @Select("SELECT * FROM raw_message WHERE parent_id = #{parentId} ORDER BY created_at ASC")
    List<RawMessage> selectReplies(@Param("parentId") String parentId);
    
    /**
     * 统计群组消息数量
     * 
     * @param groupId 群组ID
     * @return 消息数量
     */
    @Select("SELECT COUNT(*) FROM raw_message WHERE group_id = #{groupId}")
    Long countByGroupId(@Param("groupId") Long groupId);
    
    /**
     * 统计发送人消息数量
     * 
     * @param senderOpenId 发送人标识
     * @return 消息数量
     */
    @Select("SELECT COUNT(*) FROM raw_message WHERE sender_open_id = #{senderOpenId}")
    Long countBySender(@Param("senderOpenId") String senderOpenId);
    
    /**
     * 统计时间段内的消息数量
     * 
     * @param startTime 开始时间
     * @param endTime 结束时间
     * @return 消息数量
     */
    @Select("SELECT COUNT(*) FROM raw_message WHERE created_at BETWEEN #{startTime} AND #{endTime}")
    Long countByTimeRange(@Param("startTime") LocalDateTime startTime, @Param("endTime") LocalDateTime endTime);
    
    /**
     * 查询最新的消息
     * 
     * @param limit 限制条数
     * @return 最新消息列表
     */
    @Select("SELECT * FROM raw_message ORDER BY created_at DESC LIMIT #{limit}")
    List<RawMessage> selectLatestMessages(@Param("limit") Integer limit);
    
    /**
     * 根据文本哈希查询消息（用于去重）
     * 
     * @param textHash 文本哈希
     * @return 消息信息
     */
    @Select("SELECT * FROM raw_message WHERE text_hash = #{textHash}")
    RawMessage selectByTextHash(@Param("textHash") String textHash);
    
    /**
     * 批量插入消息
     * 
     * @param messages 消息列表
     * @return 插入记录数
     */
    int batchInsert(@Param("messages") List<RawMessage> messages);

    /**
     * 获取待处理的消息列表
     *
     * @return 待处理的消息列表
     */
    @Select("SELECT * FROM raw_message WHERE processed = false ORDER BY created_at ASC, id ASC LIMIT 500") //这里按照业务需求进行限制，避免一次性捞取过多数据
    List<RawMessage> getPendingMessages();

    /**
     * 更新消息处理状态
     *
     * @param id        消息ID
     * @param processed 是否已处理
     */
    @Update("UPDATE raw_message SET processed = 1, updated_at = NOW() WHERE id = #{id} AND processed = 0")
    int claimPendingMessage(@Param("id") Long id);

    @Update("UPDATE raw_message SET processed = 3, updated_at = NOW() WHERE id = #{id} AND processed = 0")
    int markPendingMessageFailed(@Param("id") Long id);

    @Update("UPDATE raw_message SET processed = #{processed}, updated_at = NOW() WHERE id = #{id}")
    void updateProcessedStatus(@Param("id") Long id, @Param("processed") int processed);
}
