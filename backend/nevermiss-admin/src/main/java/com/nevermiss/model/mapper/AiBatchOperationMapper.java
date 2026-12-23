package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.AiBatchOperation;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.util.List;

@Mapper
public interface AiBatchOperationMapper extends BaseMapper<AiBatchOperation> {

    @Select("SELECT * FROM ai_batch_operation WHERE batch_id = #{batchId} ORDER BY operation_index")
    List<AiBatchOperation> selectByBatchId(@Param("batchId") String batchId);

    @Update("UPDATE ai_batch_operation SET status = #{status}, result_item_id = #{resultItemId}, updated_at = NOW() WHERE batch_id = #{batchId} AND operation_index = #{operationIndex}")
    int updateApplied(@Param("batchId") String batchId,
                      @Param("operationIndex") int operationIndex,
                      @Param("status") String status,
                      @Param("resultItemId") Long resultItemId);
}
