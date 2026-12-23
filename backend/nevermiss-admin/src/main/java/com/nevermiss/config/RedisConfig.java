package com.nevermiss.config;

import org.redisson.Redisson;
import org.redisson.api.RedissonClient;
import org.redisson.config.Config;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class RedisConfig {

    @Value("${spring.data.redis.host}") //运行时从application.yml中获取redis的host属性，填入host中
    private String host;

    @Value("${spring.data.redis.port}")
    private int port;


    @Bean
    public RedissonClient redissonClient() {
        Config config = new Config();

        // Redisson 必须使用 "redis://
        String redisAddress = "redis://" + host + ":" + port;
        config.useSingleServer()
                .setAddress(redisAddress)
                .setDatabase(0); // 使用0号库存（当安装并启动一个 Redis 服务器时，它会自动为你创建 16 个逻辑数据库）

        System.out.println("Redisson 正在连接: " + redisAddress); // 打印日志方便调试
        return Redisson.create(config);
    }
}
