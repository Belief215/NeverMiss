package com.nevermiss.runner;

import com.nevermiss.listener.FeishuMessageConsumer;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

@Component
public class StreamGroupInit implements CommandLineRunner {
    @Autowired
    private FeishuMessageConsumer feishuMessageConsumer;
    @Override
    public void run(String... args) throws Exception {
        System.out.println("-----------------------------------------");
        System.out.println(">>> 飞书信息消费组正在创建 (FeishuMessageGroup has been creating) <<<");
        System.out.println("-----------------------------------------");
        feishuMessageConsumer.initStreamGroup();
    }
}
