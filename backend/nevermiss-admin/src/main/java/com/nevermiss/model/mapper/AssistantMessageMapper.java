package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.AssistantMessage;
import org.apache.ibatis.annotations.Delete;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.List;

@Mapper
public interface AssistantMessageMapper extends BaseMapper<AssistantMessage> {

    @Select("""
            SELECT * FROM assistant_message
            WHERE conversation_id = #{conversationId} AND account_id = #{accountId}
            ORDER BY id ASC
            """)
    List<AssistantMessage> selectByConversation(@Param("conversationId") String conversationId,
                                                @Param("accountId") Long accountId);

    /** Hard delete for both messages and the owning conversation row. */
    @Delete("DELETE FROM assistant_message WHERE conversation_id = #{conversationId} AND account_id = #{accountId}")
    int deleteByConversation(@Param("conversationId") String conversationId,
                             @Param("accountId") Long accountId);
}
