package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.SysFile;
import org.apache.ibatis.annotations.Mapper;

import java.util.List;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

@Mapper
public interface SysFileMapper extends BaseMapper<SysFile> {

    /**
     * Assistant internal tool: generic group-scoped file listing.
     * Only successfully synced files; ordered by recency.
     */
    @Select("""
            <script>
            SELECT * FROM sys_file
            WHERE group_id IN
            <foreach collection="groupIds" item="gid" open="(" separator="," close=")">#{gid}</foreach>
            AND sync_status = 2
            ORDER BY created_at DESC
            LIMIT #{limit}
            </script>
            """)
    List<SysFile> selectForAssistant(@Param("groupIds") List<Long> groupIds,
                                     @Param("limit") Integer limit);
}
