package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.InboundWebhookSource;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;
import java.util.List;

@Mapper
public interface InboundWebhookSourceMapper extends BaseMapper<InboundWebhookSource> {

    @Select("SELECT * FROM inbound_webhook_source WHERE source_key = #{sourceKey} LIMIT 1")
    InboundWebhookSource selectBySourceKey(@Param("sourceKey") String sourceKey);

    @Select("SELECT * FROM inbound_webhook_source WHERE account_id = #{accountId} ORDER BY created_at DESC, id DESC")
    List<InboundWebhookSource> selectByAccountId(@Param("accountId") Long accountId);

    /**
     * 显式更新轮换后的密钥字段（允许将 previous_secret / previous_secret_expires_at 置 NULL 以支持立即作废旧密钥）。
     */
    @Update("""
            UPDATE inbound_webhook_source
            SET active_secret = #{activeSecret},
                previous_secret = #{previousSecret},
                previous_secret_expires_at = #{previousSecretExpiresAt},
                secret_version = #{secretVersion},
                secret_rotated_at = #{secretRotatedAt},
                updated_at = #{updatedAt}
            WHERE id = #{id} AND account_id = #{accountId}
            """)
    int updateRotatedSecret(
            @Param("id") Long id,
            @Param("accountId") Long accountId,
            @Param("activeSecret") String activeSecret,
            @Param("previousSecret") String previousSecret,
            @Param("previousSecretExpiresAt") LocalDateTime previousSecretExpiresAt,
            @Param("secretVersion") Integer secretVersion,
            @Param("secretRotatedAt") LocalDateTime secretRotatedAt,
            @Param("updatedAt") LocalDateTime updatedAt
    );

    @Update("""
            UPDATE inbound_webhook_source
            SET status = #{status},
                updated_at = #{updatedAt}
            WHERE id = #{id} AND account_id = #{accountId}
            """)
    int updateStatusByIdAndAccount(
            @Param("id") Long id,
            @Param("accountId") Long accountId,
            @Param("status") Integer status,
            @Param("updatedAt") LocalDateTime updatedAt
    );
}
