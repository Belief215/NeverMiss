package com.nevermiss;

import org.mybatis.spring.annotation.MapperScan;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@MapperScan("com.nevermiss.model.mapper") // 扫描 Mapper 接口
@EnableScheduling // 开启定时任务
public class NevermissAdminApplication {

    public static void main(String[] args) {
        SpringApplication.run(NevermissAdminApplication.class, args);
    }

}
