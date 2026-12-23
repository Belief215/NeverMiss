package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.common.security.JwtTokenService;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.vo.LoginVO;
import com.nevermiss.model.vo.PlatformIdentityVO;
import com.nevermiss.service.AccountAuthenticationService;
import org.springframework.stereotype.Service;

import java.util.List;

@Service
public class AccountAuthenticationServiceImpl implements AccountAuthenticationService {

    private final SysAccountMapper sysAccountMapper;
    private final SysUserMapper sysUserMapper;
    private final JwtTokenService jwtTokenService;

    public AccountAuthenticationServiceImpl(
            SysAccountMapper sysAccountMapper,
            SysUserMapper sysUserMapper,
            JwtTokenService jwtTokenService
    ) {
        this.sysAccountMapper = sysAccountMapper;
        this.sysUserMapper = sysUserMapper;
        this.jwtTokenService = jwtTokenService;
    }

    @Override
    public SysAccount findAccountByMobile(String mobile) {
        if (mobile == null || mobile.isBlank()) {
            return null;
        }
        return sysAccountMapper.selectByMobile(mobile.trim());
    }

    @Override
    public List<SysUser> listActivePlatformIdentities(Long accountId) {
        if (accountId == null) {
            return List.of();
        }
        return sysUserMapper.selectActiveByAccountId(accountId);
    }

    @Override
    public LoginVO loginByMobile(String mobile) {
        String normalizedMobile = mobile == null ? null : mobile.trim();
        if (normalizedMobile == null || normalizedMobile.isBlank()) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "手机号不能为空");
        }

        SysAccount account = findAccountByMobile(normalizedMobile);
        if (account == null) {
            throw new BusinessException(ErrorCodeEnum.USER_NOT_FOUND.getCode(), "用户不存在或尚未绑定平台身份");
        }
        if (Integer.valueOf(0).equals(account.getStatus())) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "用户已禁用");
        }

        List<PlatformIdentityVO> platformIdentities = listActivePlatformIdentities(account.getId()).stream()
                .filter(identity -> identity != null && !Integer.valueOf(0).equals(identity.getStatus()))
                .map(this::toPlatformIdentityVO)
                .toList();
        if (platformIdentities.isEmpty()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), "用户不存在或尚未绑定平台身份");
        }

        LoginVO loginVO = new LoginVO();
        loginVO.setAccountId(account.getId());
        loginVO.setMobile(account.getMobile());
        loginVO.setNickname(account.getNickname());
        loginVO.setAvatarUrl(account.getAvatarUrl());
        loginVO.setStatus(account.getStatus());
        loginVO.setToken(jwtTokenService.generateAccountToken(account.getId(), account.getMobile()));
        loginVO.setTokenType("Bearer");
        loginVO.setPlatformIdentities(platformIdentities);
        return loginVO;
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
}
