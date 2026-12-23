package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.MarkdownFile;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;
import java.util.List;

@Mapper
public interface MarkdownFileMapper extends BaseMapper<MarkdownFile> {

    @Select("SELECT * FROM markdown_file WHERE group_id = #{groupId} AND status = 0 ORDER BY updated_at DESC LIMIT #{limit}")
    List<MarkdownFile> selectByGroupId(@Param("groupId") Long groupId, @Param("limit") Integer limit);

    @Select("SELECT * FROM markdown_file WHERE tenant_id = #{tenantId} AND status = 0 ORDER BY updated_at DESC LIMIT #{limit}")
    List<MarkdownFile> selectByTenantId(@Param("tenantId") String tenantId, @Param("limit") Integer limit);

    @Select("SELECT * FROM markdown_file WHERE extracted_item_id = #{extractedItemId} AND status = 0 ORDER BY created_at DESC")
    List<MarkdownFile> selectByExtractedItemId(@Param("extractedItemId") Long extractedItemId);

    @Select("SELECT * FROM markdown_file WHERE file_hash = #{fileHash} AND tenant_id = #{tenantId} AND status = 0")
    MarkdownFile selectByFileHash(@Param("fileHash") String fileHash, @Param("tenantId") String tenantId);

    @Select("SELECT * FROM markdown_file WHERE is_template = #{isTemplate} AND tenant_id = #{tenantId} AND status = 0 ORDER BY updated_at DESC")
    List<MarkdownFile> selectByTemplateType(@Param("isTemplate") Boolean isTemplate, @Param("tenantId") String tenantId);

    @Select("SELECT * FROM markdown_file WHERE template_type = #{templateType} AND tenant_id = #{tenantId} AND status = 0 ORDER BY updated_at DESC")
    List<MarkdownFile> selectByTemplateTypeName(@Param("templateType") String templateType, @Param("tenantId") String tenantId);

    @Select("SELECT * FROM markdown_file WHERE tags LIKE CONCAT('%', #{tag}, '%') AND tenant_id = #{tenantId} AND status = 0 ORDER BY updated_at DESC")
    List<MarkdownFile> selectByTag(@Param("tag") String tag, @Param("tenantId") String tenantId);

    @Select("SELECT * FROM markdown_file WHERE tenant_id = #{tenantId} AND status = 0 ORDER BY updated_at DESC LIMIT #{limit}")
    List<MarkdownFile> selectRecentlyUpdated(@Param("tenantId") String tenantId, @Param("limit") Integer limit);

    @Select("SELECT COUNT(*) FROM markdown_file WHERE group_id = #{groupId} AND status = 0")
    Long countByGroupId(@Param("groupId") Long groupId);

    @Select("SELECT COUNT(*) FROM markdown_file WHERE tenant_id = #{tenantId} AND status = 0")
    Long countByTenantId(@Param("tenantId") String tenantId);

    @Update("UPDATE markdown_file SET status = #{status}, updated_at = NOW() WHERE id = #{id}")
    int updateStatus(@Param("id") Long id, @Param("status") Integer status);

    @Update("UPDATE markdown_file SET content = #{content}, file_size = #{fileSize}, file_hash = #{fileHash}, updated_at = NOW() WHERE id = #{id}")
    int updateContent(@Param("id") Long id,
                      @Param("content") String content,
                      @Param("fileSize") Long fileSize,
                      @Param("fileHash") String fileHash);

    @Select("SELECT * FROM markdown_file WHERE created_at BETWEEN #{startTime} AND #{endTime} AND tenant_id = #{tenantId} AND status = 0 ORDER BY created_at DESC")
    List<MarkdownFile> selectByCreatedTimeRange(@Param("startTime") LocalDateTime startTime,
                                                @Param("endTime") LocalDateTime endTime,
                                                @Param("tenantId") String tenantId);

    @Select("SELECT * FROM markdown_file " +
            "WHERE tenant_id = #{tenantId} AND group_id = #{groupId} AND template_type = 'daily_summary' " +
            "AND tags LIKE CONCAT('%date:', #{summaryDate}, '%') AND status = 0 " +
            "ORDER BY updated_at DESC LIMIT 1")
    MarkdownFile selectDailySummary(@Param("tenantId") String tenantId,
                                    @Param("groupId") Long groupId,
                                    @Param("summaryDate") String summaryDate);

    @Select({
            "<script>",
            "SELECT * FROM markdown_file",
            "WHERE template_type = 'daily_summary'",
            "AND status = 0",
            "AND tags LIKE CONCAT('%date:', #{summaryDate}, '%')",
            "AND group_id IN",
            "<foreach collection='groupIds' item='groupId' open='(' separator=',' close=')'>",
            "#{groupId}",
            "</foreach>",
            "ORDER BY updated_at DESC",
            "</script>"
    })
    List<MarkdownFile> selectDailySummariesByGroupIds(@Param("groupIds") List<Long> groupIds,
                                                      @Param("summaryDate") String summaryDate);

    int batchInsert(@Param("files") List<MarkdownFile> files);
}
