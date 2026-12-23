package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.SysUserGroupRelation;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;
import java.util.List;

/**
 * <p>
 * 用户-群组关系Mapper接口
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-18
 */
@Mapper
public interface SysUserGroupRelationMapper extends BaseMapper<SysUserGroupRelation> {
    
    /**
     * 根据用户ID查询关系列表
     * 
     * @param userId 用户ID
     * @return 关系列表
     */
    @Select("SELECT * FROM sys_user_group_relation WHERE user_id = #{userId} ORDER BY join_time DESC")
    List<SysUserGroupRelation> selectByUserId(@Param("userId") Long userId);
    
    /**
     * 根据群组ID查询关系列表
     * 
     * @param groupId 群组ID
     * @return 关系列表
     */
    @Select("SELECT * FROM sys_user_group_relation WHERE group_id = #{groupId} ORDER BY join_time DESC")
    List<SysUserGroupRelation> selectByGroupId(@Param("groupId") Long groupId);

    @Select("""
            <script>
            SELECT DISTINCT group_id
            FROM sys_user_group_relation
            WHERE is_monitoring = 1
              AND user_id IN
              <foreach collection="userIds" item="userId" open="(" separator="," close=")">
                #{userId}
              </foreach>
            </script>
            """)
    List<Long> selectMonitoringGroupIdsByUserIds(@Param("userIds") List<Long> userIds);
    /**
     * 根据用户ID和群组ID查询关系
     * 
     * @param userId 用户ID
     * @param groupId 群组ID
     * @return 关系信息
     */
    @Select("SELECT * FROM sys_user_group_relation WHERE user_id = #{userId} AND group_id = #{groupId}")
    SysUserGroupRelation selectByUserAndGroup(
            @Param("userId") Long userId,
            @Param("groupId") Long groupId);
    
    /**
     * 查询用户加入的群组数量
     * 
     * @param userId 用户ID
     * @return 群组数量
     */
    @Select("SELECT COUNT(*) FROM sys_user_group_relation WHERE user_id = #{userId}")
    Long countGroupsByUserId(@Param("userId") Long userId);
    
    /**
     * 查询群组中的用户数量
     * 
     * @param groupId 群组ID
     * @return 用户数量
     */
    @Select("SELECT COUNT(*) FROM sys_user_group_relation WHERE group_id = #{groupId}")
    Long countUsersByGroupId(@Param("groupId") Long groupId);
    
    /**
     * 查询开启监控的用户数量
     * 
     * @param groupId 群组ID
     * @return 开启监控的用户数量
     */
    @Select("SELECT COUNT(*) FROM sys_user_group_relation WHERE group_id = #{groupId} AND is_monitoring = 1")
    Long countMonitoringUsersByGroupId(@Param("groupId") Long groupId);
    
    /**
     * 更新用户的监控状态
     * 
     * @param userId 用户ID
     * @param groupId 群组ID
     * @param isMonitoring 监控状态
     * @return 更新记录数
     */
    @Update("UPDATE sys_user_group_relation SET is_monitoring = #{isMonitoring} WHERE user_id = #{userId} AND group_id = #{groupId}")
    int updateMonitoringStatus(
            @Param("userId") Long userId,
            @Param("groupId") Long groupId,
            @Param("isMonitoring") Integer isMonitoring);
    
    /**
     * 批量插入用户-群组关系
     * 
     * @param relations 关系列表
     * @return 插入记录数
     */
    int batchInsert(@Param("relations") List<SysUserGroupRelation> relations);
    
    /**
     * 批量删除用户-群组关系
     * 
     * @param userId 用户ID
     * @param groupIds 群组ID列表
     * @return 删除记录数
     */
    int batchDeleteByUserAndGroups(
            @Param("userId") Long userId,
            @Param("groupIds") List<Long> groupIds);
    
