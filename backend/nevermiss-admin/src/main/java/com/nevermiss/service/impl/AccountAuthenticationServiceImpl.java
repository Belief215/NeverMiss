package com.nevermiss.service.impl;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.common.security.JwtTokenService;
import com.nevermiss.config.AuthLoginProperties;
import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.mapper.SysAccountMapper;
import com.nevermiss.model.mapper.SysUserMapper;
import com.nevermiss.model.vo.LoginVO;
import com.nevermiss.model.vo.PlatformIdentityVO;
import com.nevermiss.service.AccountAuthenticationService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import java.util.List;

@Service
public class AccountAuthenticationServiceImpl implements AccountAuthenticationService {

    /**
     * 统一鉴权失败提示：不区分账号是否存在、是否禁用、是否未设密码或密码错误，防止账号枚举。
     */
    public static final String AUTH_FAILED_MESSAGE = "手机号或密码错误";

    /**
     * 恒定耗时占位的 BCrypt 哈希，防止通过响应时间差探测手机号是否已注册。
     */
    private static final String TIMING_GUARD_BCRYPT_HASH =
            "$2a$10$5TX/AZwS/CahAyPjg3xVg.ydzS8gvuq6LWID3kqr3JjmAgdSbPl2i";

    private final SysAccountMapper sysAccountMapper;
    private final SysUserMapper sysUserMapper;
    private final JwtTokenService jwtTokenService;
    private final PasswordEncoder passwordEncoder;
    private final AuthLoginProperties authLoginProperties;

    @Autowired
    public AccountAuthenticationServiceImpl(
            SysAccountMapper sysAccountMapper,
            SysUserMapper sysUserMapper,
            JwtTokenService jwtTokenService,
            PasswordEncoder passwordEncoder,
            AuthLoginProperties authLoginProperties
    ) {
        this.sysAccountMapper = sysAccountMapper;
        this.sysUserMapper = sysUserMapper;
        this.jwtTokenService = jwtTokenService;
        this.passwordEncoder = passwordEncoder;
        this.authLoginProperties = authLoginProperties;
    }

    AccountAuthenticationServiceImpl(
            SysAccountMapper sysAccountMapper,
            SysUserMapper sysUserMapper,
            JwtTokenService jwtTokenService
    ) {
        this(
                sysAccountMapper,
                sysUserMapper,
                jwtTokenService,
                new BCryptPasswordEncoder(),
                new AuthLoginProperties()
        );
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
    public LoginVO loginByMobile(String mobile, String password) {
        String normalizedMobile = mobile == null ? null : mobile.trim();
        if (normalizedMobile == null || normalizedMobile.isBlank()) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "手机号不能为空");
        }

        boolean hasPassword = password != null && !password.isBlank();
        boolean passwordlessAllowed = authLoginProperties != null
                && authLoginProperties.isPasswordlessDemoEnabled()
                && !hasPassword;

        SysAccount account = findAccountByMobile(normalizedMobile);
        if (!passwordlessAllowed) {
            if (!hasPassword) {
                throw unauthorized();
            }
            boolean passwordMatched;
            if (account != null && account.getPasswordHash() != null && !account.getPasswordHash().isBlank()) {
                passwordMatched = passwordEncoder.matches(password, account.getPasswordHash());
            } else {
                // 账号不存在或尚未设置密码哈希时仍执行一次 BCrypt 校验，消除时序侧信道
                passwordEncoder.matches(password, TIMING_GUARD_BCRYPT_HASH);
                passwordMatched = false;
            }
            if (!passwordMatched) {
                throw unauthorized();
            }
        }

        if (account == null || Integer.valueOf(0).equals(account.getStatus())) {
            throw unauthorized();
        }

        List<PlatformIdentityVO> platformIdentities = listActivePlatformIdentities(account.getId()).stream()
                .filter(identity -> identity != null && !Integer.valueOf(0).equals(identity.getStatus()))
                .map(this::toPlatformIdentityVO)
                .toList();
        if (platformIdentities.isEmpty()) {
            throw unauthorized();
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

    private BusinessException unauthorized() {
        return new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), AUTH_FAILED_MESSAGE);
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
