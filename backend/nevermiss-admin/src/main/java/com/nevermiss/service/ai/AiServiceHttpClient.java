package com.nevermiss.service.ai;

import cn.hutool.http.HttpRequest;
import cn.hutool.http.HttpResponse;
import cn.hutool.json.JSONArray;
import cn.hutool.json.JSONObject;
import cn.hutool.json.JSONUtil;
import com.nevermiss.common.security.ServiceTokenFilter;
import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.dto.DailySummaryGenerateRequestDTO;
import com.nevermiss.model.dto.DailySummaryGenerateResponseDTO;
import com.nevermiss.model.dto.assistant.AssistantChatRequestDTO;
import com.nevermiss.model.dto.assistant.AssistantChatMessageDTO;
import com.nevermiss.model.vo.AssistantChatResponseVO;
import com.nevermiss.model.vo.AssistantCitationVO;
import com.nevermiss.model.vo.AssistantEventVO;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * Default Http transport for the Python Harness.
 *
 * Keeps the raw protocol / envelope handling in one place so services can
 * consume the harness without repeating HTTP + parsing concerns.
 */
@Component
public class AiServiceHttpClient implements AiServiceClient {

    @Value("${ai.service.analyze-group-messages-url:http://127.0.0.1:8000/api/analyze_group_messages}")
    private String analyzeGroupMessagesUrl;

    @Value("${ai.service.daily-summary-url:http://127.0.0.1:8000/api/generate_daily_summary}")
    private String dailySummaryUrl;

    @Value("${ai.service.assistant-chat-url:http://127.0.0.1:8000/api/assistant/chat}")
    private String assistantChatUrl;

    @Value("${ai.service.request-timeout-ms:90000}")
    private int aiRequestTimeoutMs;

    @Value("${nevermiss.service.token:}")
    private String serviceToken;

    @Override
    public List<AiExtractedItemResultDTO> analyzeGroupMessages(AiBatchRequestDTO request) {
        String jsonPayload = JSONUtil.toJsonStr(request);
        String responseStr = postJson(analyzeGroupMessagesUrl, jsonPayload);
        return parseGroupResponse(responseStr);
    }

    @Override
    public String generateDailySummary(DailySummaryGenerateRequestDTO request) {
        String jsonPayload = JSONUtil.toJsonStr(request);
        String responseStr = postJson(dailySummaryUrl, jsonPayload);
        return parseSummaryResponse(responseStr);
    }

    @Override
    public AssistantChatResponseVO chatAssistant(AssistantChatRequestDTO request, Long accountId, List<Long> groupIds) {
        JSONObject payload = new JSONObject();
        payload.set("accountId", accountId);
        payload.set("groupIds", groupIds);
        payload.set("conversationId", request.getConversationId());
        // 用户选定的参考文件（可多份）：随作用域下发，模型无法指定（见文档生成 Spec 5.2）
        if (request.getReferenceFileIds() != null && !request.getReferenceFileIds().isEmpty()) {
            payload.set("referenceFileIds", request.getReferenceFileIds());
        }
        payload.set("messages", request.getMessages());

        String responseStr = postJson(assistantChatUrl, JSONUtil.toJsonStr(payload));
        return parseAssistantResponse(responseStr);
    }

    private String postJson(String url, String jsonPayload) {
        HttpRequest httpRequest = HttpRequest.post(url)
                .header("Content-Type", "application/json; charset=utf-8")
                .body(jsonPayload)
                .timeout(aiRequestTimeoutMs);
        String token = serviceToken == null ? "" : serviceToken.trim();
        if (!token.isEmpty()) {
            httpRequest.header(ServiceTokenFilter.HEADER, token);
        }
        try (HttpResponse response = httpRequest.execute()) {
            if (response.getStatus() == 401 || response.getStatus() == 403) {
                throw new IllegalStateException("AI 服务鉴权失败: HTTP " + response.getStatus());
            }
            return response.body();
        }
    }

