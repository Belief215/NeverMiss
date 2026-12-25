package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.SysUser;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;
import java.util.List;

/**
 * <p>
 * 系统用户Mapper接口
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Mapper
public interface SysUserMapper extends BaseMapper<SysUser> {
    
    /**
     * 根据平台类型和OpenID查询用户
     * 
     * @param platformType 平台类型
     * @param openId OpenID
     * @return 用户信息
     */
    @Select("SELECT * FROM sys_user WHERE platform_type = #{platformType} AND open_id = #{openId}")
    SysUser selectByPlatformAndOpenId(
            @Param("platformType") Integer platformType,
            @Param("openId") String openId);
    /**
     * 根据租户ID查询用户列表
     * 
     * @param tenantId 租户ID
     * @return 用户列表
     */
    @Select("SELECT * FROM sys_user WHERE tenant_id = #{tenantId} AND status = 1 ORDER BY created_at DESC")
    List<SysUser> selectByTenantId(@Param("tenantId") String tenantId);
    
    /**
     * 根据UnionID查询用户
     * 
     * @param unionId UnionID
     * @return 用户信息
     */
    @Select("SELECT * FROM sys_user WHERE union_id = #{unionId}")
    SysUser selectByUnionId(@Param("unionId") String unionId);
    
    /**
     * 根据邮箱查询用户
     * 
     * @param email 邮箱
     * @return 用户信息
     */
    @Select("SELECT * FROM sys_user WHERE email = #{email}")
    SysUser selectByEmail(@Param("email") String email);
    
    @Select("SELECT * FROM sys_user WHERE account_id = #{accountId} AND status <> 0 ORDER BY id")
    List<SysUser> selectActiveByAccountId(@Param("accountId") Long accountId);
    
    /**
     * 查询用户昵称（模糊查询）
     * 
     * @param nickname 昵称关键词
     * @return 用户列表
     */
    @Select("SELECT * FROM sys_user WHERE nickname LIKE CONCAT('%', #{nickname}, '%') AND status = 1")
    List<SysUser> selectByNickname(@Param("nickname") String nickname);
    
    /**
     * 统计租户下的用户数量
     * 
     * @param tenantId 租户ID
     * @return 用户数量
     */
    @Select("SELECT COUNT(*) FROM sys_user WHERE tenant_id = #{tenantId}")
    Long countByTenantId(@Param("tenantId") String tenantId);
    
    /**
     * 统计平台用户数量
     * 
     * @param platformType 平台类型
     * @return 用户数量
     */
    @Select("SELECT COUNT(*) FROM sys_user WHERE platform_type = #{platformType}")
    Long countByPlatformType(@Param("platformType") Integer platformType);
    
    /**
     * 统计时间段内的新增用户
     * 
     * @param startTime 开始时间
     * @param endTime 结束时间
     * @return 新增用户数量
     */
    @Select("SELECT COUNT(*) FROM sys_user WHERE created_at BETWEEN #{startTime} AND #{endTime}")
    Long countNewUsersByTimeRange(
            @Param("startTime") LocalDateTime startTime,
            @Param("endTime") LocalDateTime endTime);
    
    /**
     * 更新用户状态
     * 
     * @param id 用户ID
     * @param status 状态
     * @return 更新记录数
     */
    @Update("UPDATE sys_user SET status = #{status}, updated_at = NOW() WHERE id = #{id}")
    int updateStatus(@Param("id") Long id, @Param("status") Integer status);

    @Select("SELECT * FROM sys_user ORDER BY id FOR UPDATE")
    List<SysUser> selectAllForAccountMigration();

    @Update("""
            UPDATE sys_user
            SET account_id = #{accountId}, updated_at = NOW()
            WHERE id = #{userId} AND account_id IS NULL
            """)
    int bindAccountIfAbsent(@Param("userId") Long userId, @Param("accountId") Long accountId);
    
    /**
     * 更新用户头像
     * 
     * @param id 用户ID
     * @param avatarUrl 头像URL
     * @return 更新记录数
     */
    @Select("UPDATE sys_user SET avatar_url = #{avatarUrl}, updated_at = NOW() WHERE id = #{id}")
    int updateAvatar(@Param("id") Long id, @Param("avatarUrl") String avatarUrl);
    
    /**
     * 更新用户信息
     * 
     * @param id 用户ID
     * @param nickname 昵称
     * @param email 邮箱
     * @param mobile 手机号
     * @return 更新记录数
     */
    @Select("UPDATE sys_user SET nickname = #{nickname}, email = #{email}, mobile = #{mobile}, updated_at = NOW() WHERE id = #{id}")
    int updateUserInfo(
            @Param("id") Long id,
            @Param("nickname") String nickname,
            @Param("email") String email,
            @Param("mobile") String mobile);
    
    /**
     * 批量插入用户
     * 
     * @param users 用户列表
     * @return 插入记录数
     */
    int batchInsert(@Param("users") List<SysUser> users);
    
    /**
     * 查询用户及其群组信息
     * 
     * @param userId 用户ID
     * @return 用户信息（包含群组信息）
     */
    @Select("SELECT u.*, COUNT(DISTINCT r.group_id) as group_count " +
            "FROM sys_user u " +
            "LEFT JOIN sys_user_group_relation r ON u.id = r.user_id " +
            "WHERE u.id = #{userId} " +
            "GROUP BY u.id")
    SysUser selectUserWithGroupCount(@Param("userId") Long userId);

    /**
     * 按平台类型 + OpenID 精确查询用户名称（防止多平台同 openId 串人或抛 TooManyResultsException）。
     */
    @Select("SELECT nickname FROM sys_user WHERE platform_type = #{platformType} AND open_id = #{openId} LIMIT 1")
    String getUserNameByPlatformAndOpenId(
            @Param("platformType") Integer platformType,
            @Param("openId") String openId);

    /**
     * 查询用户名称通过OpenID（兼容旧调用方，带 LIMIT 1 兜底）
     *
     * @param openId OpenID
     * @return 用户名称
     */
    @Select("SELECT nickname FROM sys_user WHERE open_id = #{openId} LIMIT 1")
    String getUserNameByOpenId(@Param("openId") String openId);
}
