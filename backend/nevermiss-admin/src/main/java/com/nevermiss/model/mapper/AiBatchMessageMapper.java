package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.AiBatchMessage;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.util.List;

@Mapper
public interface AiBatchMessageMapper extends BaseMapper<AiBatchMessage> {

    @Select("SELECT * FROM ai_batch_message WHERE batch_id = #{batchId} ORDER BY id")
    List<AiBatchMessage> selectByBatchId(@Param("batchId") String batchId);

    @Update("UPDATE raw_message rm INNER JOIN ai_batch_message bm ON bm.raw_message_id = rm.id SET rm.processed = 0, rm.updated_at = NOW() WHERE bm.batch_id = #{batchId} AND rm.processed = 3")
    int resetFailedMessages(@Param("batchId") String batchId);

    @Update("UPDATE raw_message rm INNER JOIN ai_batch_message bm ON bm.raw_message_id = rm.id SET rm.processed = 3, rm.updated_at = NOW() WHERE bm.batch_id = #{batchId} AND rm.processed = 1")
    int markProcessingMessagesFailed(@Param("batchId") String batchId);

    @Update("UPDATE raw_message rm INNER JOIN ai_batch_message bm ON bm.raw_message_id = rm.id SET rm.processed = 0, rm.updated_at = NOW() WHERE bm.batch_id = #{batchId}")
    int resetAllMessagesToPending(@Param("batchId") String batchId);

    @Update("UPDATE raw_message rm INNER JOIN ai_batch_message bm ON bm.raw_message_id = rm.id SET rm.processed = 2, rm.updated_at = NOW() WHERE bm.batch_id = #{batchId}")
    int markAllMessagesDiscarded(@Param("batchId") String batchId);
}