    /**
     * 批量删除群组-用户关系
     * 
     * @param groupId 群组ID
     * @param userIds 用户ID列表
     * @return 删除记录数
     */
    int batchDeleteByGroupAndUsers(
            @Param("groupId") Long groupId,
            @Param("userIds") List<Long> userIds);
    
    /**
     * 查询用户加入的群组ID列表
     * 
     * @param userId 用户ID
     * @return 群组ID列表
     */
    @Select("SELECT group_id FROM sys_user_group_relation WHERE user_id = #{userId}")
    List<Long> selectGroupIdsByUserId(@Param("userId") Long userId);
    
    /**
     * 查询群组中的用户ID列表
     * 
     * @param groupId 群组ID
     * @return 用户ID列表
     */
    @Select("SELECT user_id FROM sys_user_group_relation WHERE group_id = #{groupId}")
    List<Long> selectUserIdsByGroupId(@Param("groupId") Long groupId);
    
    /**
     * 查询用户最近加入的群组
     * 
     * @param userId 用户ID
     * @param limit 限制数量
     * @return 关系列表
     */
    @Select("SELECT * FROM sys_user_group_relation WHERE user_id = #{userId} ORDER BY join_time DESC LIMIT #{limit}")
    List<SysUserGroupRelation> selectRecentGroupsByUserId(
            @Param("userId") Long userId,
            @Param("limit") Integer limit);
    
    /**
     * 查询群组最近加入的用户
     * 
     * @param groupId 群组ID
     * @param limit 限制数量
     * @return 关系列表
     */
    @Select("SELECT * FROM sys_user_group_relation WHERE group_id = #{groupId} ORDER BY join_time DESC LIMIT #{limit}")
    List<SysUserGroupRelation> selectRecentUsersByGroupId(
            @Param("groupId") Long groupId,
            @Param("limit") Integer limit);
    
    /**
     * 统计时间段内新增的关系数量
     * 
     * @param startTime 开始时间
     * @param endTime 结束时间
     * @return 新增关系数量
     */
    @Select("SELECT COUNT(*) FROM sys_user_group_relation WHERE join_time BETWEEN #{startTime} AND #{endTime}")
    Long countNewRelationsByTimeRange(
            @Param("startTime") LocalDateTime startTime,
            @Param("endTime") LocalDateTime endTime);
    
    /**
     * 查询用户和群组的详细信息（关联查询）
     * 
     * @param userId 用户ID
     * @param groupId 群组ID
     * @return 关系信息（包含用户和群组详情）
     */
    @Select("SELECT r.*, u.*, g.* " +
            "FROM sys_user_group_relation r " +
            "LEFT JOIN sys_user u ON r.user_id = u.id " +
            "LEFT JOIN sys_group g ON r.group_id = g.id " +
            "WHERE r.user_id = #{userId} AND r.group_id = #{groupId}")
    SysUserGroupRelation selectRelationWithDetails(
            @Param("userId") Long userId,
            @Param("groupId") Long groupId);
    
    /**
     * 查询用户的所有关系（包含详情）
     * 
     * @param userId 用户ID
     * @return 关系列表（包含群组详情）
     */
    @Select("SELECT r.*, g.* " +
            "FROM sys_user_group_relation r " +
            "LEFT JOIN sys_group g ON r.group_id = g.id " +
            "WHERE r.user_id = #{userId} " +
            "ORDER BY r.join_time DESC")
    List<SysUserGroupRelation> selectUserRelationsWithGroupDetails(@Param("userId") Long userId);
    
    /**
     * 查询群组的所有关系（包含详情）
     * 
     * @param groupId 群组ID
     * @return 关系列表（包含用户详情）
     */
    @Select("SELECT r.*, u.* " +
            "FROM sys_user_group_relation r " +
            "LEFT JOIN sys_user u ON r.user_id = u.id " +
            "WHERE r.group_id = #{groupId} " +
            "ORDER BY r.join_time DESC")
    List<SysUserGroupRelation> selectGroupRelationsWithUserDetails(@Param("groupId") Long groupId);

}
