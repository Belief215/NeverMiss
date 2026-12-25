package com.nevermiss.runner;

import com.nevermiss.listener.FeishuMessageConsumer;
import com.nevermiss.listener.InboundMessageConsumer;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

@Component
public class StreamGroupInit implements CommandLineRunner {

    @Autowired
    private InboundMessageConsumer inboundMessageConsumer;

    @Autowired
    private FeishuMessageConsumer feishuMessageConsumer;

    @Override
    public void run(String... args) {
        inboundMessageConsumer.initStreamGroup();
        feishuMessageConsumer.initStreamGroup();
    }
}
