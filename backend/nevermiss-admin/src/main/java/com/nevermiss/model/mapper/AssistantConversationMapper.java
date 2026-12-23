package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.AssistantConversation;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.List;

@Mapper
public interface AssistantConversationMapper extends BaseMapper<AssistantConversation> {

    /** Conversation list for one account, newest first. */
    @Select("""
            SELECT * FROM assistant_conversation
            WHERE account_id = #{accountId}
            ORDER BY last_message_at DESC, id DESC
            LIMIT #{offset}, #{limit}
            """)
    List<AssistantConversation> selectPageByAccount(@Param("accountId") Long accountId,
                                                    @Param("offset") int offset,
                                                    @Param("limit") int limit);

    @Select("SELECT COUNT(*) FROM assistant_conversation WHERE account_id = #{accountId}")
    long countByAccount(@Param("accountId") Long accountId);

    /** Ownership check: returns null when the conversation does not belong to the account. */
    @Select("""
            SELECT * FROM assistant_conversation
            WHERE conversation_id = #{conversationId} AND account_id = #{accountId}
            LIMIT 1
            """)
    AssistantConversation selectOwned(@Param("conversationId") String conversationId,
                                      @Param("accountId") Long accountId);
}
