package com.nevermiss.listener;

import com.nevermiss.service.AiBatchService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@Component
public class AiBatchRecoveryJob {

    @Autowired
    private AiBatchService aiBatchService;

    @Scheduled(cron = "0 */1 * * * ?")
    public void recoverExpiredBatches() {
        aiBatchService.recoverExpiredBatches();
    }
}
