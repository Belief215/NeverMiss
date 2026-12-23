package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.Result;
import com.nevermiss.common.enums.ErrorCodeEnum;
import com.nevermiss.model.dto.MobileLoginDTO;
import com.nevermiss.model.vo.LoginVO;
import com.nevermiss.service.AccountAuthenticationService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/auth")
public class AuthController {

    @Autowired
    private AccountAuthenticationService accountAuthenticationService;

    @PostMapping("/mobile/login")
    public Result<LoginVO> loginByMobile(@RequestBody MobileLoginDTO request) {
        String mobile = request == null ? null : request.getMobile();
        if (mobile == null || mobile.trim().isEmpty()) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "手机号不能为空");
        }

        mobile = mobile.trim();
        if (!mobile.matches("^1[3-9]\\d{9}$")) {
            throw new BusinessException(ErrorCodeEnum.PARAM_ERROR.getCode(), "手机号格式不正确");
        }

        return Result.success(accountAuthenticationService.loginByMobile(mobile));
    }
}
