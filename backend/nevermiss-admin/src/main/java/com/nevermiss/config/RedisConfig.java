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

    @Value("${spring.data.redis.database:0}")
    private int database;


    @Bean
    public RedissonClient redissonClient() {
        Config config = new Config();

        // Redisson 必须使用 "redis://
        String redisAddress = "redis://" + host + ":" + port;
        config.useSingleServer()
                .setAddress(redisAddress)
                .setDatabase(database);

        System.out.println("Redisson 正在连接: " + redisAddress + " (db=" + database + ")");
        return Redisson.create(config);
    }
}
