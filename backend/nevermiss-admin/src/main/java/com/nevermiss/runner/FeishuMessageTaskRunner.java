package com.nevermiss.runner;

import com.lark.oapi.ws.Client;
import com.nevermiss.service.FeishuMessageService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

@Component
@ConditionalOnProperty(prefix = "feishu.message", name = "enabled", havingValue = "true", matchIfMissing = true)
public class FeishuMessageTaskRunner  implements CommandLineRunner {
    @Autowired
    private FeishuMessageService feishuMessageService;

    @Override
    public void run(String... args) throws Exception {
        System.out.println("-----------------------------------------");
        System.out.println(">>> 飞书信息引擎正在启动 (FeiShu Message Engine Starting) <<<");
        System.out.println("-----------------------------------------");
        feishuMessageService.startService();
    }
}
