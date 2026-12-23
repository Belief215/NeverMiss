package com.nevermiss.service.ai;

import com.nevermiss.common.security.ServiceTokenFilter;
import com.nevermiss.model.dto.assistant.AssistantChatMessageDTO;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicReference;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class AiServiceStreamClientTest {

    @Test
    void streamAssistantSendsServiceTokenAndParsesSseWhenAuthorized() throws Exception {
        AtomicReference<String> receivedToken = new AtomicReference<>();
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/api/assistant/chat/stream", exchange -> {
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
            byte[] sse = "event: text_delta\ndata: {\"delta\":\"你好\"}\n\nevent: done\ndata: {\"text\":\"你好\"}\n\n"
                    .getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().add("Content-Type", "text/event-stream; charset=utf-8");
            exchange.sendResponseHeaders(200, sse.length);
            try (OutputStream os = exchange.getResponseBody()) {
                os.write(sse);
            }
        });
        server.start();
        try {
            String url = "http://127.0.0.1:" + server.getAddress().getPort() + "/api/assistant/chat/stream";

            AiServiceStreamClient client = new AiServiceStreamClient();
            ReflectionTestUtils.setField(client, "assistantChatStreamUrl", url);
            ReflectionTestUtils.setField(client, "streamReadTimeoutMs", 5000);
            ReflectionTestUtils.setField(client, "serviceToken", "test-shared-token");

            AssistantChatRequestDTO req = new AssistantChatRequestDTO();
            req.setConversationId("conv-1");
            AssistantChatMessageDTO msg = new AssistantChatMessageDTO();
            msg.setRole("user");
            msg.setContent("hi");
            req.setMessages(List.of(msg));

            List<AiServiceStreamClient.StreamEvent> events = new ArrayList<>();
            client.streamAssistant(req, 1L, List.of(10L), events::add, () -> false);

            assertEquals("test-shared-token", receivedToken.get());
            assertEquals(2, events.size());
            assertEquals("text_delta", events.get(0).event());
            assertEquals("done", events.get(1).event());

            // 未配置或错误令牌时上游返回 401，流式客户端必须抛出异常。
            ReflectionTestUtils.setField(client, "serviceToken", "");
            IOException ex = assertThrows(
                    IOException.class,
                    () -> client.streamAssistant(req, 1L, List.of(10L), events::add, () -> false)
            );
            assertTrue(ex.getMessage().contains("401"));
        } finally {
            server.stop(0);
        }
    }
}
