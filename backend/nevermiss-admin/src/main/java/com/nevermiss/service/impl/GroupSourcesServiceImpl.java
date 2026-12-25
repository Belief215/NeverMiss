package com.nevermiss.service.impl;

import com.nevermiss.common.enums.PlatformType;
import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.entity.SysUserGroupRelation;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.mapper.SysUserGroupRelationMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.vo.GroupSourceAuthorizationPlatformVO;
import com.nevermiss.model.vo.GroupSourceListVO;
import com.nevermiss.model.vo.GroupSourceStatsVO;
import com.nevermiss.model.vo.GroupSourceVO;
import com.nevermiss.model.vo.PlatformIdentityVO;
import com.nevermiss.service.GroupSourcesService;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

@Service
public class GroupSourcesServiceImpl implements GroupSourcesService {

    private final SysUserMapper sysUserMapper;
    private final SysUserGroupRelationMapper sysUserGroupRelationMapper;
    private final SysGroupMapper sysGroupMapper;

    public GroupSourcesServiceImpl(
            SysUserMapper sysUserMapper,
            SysUserGroupRelationMapper sysUserGroupRelationMapper,
            SysGroupMapper sysGroupMapper
    ) {
        this.sysUserMapper = sysUserMapper;
        this.sysUserGroupRelationMapper = sysUserGroupRelationMapper;
        this.sysGroupMapper = sysGroupMapper;
    }

    @Override
    public GroupSourceListVO listSources(Long accountId) {
        List<SysUser> platformIdentities = accountId == null
                ? List.of()
                : sysUserMapper.selectActiveByAccountId(accountId);

        List<GroupSourceVO> sources = new ArrayList<>();
        for (SysUser identity : platformIdentities) {
            if (identity == null || identity.getId() == null) {
                continue;
            }
            List<SysUserGroupRelation> relations = sysUserGroupRelationMapper.selectByUserId(identity.getId());
            for (SysUserGroupRelation relation : relations) {
                GroupSourceVO source = toSourceVO(identity, relation);
                if (source != null) {
                    sources.add(source);
                }
            }
        }

        GroupSourceListVO result = new GroupSourceListVO();
        result.setPlatformIdentities(platformIdentities.stream().map(this::toPlatformIdentityVO).toList());
        result.setSources(sources);
        result.setStats(toStats(platformIdentities, sources));
        return result;
    }

    @Override
    public List<GroupSourceAuthorizationPlatformVO> listAuthorizationPlatforms(Long accountId) {
        if (accountId == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "当前账号不能为空");
        }
        return List.of(
                authorizationPlatform(PlatformType.WEBHOOK, true, null),
                authorizationPlatform(PlatformType.FEISHU, true, null),
                authorizationPlatform(PlatformType.BUSINESSWECHAT, false, "企业微信授权能力待接入")
        );
    }

    @Override
    public void updateMonitoring(Long accountId, Long groupId, Long platformIdentityId, Boolean monitoringEnabled) {
        if (accountId == null || groupId == null || platformIdentityId == null || monitoringEnabled == null) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "监听状态更新参数不完整");
        }

        SysUser identity = sysUserMapper.selectById(platformIdentityId);
        if (identity == null
                || !Objects.equals(identity.getAccountId(), accountId)
                || identity.isDisabled()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权操作该平台身份来源");
        }

        SysUserGroupRelation relation = sysUserGroupRelationMapper.selectByUserAndGroup(platformIdentityId, groupId);
        if (relation == null) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权操作该群组来源");
        }

        SysGroup group = sysGroupMapper.selectById(groupId);
        if (group == null || group.isDissolved()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "无权操作该群组来源");
        }
        if (!Objects.equals(identity.getTenantId(), group.getTenantId())
                || !Objects.equals(identity.getPlatformType(), group.getPlatformType())) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "来源身份与群组来源不一致");
        }

        int updated = sysUserGroupRelationMapper.updateMonitoringStatus(
                platformIdentityId,
                groupId,
                Boolean.TRUE.equals(monitoringEnabled) ? 1 : 0
        );
        if (updated != 1) {
            throw new BusinessException(ErrorCodeEnum.SYSTEM_ERROR.getCode(), "更新监听状态失败");
        }
    }

    private GroupSourceVO toSourceVO(SysUser identity, SysUserGroupRelation relation) {
        if (relation == null || relation.getGroupId() == null) {
            return null;
        }
        SysGroup group = sysGroupMapper.selectById(relation.getGroupId());
        if (group == null || group.isDissolved()) {
            return null;
        }
        if (!Objects.equals(identity.getTenantId(), group.getTenantId())
                || !Objects.equals(identity.getPlatformType(), group.getPlatformType())) {
            return null;
        }

        GroupSourceVO vo = new GroupSourceVO();
        vo.setGroupId(group.getId());
        vo.setTenantId(group.getTenantId());
        vo.setPlatformType(group.getPlatformType());
        vo.setPlatformTypeDesc(group.getPlatformTypeDesc());
        vo.setName(group.getName());
        vo.setMemberCount(group.getMemberCount());
        // 平台群聊的群主，仅用于卡片展示（平台群聊 ≠ NeverMiss 账号）。
        vo.setOwnerName(group.getOwnerName());
        vo.setMonitoringEnabled(relation.isMonitoringEnabled());
        vo.setPlatformIdentityId(identity.getId());
        return vo;
    }

    private PlatformIdentityVO toPlatformIdentityVO(SysUser identity) {
        PlatformIdentityVO vo = new PlatformIdentityVO();
        vo.setId(identity.getId());
        vo.setTenantId(identity.getTenantId());
        vo.setPlatformType(identity.getPlatformType());
        vo.setPlatformTypeDesc(identity.getPlatformTypeDesc());
        vo.setOpenId(identity.getOpenId());
        vo.setUnionId(identity.getUnionId());
        vo.setNickname(identity.getNickname());
        vo.setAvatarUrl(identity.getAvatarUrl());
        vo.setStatus(identity.getStatus());
        return vo;
    }

    private GroupSourceAuthorizationPlatformVO authorizationPlatform(
            PlatformType platformType,
            boolean enabled,
            String disabledReason
    ) {
        GroupSourceAuthorizationPlatformVO vo = new GroupSourceAuthorizationPlatformVO();
        vo.setPlatformType(platformType.getCode());
        vo.setPlatformTypeDesc(platformType.getDesc());
        vo.setEnabled(enabled);
        vo.setDisabledReason(disabledReason);
        return vo;
    }

    private GroupSourceStatsVO toStats(List<SysUser> platformIdentities, List<GroupSourceVO> sources) {
        GroupSourceStatsVO stats = new GroupSourceStatsVO();
        stats.setPlatformIdentityCount(platformIdentities.size());
        stats.setSourceCount(sources.size());
        stats.setMonitoringEnabledCount((int) sources.stream()
                .filter(source -> Boolean.TRUE.equals(source.getMonitoringEnabled()))
                .count());
        stats.setMemberCount(sources.stream()
                .map(GroupSourceVO::getMemberCount)
                .filter(Objects::nonNull)
                .reduce(0, Integer::sum));
        return stats;
    }
}
