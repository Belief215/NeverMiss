package com.nevermiss.controller;

import com.nevermiss.common.BusinessException;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.io.InputStream;
import java.util.concurrent.atomic.AtomicLong;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class WebhookInboundControllerBoundedReadTest {

    @Test
    void abortsHugeStreamingBodyImmediatelyAfterExceedingLimit() {
        long simulatedSize = 10L * 1024 * 1024; // 10 MB
        AtomicLong bytesRead = new AtomicLong(0);
        InputStream hugeStream = new InputStream() {
            private long remaining = simulatedSize;

            @Override
            public int read() {
                if (remaining <= 0) {
                    return -1;
                }
                remaining--;
                bytesRead.incrementAndGet();
                return 'a';
            }

            @Override
            public int read(byte[] b, int off, int len) throws IOException {
                if (remaining <= 0) {
                    return -1;
                }
                int toRead = (int) Math.min(len, remaining);
                remaining -= toRead;
                bytesRead.addAndGet(toRead);
                return toRead;
            }
        };

        int limit = 262144; // 256 KB
        BusinessException ex = assertThrows(
                BusinessException.class,
                () -> WebhookInboundController.readBoundedBody(hugeStream, limit)
        );
        assertEquals(413, ex.getCode());
        assertTrue(bytesRead.get() <= limit + 8192L,
                "Bounded reader must abort shortly after limit, actually read " + bytesRead.get() + " bytes");
    }
}
