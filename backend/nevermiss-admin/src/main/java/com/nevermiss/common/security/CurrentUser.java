package com.nevermiss.common.security;

public record CurrentUser(
        Long accountId,
        String mobile,
        Integer tokenVersion
) {
}