    /**
     * 剥洋葱式助理响应解析：校验统一信封并映射事件流。
     */
    public AssistantChatResponseVO parseAssistantResponse(String responseStr) {
        if (responseStr == null || responseStr.isBlank()) {
            throw new IllegalStateException("AI 助理响应为空");
        }
        JSONObject responseObj = JSONUtil.parseObj(responseStr);
        Integer code = responseObj.getInt("code");
        if (code == null || code != 200) {
            String msg = responseObj.getStr("msg");
            if (msg == null || msg.isBlank()) {
                msg = responseObj.getStr("message");
            }
            throw new IllegalStateException("AI 助理生成失败: " + (msg != null ? msg : "未知错误"));
        }
        if (!responseObj.containsKey("data")) {
            throw new IllegalStateException("AI 助理响应缺失 data 节点");
        }

        JSONObject data = responseObj.getJSONObject("data");
        AssistantChatResponseVO vo = new AssistantChatResponseVO();
        // Always expose non-null collections so the frontend never has to guard.
        vo.setEvents(new ArrayList<>());
        vo.setCitations(new ArrayList<>());
        if (data == null) {
            return vo;
        }

        vo.setModel(data.getStr("model"));
        vo.setTurns(data.getInt("turns"));

        JSONArray events = data.getJSONArray("events");
        List<AssistantEventVO> eventList = new ArrayList<>();
        if (events != null) {
            for (Object item : events) {
                if (!(item instanceof JSONObject eventObj)) {
                    continue;
                }
                AssistantEventVO event = new AssistantEventVO();
                String eventType = eventObj.getStr("type");
                event.setType(eventType);
                if ("document_proposal".equals(eventType)) {
                    event.setAction(eventObj.getStr("action"));
                    event.setReferenceFileId(eventObj.getStr("referenceFileId"));
                    event.setOutputKind(eventObj.getStr("outputKind"));
                    event.setFileName(eventObj.getStr("fileName"));
                    event.setTargetFormat(eventObj.getStr("targetFormat"));
                    JSONObject docContent = eventObj.getJSONObject("content");
                    if (docContent != null) {
                        event.setContent(docContent);
                    }
                    JSONObject createContent = eventObj.getJSONObject("createContent");
                    if (createContent != null) {
                        event.setCreateContent(createContent);
                    }
                } else {
                    event.setContent(eventObj.getStr("content"));
                    event.setDurationMs(eventObj.getInt("durationMs"));
                    event.setTool(eventObj.getStr("tool"));
                    event.setLabel(eventObj.getStr("label"));
                    event.setStatus(eventObj.getStr("status"));
                    event.setSummary(eventObj.getStr("summary"));
                    event.setText(eventObj.getStr("text"));
                }
                eventList.add(event);
            }
        }
        vo.setEvents(eventList);

        JSONArray citations = data.getJSONArray("citations");
        List<AssistantCitationVO> citationList = new ArrayList<>();
        if (citations != null) {
            for (Object item : citations) {
                if (!(item instanceof JSONObject citationObj)) {
                    continue;
                }
                AssistantCitationVO citation = new AssistantCitationVO();
                citation.setType(citationObj.getStr("type"));
                citation.setId(citationObj.getStr("id"));
                citation.setTitle(citationObj.getStr("title"));
                citation.setSource(citationObj.getStr("source"));
                citationList.add(citation);
            }
        }
        vo.setCitations(citationList);

        return vo;
    }

    /**
     * 剥洋葱式群聊抽取响应解析，拦截“毒药消息”。
     */
    public List<AiExtractedItemResultDTO> parseGroupResponse(String responseStr) {
        JSONObject responseObj = JSONUtil.parseObj(responseStr);
        Integer code = responseObj.getInt("code");
        if (code == null || code != 200) {
            throw new IllegalStateException("AI response did not indicate success");
        }
        if (!responseObj.containsKey("data")) {
            throw new IllegalStateException("AI response is missing data");
        }

        Object dataValue = responseObj.get("data");
        if (!(dataValue instanceof JSONArray dataArray)) {
            throw new IllegalStateException("AI response data is not an array");
        }
        if (dataArray.isEmpty()) {
            return new ArrayList<>();
        }

        List<AiExtractedItemResultDTO> items = JSONUtil.toList(dataArray, AiExtractedItemResultDTO.class);
        for (AiExtractedItemResultDTO item : items) {
            if (item == null) {
                throw new IllegalStateException("AI response contains a null item");
            }
            if (item.getOwners() == null) {
                item.setOwners(Collections.emptyList());
            }
            if (item.getSourceMsgIds() == null) {
                item.setSourceMsgIds(Collections.emptyList());
            }
            if (item.getFileCount() == null) {
                item.setFileCount(0);
            }
        }
        return items;
    }

    /**
     * 剥洋葱式每日总结响应解析，防范非结构化与毒药报文。
     */
    public String parseSummaryResponse(String responseStr) {
        if (responseStr == null || responseStr.isBlank()) {
            throw new IllegalStateException("AI 每日总结响应为空");
        }
        JSONObject responseObj = JSONUtil.parseObj(responseStr);
        Integer code = responseObj.getInt("code");
        if (code == null || code != 200) {
            String msg = responseObj.getStr("msg");
            if (msg == null || msg.isBlank()) {
                msg = responseObj.getStr("message");
            }
            throw new IllegalStateException("AI 每日总结生成失败: " + (msg != null ? msg : "未知错误"));
        }

        if (!responseObj.containsKey("data")) {
            throw new IllegalStateException("AI 每日总结响应缺失 data 节点");
        }

        JSONObject dataObj = responseObj.getJSONObject("data");
        if (dataObj == null) {
            return "";
        }
        DailySummaryGenerateResponseDTO responseDTO = dataObj.toBean(DailySummaryGenerateResponseDTO.class);
        return responseDTO != null && responseDTO.getSummaryText() != null ? responseDTO.getSummaryText() : "";
    }
}
