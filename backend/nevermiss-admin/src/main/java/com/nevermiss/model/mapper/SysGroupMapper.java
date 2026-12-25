package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.model.entity.SysGroup;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.util.List;

/**
 * <p>
 * 系统群组Mapper接口
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-17
 */
@Mapper
public interface SysGroupMapper extends BaseMapper<SysGroup> {
    
    /**
     * 根据租户ID查询群组列表
     * 
     * @param tenantId 租户ID
     * @return 群组列表
     */
    @Select("SELECT * FROM sys_group WHERE tenant_id = #{tenantId} AND status = 1 ORDER BY created_at DESC")
    List<SysGroup> selectByTenantId(@Param("tenantId") String tenantId);

    /**
     *  根据ID查询群组名字
     *  @param id
     *  @return 群组名字
     */
    @Select("SELECT name FROM sys_group WHERE id = #{id}")
    String selectNameById(@Param("id") Long id);

    /**
     * 根据平台类型和群聊ID查询群组
     * 
     * @param platformType 平台类型
     * @param openChatId 群聊ID
     * @return 群组信息
     */
    @Select("SELECT * FROM sys_group WHERE platform_type = #{platformType} AND open_chat_id = #{openChatId}")
    SysGroup selectByPlatformAndChatId(
            @Param("platformType") Integer platformType,
            @Param("openChatId") String openChatId);
    
    /**
     * 统计租户下的群组数量
     * 
     * @param tenantId 租户ID
     * @return 群组数量
     */
    @Select("SELECT COUNT(*) FROM sys_group WHERE tenant_id = #{tenantId} AND status = 1")
    Long countByTenantId(@Param("tenantId") String tenantId);
    
    /**
     * 更新群组成员数量
     * 
     * @param id 群组ID
     * @param memberCount 成员数量
     * @return 更新记录数
     */
    @Select("UPDATE sys_group SET member_count = #{memberCount}, updated_at = NOW() WHERE id = #{id}")
    int updateMemberCount(@Param("id") Long id, @Param("memberCount") Integer memberCount);


    /**
     * 根据平台类型和群聊ID查询群组ID
     *
     * @param platformType 平台类型
     * @param openChatId 群聊ID
     * @return 群组ID
     */
    @Select("SELECT id FROM sys_group WHERE platform_type = #{platformType} AND open_chat_id = #{openChatId}")
    Long selectGroupIdByChatId(@Param("platformType") String platformType, @Param("openChatId") String openChatId);

    /**
     * 通过群组ID查询平台类型
     * @param groupId 群组ID
     * @return 平台类型
     */
    @Select("SELECT platform_type FROM sys_group WHERE id = #{groupId}")
    PlatformType selectPlatformTypeById(@Param("groupId") Long groupId);

    @Update("UPDATE sys_group SET status = #{status}, updated_at = NOW() WHERE id = #{id}")
    int updateStatus(@Param("id") Long id, @Param("status") Integer status);
}