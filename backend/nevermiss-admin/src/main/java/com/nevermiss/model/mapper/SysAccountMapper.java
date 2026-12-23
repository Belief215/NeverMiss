package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.SysAccount;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.List;

@Mapper
public interface SysAccountMapper extends BaseMapper<SysAccount> {

    @Select("SELECT * FROM sys_account WHERE mobile = #{mobile} LIMIT 1")
    SysAccount selectByMobile(@Param("mobile") String mobile);

    @Select("SELECT * FROM sys_account ORDER BY id FOR UPDATE")
    List<SysAccount> selectAllForUpdate();
}
