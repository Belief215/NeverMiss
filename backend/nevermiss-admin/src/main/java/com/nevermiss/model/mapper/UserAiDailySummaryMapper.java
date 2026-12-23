package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.UserAiDailySummary;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

@Mapper
public interface UserAiDailySummaryMapper extends BaseMapper<UserAiDailySummary> {

    /**
     * 按 (user_id, summary_date) 更新当日摘要。
     *
     * <p>历史页启用后每用户可保留多天记录（见 Summary_History_Page_Design.md 7.3），
     * 因此**不能**按 user_id 更新——那会同时覆盖该用户的历史摘要。
     */
    @Update("""
            UPDATE user_ai_daily_summary
            SET tenant_id = #{tenantId},
                batch_id = #{batchId},
                request_hash = #{requestHash},
                summary_text = #{summaryText},
                status = #{status},
                error_message = #{errorMessage},
                generated_at = #{generatedAt},
                updated_at = NOW()
            WHERE user_id = #{userId}
              AND summary_date = #{summaryDate}
            """)
    int updateByUserAndDate(@Param("tenantId") String tenantId,
                            @Param("userId") Long userId,
                            @Param("summaryDate") LocalDate summaryDate,
                            @Param("batchId") String batchId,
                            @Param("requestHash") String requestHash,
                            @Param("summaryText") String summaryText,
                            @Param("status") Integer status,
                            @Param("errorMessage") String errorMessage,
                            @Param("generatedAt") LocalDateTime generatedAt);

    /**
     * 保留给"推断既有租户"场景：取该用户最近一条记录即可。
     * 不再用于读取"今天的摘要"——那应按 (user_id, summary_date) 精确查询。
     */
    @Select("SELECT * FROM user_ai_daily_summary WHERE user_id = #{userId} ORDER BY summary_date DESC LIMIT 1")
    UserAiDailySummary selectLatestByUserId(@Param("userId") Long userId);

    @Select("""
            SELECT * FROM user_ai_daily_summary
            WHERE user_id = #{userId} AND summary_date = #{summaryDate}
            LIMIT 1
            """)
    UserAiDailySummary selectByUserAndDate(@Param("userId") Long userId,
                                           @Param("summaryDate") LocalDate summaryDate);

    /**
     * 历史页：按日期范围查询该用户的每日摘要（倒序）。
     *
     * <p>返回的是**已生成**的摘要；未生成的日期不会有行，由前端以"无 AI 摘要"呈现，
     * 不影响原始条目展示（见 Summary_History_Page_Design.md 7.3）。
     */
    @Select("""
            SELECT * FROM user_ai_daily_summary
            WHERE user_id = #{userId}
              AND summary_date >= #{from}
              AND summary_date <= #{to}
            ORDER BY summary_date DESC
            """)
    List<UserAiDailySummary> selectRangeByUser(@Param("userId") Long userId,
                                               @Param("from") LocalDate from,
                                               @Param("to") LocalDate to);
}
