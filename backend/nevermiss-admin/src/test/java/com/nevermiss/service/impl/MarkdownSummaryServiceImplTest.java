package com.nevermiss.service.impl;

import cn.hutool.json.JSONObject;
import com.nevermiss.common.security.ServiceTokenFilter;
import com.nevermiss.model.dto.MarkdownSummaryGenerateDTO;
import com.nevermiss.model.entity.MarkdownFile;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.RawMessageMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.service.MarkdownStorageService;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class MarkdownSummaryServiceImplTest {

    private final MarkdownSummaryServiceImpl service = new MarkdownSummaryServiceImpl();

    @Test
    void parseMarkdownSummaryResponse_successEnvelope_returnsContent() {
        JSONObject obj = new JSONObject();
        obj.set("code", 200);
        obj.set("msg", "success");
        obj.set("data", "# Summary\n- Task 1");
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertEquals("# Summary\n- Task 1", result);
    }

    @Test
    void parseMarkdownSummaryResponse_nonSuccessEnvelope_returnsNull() {
        JSONObject obj = new JSONObject();
        obj.set("code", 500);
        obj.set("msg", "internal error");
        obj.set("data", null);
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertNull(result);
    }

    @Test
    void parseMarkdownSummaryResponse_missingData_returnsNull() {
        JSONObject obj = new JSONObject();
        obj.set("code", 200);
        obj.set("msg", "success");
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertNull(result);
    }

    @Test
    void parseMarkdownSummaryResponse_blankData_returnsNull() {
        JSONObject obj = new JSONObject();
        obj.set("code", 200);
        obj.set("msg", "success");
        obj.set("data", "   ");
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertNull(result);
    }

    @Test
    void parseMarkdownSummaryResponse_nullOrEmptyInput_returnsNull() {
        assertNull(service.parseMarkdownSummaryResponse(null));
        assertNull(service.parseMarkdownSummaryResponse(""));
        assertNull(service.parseMarkdownSummaryResponse("   "));
    }

    @Test
    void generateDailySummaryAttachesServiceTokenAndFallsBackOnUnauthorized() throws Exception {
        AtomicReference<String> receivedToken = new AtomicReference<>();
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/api/summarize", exchange -> {
            String token = exchange.getRequestHeaders().getFirst(ServiceTokenFilter.HEADER);
            receivedToken.set(token);
            if (!"test-shared-token".equals(token)) {
                byte[] err = "{\"code\":401,\"msg\":\"Unauthorized\"}".getBytes(StandardCharsets.UTF_8);
                exchange.sendResponseHeaders(401, err.length);
                try (OutputStream os = exchange.getResponseBody()) {
                    os.write(err);
                }
                return;
            }
            byte[] ok = "{\"code\":200,\"data\":\"# AI Authorized Summary\"}".getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().add("Content-Type", "application/json; charset=utf-8");
            exchange.sendResponseHeaders(200, ok.length);
            try (OutputStream os = exchange.getResponseBody()) {
                os.write(ok);
            }
        });
        server.start();
        try {
            MarkdownStorageService storage = mock(MarkdownStorageService.class);
            RawMessageMapper rawMapper = mock(RawMessageMapper.class);
            SysGroupMapper groupMapper = mock(SysGroupMapper.class);

            SysGroup group = new SysGroup();
            group.setId(1L);
            group.setName("演示群");
            group.setPlatformType(1);
            when(groupMapper.selectById(1L)).thenReturn(group);
            when(rawMapper.selectByGroupIdAndTimeRange(any(), any(), any())).thenReturn(List.of());
            when(storage.upsertDailySummary(any(MarkdownFile.class), any(LocalDate.class))).thenReturn(10L);
            when(storage.getMarkdownFileById(10L)).thenReturn(null);

            MarkdownSummaryServiceImpl svc = new MarkdownSummaryServiceImpl();
            ReflectionTestUtils.setField(svc, "summaryApiUrl", "http://127.0.0.1:" + server.getAddress().getPort() + "/api/summarize");
            ReflectionTestUtils.setField(svc, "serviceToken", "test-shared-token");
            ReflectionTestUtils.setField(svc, "markdownStorageService", storage);
            ReflectionTestUtils.setField(svc, "rawMessageMapper", rawMapper);
            ReflectionTestUtils.setField(svc, "sysGroupMapper", groupMapper);

            MarkdownSummaryGenerateDTO dto = new MarkdownSummaryGenerateDTO();
            dto.setTenantId("t1");
            dto.setGroupId(1L);
            dto.setSummaryDate(LocalDate.of(2026, 12, 23));

            var authed = svc.generateDailySummary(dto);
            assertEquals("test-shared-token", receivedToken.get());
            assertEquals("# AI Authorized Summary", authed.getContent());

            // 未配置令牌时被 AI 401 拒绝，平滑回退本地 Markdown 摘要。
            ReflectionTestUtils.setField(svc, "serviceToken", "");
            var fallback = svc.generateDailySummary(dto);
            assertTrue(fallback.getContent().contains("# Daily Summary 2026-12-23"));
        } finally {
            server.stop(0);
        }
    }
}
