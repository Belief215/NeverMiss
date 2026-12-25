package com.nevermiss.service;

import com.nevermiss.model.entity.SysAccount;
import com.nevermiss.model.entity.SysUser;
import com.nevermiss.model.vo.LoginVO;

import java.util.List;

public interface AccountAuthenticationService {

    SysAccount findAccountByMobile(String mobile);

    List<SysUser> listActivePlatformIdentities(Long accountId);

    LoginVO loginByMobile(String mobile, String password);

    default LoginVO loginByMobile(String mobile) {
        return loginByMobile(mobile, null);
    }
}
