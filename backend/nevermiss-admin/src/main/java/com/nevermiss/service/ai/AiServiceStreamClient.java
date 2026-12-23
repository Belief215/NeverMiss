package com.nevermiss.service.ai;

import cn.hutool.json.JSONObject;
import cn.hutool.json.JSONUtil;
import com.nevermiss.common.security.ServiceTokenFilter;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import okhttp3.MediaType;
import okhttp3.OkHttpClient;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;
import okhttp3.ResponseBody;
import okio.BufferedSource;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.io.IOException;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;

/**
 * Streaming (SSE) transport for the Python assistant harness.
 *
 * Reads the harness event stream and hands each decoded event to a callback, so
 * the controller can forward it to the browser while the model is still
 * generating. Kept separate from {@link AiServiceHttpClient} because the
 * lifecycle (long-lived body, explicit cancellation) differs from the
 * buffered one-shot calls.
 */
@Component
public class AiServiceStreamClient {

    private static final MediaType JSON_TYPE = MediaType.get("application/json; charset=utf-8");

    @Value("${ai.service.assistant-chat-stream-url:http://127.0.0.1:8000/api/assistant/chat/stream}")
    private String assistantChatStreamUrl;

    @Value("${ai.service.stream-read-timeout-ms:180000}")
    private int streamReadTimeoutMs;

    @Value("${nevermiss.service.token:}")
    private String serviceToken;

    private final OkHttpClient client = new OkHttpClient.Builder()
            // No overall call timeout: a long answer may legitimately stream for a while.
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(0, TimeUnit.MILLISECONDS)
            .writeTimeout(10, TimeUnit.SECONDS)
            .build();

    /**
     * A decoded stream event: `event` name plus its raw JSON `data` payload.
     */
    public record StreamEvent(String event, JSONObject data) {}

    /**
     * Streams one assistant run, invoking {@code onEvent} per event.
     *
     * @param onEvent   called for every decoded event
     * @param isCancelled polled between frames so a disconnected browser stops
     *                    the upstream request instead of generating into a void
     */
    public void streamAssistant(AssistantChatRequestDTO request, Long accountId, java.util.List<Long> groupIds,
                                Consumer<StreamEvent> onEvent, java.util.function.BooleanSupplier isCancelled)
            throws IOException {
        JSONObject payload = new JSONObject();
        payload.set("accountId", accountId);
        payload.set("groupIds", groupIds);
        payload.set("conversationId", request.getConversationId());
        // 用户选定的参考文件（可多份）：随作用域下发，模型无法指定（见文档生成 Spec 5.2）
        if (request.getReferenceFileIds() != null && !request.getReferenceFileIds().isEmpty()) {
            payload.set("referenceFileIds", request.getReferenceFileIds());
        }
        payload.set("messages", request.getMessages());

        Request.Builder requestBuilder = new Request.Builder()
                .url(assistantChatStreamUrl)
                .post(RequestBody.create(JSONUtil.toJsonStr(payload), JSON_TYPE))
                .header("Accept", "text/event-stream");
        String token = serviceToken == null ? "" : serviceToken.trim();
        if (!token.isEmpty()) {
            requestBuilder.header(ServiceTokenFilter.HEADER, token);
        }
        Request httpRequest = requestBuilder.build();

        OkHttpClient streamingClient = client.newBuilder()
                .readTimeout(streamReadTimeoutMs, TimeUnit.MILLISECONDS)
                .build();

        try (Response response = streamingClient.newCall(httpRequest).execute()) {
            if (!response.isSuccessful()) {
                throw new IOException("AI 助理流式接口返回异常状态: " + response.code());
            }
            ResponseBody body = response.body();
            if (body == null) {
                throw new IOException("AI 助理流式响应为空");
            }

            BufferedSource source = body.source();
            String eventName = null;
            StringBuilder dataBuffer = new StringBuilder();

            while (!source.exhausted()) {
                if (isCancelled != null && isCancelled.getAsBoolean()) {
                    return;
                }
                String line = source.readUtf8Line();
                if (line == null) {
                    break;
                }
                if (line.isEmpty()) {
                    // Blank line terminates one SSE frame.
                    if (eventName != null) {
                        emit(onEvent, eventName, dataBuffer.toString());
                    }
                    eventName = null;
                    dataBuffer.setLength(0);
                    continue;
                }
                if (line.startsWith("event:")) {
                    eventName = line.substring("event:".length()).trim();
                } else if (line.startsWith("data:")) {
                    if (dataBuffer.length() > 0) {
                        dataBuffer.append('\n');
                    }
                    dataBuffer.append(line.substring("data:".length()).trim());
                }
            }

            // Flush a trailing frame that was not followed by a blank line.
            if (eventName != null) {
                emit(onEvent, eventName, dataBuffer.toString());
            }
        }
    }

    private void emit(Consumer<StreamEvent> onEvent, String eventName, String rawData) {
        if (rawData.isEmpty()) {
            onEvent.accept(new StreamEvent(eventName, new JSONObject()));
            return;
        }
        try {
            onEvent.accept(new StreamEvent(eventName, JSONUtil.parseObj(rawData)));
        } catch (Exception parseFailure) {
            // A malformed frame must not kill an otherwise healthy stream.
            onEvent.accept(new StreamEvent(eventName, new JSONObject()));
        }
    }
}
