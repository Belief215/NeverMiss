package com.nevermiss.common.security;

import com.nevermiss.common.BusinessException;
import com.nevermiss.common.enums.ErrorCodeEnum;

public final class CurrentUserContext {

    private static final ThreadLocal<CurrentUser> HOLDER = new ThreadLocal<>();

    private CurrentUserContext() {
    }

    public static void set(CurrentUser currentUser) {
        HOLDER.set(currentUser);
    }

    public static CurrentUser get() {
        return HOLDER.get();
    }

    public static Long requireAccountId() {
        CurrentUser currentUser = HOLDER.get();
        if (currentUser == null || currentUser.accountId() == null) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), ErrorCodeEnum.UNAUTHORIZED.getMsg());
        }
        return currentUser.accountId();
    }

    public static String requireMobile() {
        CurrentUser currentUser = HOLDER.get();
        if (currentUser == null || currentUser.mobile() == null || currentUser.mobile().isBlank()) {
            throw new BusinessException(ErrorCodeEnum.UNAUTHORIZED.getCode(), ErrorCodeEnum.UNAUTHORIZED.getMsg());
        }
        return currentUser.mobile();
    }

    public static void clear() {
        HOLDER.remove();
    }
}
