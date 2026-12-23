package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.AiBatch;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;
import java.util.List;

@Mapper
public interface AiBatchMapper extends BaseMapper<AiBatch> {

    @Select("SELECT * FROM ai_batch WHERE batch_id = #{batchId}")
    AiBatch selectByBatchId(@Param("batchId") String batchId);

    @Select("SELECT COALESCE(MAX(ab.attempt), 0) FROM ai_batch ab INNER JOIN ai_batch_message bm ON bm.batch_id = ab.batch_id WHERE bm.raw_message_id = #{rawMessageId}")
    int selectMaxAttemptByRawMessage(@Param("rawMessageId") Long rawMessageId);

    @Select("SELECT * FROM ai_batch WHERE status IN ('CLAIMED', 'CONTEXT_READY', 'INFER_REQUESTED', 'APPLYING') AND lease_until IS NOT NULL AND lease_until < #{now} ORDER BY id LIMIT #{limit} FOR UPDATE SKIP LOCKED")
    List<AiBatch> selectExpiredLeases(@Param("now") LocalDateTime now, @Param("limit") int limit);

    @Select("SELECT * FROM ai_batch WHERE status = 'DEAD_LETTER' ORDER BY updated_at DESC LIMIT #{offset}, #{limit}")
    List<AiBatch> selectDeadLetters(@Param("offset") int offset, @Param("limit") int limit);

    @Update("UPDATE ai_batch SET status = #{status}, attempt = #{attempt}, lease_owner = NULL, lease_until = NULL, error_code = NULL, error_message = NULL, updated_at = NOW() WHERE batch_id = #{batchId}")
    int resetBatchForRetry(@Param("batchId") String batchId, @Param("status") String status, @Param("attempt") Integer attempt);

    @Update("UPDATE ai_batch SET status = #{status}, attempt = COALESCE(attempt, 0) + 1, lease_owner = NULL, lease_until = NULL, error_code = #{errorCode}, error_message = #{errorMessage}, updated_at = NOW() WHERE batch_id = #{batchId}")
    int updateStatusAndIncrementAttempt(@Param("batchId") String batchId,
                                        @Param("status") String status,
                                        @Param("errorCode") String errorCode,
                                        @Param("errorMessage") String errorMessage);

    @Update("UPDATE ai_batch SET status = #{status}, lease_owner = NULL, lease_until = NULL, error_code = #{errorCode}, error_message = #{errorMessage}, updated_at = NOW() WHERE batch_id = #{batchId}")
    int updateFailure(@Param("batchId") String batchId,
                      @Param("status") String status,
                      @Param("errorCode") String errorCode,
                      @Param("errorMessage") String errorMessage);

    @Update("UPDATE ai_batch SET request_hash = #{requestHash}, updated_at = NOW() WHERE batch_id = #{batchId}")
    int updateRequestHash(@Param("batchId") String batchId, @Param("requestHash") String requestHash);

    @Update("UPDATE ai_batch SET response_hash = #{responseHash}, updated_at = NOW() WHERE batch_id = #{batchId}")
    int updateResponseHash(@Param("batchId") String batchId, @Param("responseHash") String responseHash);

    @Update("UPDATE ai_batch SET status = #{status}, lease_until = #{leaseUntil}, updated_at = NOW() WHERE batch_id = #{batchId}")
    int updateStatus(@Param("batchId") String batchId,
                     @Param("status") String status,
                     @Param("leaseUntil") LocalDateTime leaseUntil);
}
