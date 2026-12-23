package com.nevermiss.service.impl;

import com.nevermiss.model.dto.MarkdownSummaryGenerateDTO;
import com.nevermiss.model.entity.MarkdownFile;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.RawMessageMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.vo.MarkdownSummaryVO;
import com.nevermiss.common.security.ServiceTokenFilter;
import com.nevermiss.service.MarkdownStorageService;
import com.nevermiss.service.MarkdownSummaryService;
import cn.hutool.http.HttpRequest;
import cn.hutool.http.HttpResponse;
import cn.hutool.json.JSONObject;
import cn.hutool.json.JSONUtil;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.stream.Collectors;

@Service
public class MarkdownSummaryServiceImpl implements MarkdownSummaryService {

    private static final DateTimeFormatter TIME_FORMATTER = DateTimeFormatter.ofPattern("HH:mm");

    @Value("${ai.service.markdown-summary-url:http://127.0.0.1:8000/api/summarize}")
    private String summaryApiUrl;

    @Value("${nevermiss.service.token:}")
    private String serviceToken;

    @Autowired
    private MarkdownStorageService markdownStorageService;

    @Autowired
    private RawMessageMapper rawMessageMapper;

    @Autowired
    private SysGroupMapper sysGroupMapper;

    @Override
    public MarkdownSummaryVO generateDailySummary(MarkdownSummaryGenerateDTO request) {
        LocalDate summaryDate = request.getSummaryDate() == null ? LocalDate.now() : request.getSummaryDate();
        LocalDateTime start = summaryDate.atStartOfDay();
        LocalDateTime end = summaryDate.plusDays(1).atStartOfDay().minusNanos(1);

        List<RawMessage> rawMessages = rawMessageMapper.selectByGroupIdAndTimeRange(request.getGroupId(), start, end);
        MarkdownFile summary = buildDailySummaryMarkdown(
                request.getTenantId(),
                request.getGroupId(),
                summaryDate,
                rawMessages
        );
        Long summaryId = markdownStorageService.upsertDailySummary(summary, summaryDate);
        MarkdownFile persisted = markdownStorageService.getMarkdownFileById(summaryId);
        return toSummaryVO(persisted == null ? summary : persisted, summaryDate);
    }

    @Override
    public MarkdownSummaryVO getDailySummary(String tenantId, Long groupId, LocalDate summaryDate) {
        LocalDate targetDate = summaryDate == null ? LocalDate.now() : summaryDate;
        MarkdownFile summary = markdownStorageService.getDailySummary(tenantId, groupId, targetDate);
        if (summary == null) {
            return null;
        }
        return toSummaryVO(summary, targetDate);
    }

    @Override
    public List<MarkdownSummaryVO> listDailySummariesByGroupIds(List<Long> groupIds, LocalDate summaryDate) {
        LocalDate targetDate = summaryDate == null ? LocalDate.now() : summaryDate;
        List<MarkdownFile> summaries = markdownStorageService.listDailySummaries(groupIds, targetDate);

        List<MarkdownSummaryVO> result = new ArrayList<>();
        for (MarkdownFile summary : summaries) {
            result.add(toSummaryVO(summary, targetDate));
        }
        result.sort(Comparator.comparing(MarkdownSummaryVO::getUpdatedAt, Comparator.nullsLast(Comparator.reverseOrder())));
        return result;
    }

    private MarkdownSummaryVO toSummaryVO(MarkdownFile summary, LocalDate summaryDate) {
        MarkdownSummaryVO vo = new MarkdownSummaryVO();
        vo.setId(summary.getId());
        vo.setTenantId(summary.getTenantId());
        vo.setGroupId(summary.getGroupId());
        vo.setSummaryDate(summaryDate);
        vo.setContent(summary.getContent());
        vo.setSourceMessageIds(summary.getSourceMessageIds());
        vo.setUpdatedAt(summary.getUpdatedAt());

        SysGroup group = sysGroupMapper.selectById(summary.getGroupId());
        if (group != null) {
            vo.setGroupName(group.getName());
            vo.setPlatformType(group.getPlatformTypeDesc());
        }
        return vo;
    }

    private MarkdownFile buildDailySummaryMarkdown(String tenantId,
                                                   Long groupId,
                                                   LocalDate summaryDate,
                                                   List<RawMessage> rawMessages) {
        SysGroup group = sysGroupMapper.selectById(groupId);
        String markdownContent = callSummaryModel(group, summaryDate, rawMessages);

        MarkdownFile summary = new MarkdownFile();
        summary.setTenantId(tenantId);
        summary.setGroupId(groupId);
        summary.setFileName("daily-summary-" + groupId + "-" + summaryDate);
        summary.setFilePath("/markdown/daily/" + groupId + "/" + summaryDate);
        summary.setFileExtension(".md");
        summary.setContent(markdownContent);
        summary.setIsTemplate(false);
        summary.setTemplateType("daily_summary");
        summary.setDescription("Daily group summary");
        summary.setSourceMessageIds(rawMessages.stream()
                .map(message -> String.valueOf(message.getId()))
                .collect(Collectors.joining(",")));
        summary.setCreatedAt(LocalDateTime.now());
        summary.setUpdatedAt(LocalDateTime.now());
        return summary;
    }

    private String callSummaryModel(SysGroup group, LocalDate summaryDate, List<RawMessage> rawMessages) {
        JSONObject request = new JSONObject();
        request.set("summary_date", summaryDate.toString());
        request.set("group_name", group == null ? "" : group.getName());
        request.set("platform_type", group == null ? null : group.getPlatformType());
        request.set("messages", rawMessages.stream().map(this::toMessagePayload).collect(Collectors.toList()));

        try {
            HttpRequest httpRequest = HttpRequest.post(summaryApiUrl)
                    .header("Content-Type", "application/json; charset=utf-8")
                    .body(JSONUtil.toJsonStr(request))
                    .timeout(30000);
            String token = serviceToken == null ? "" : serviceToken.trim();
            if (!token.isEmpty()) {
                httpRequest.header(ServiceTokenFilter.HEADER, token);
            }
            try (HttpResponse response = httpRequest.execute()) {
                if (response.isOk()) {
                    String parsed = parseMarkdownSummaryResponse(response.body());
                    if (parsed != null && !parsed.isBlank()) {
                        return parsed;
                    }
                }
            }
        } catch (Exception ignored) {
            // Fall back to a local markdown summary if the model endpoint is unavailable.
        }

        return buildFallbackMarkdown(group, summaryDate, rawMessages);
    }

    public String parseMarkdownSummaryResponse(String responseStr) {
        if (responseStr == null || responseStr.isBlank()) {
            return null;
        }
        JSONObject response = JSONUtil.parseObj(responseStr);
        Integer code = response.getInt("code");
        if (code == null || code != 200) {
            return null;
        }
        String content = response.getStr("data");
        if (content == null || content.isBlank()) {
            return null;
        }
        return content;
    }

    private JSONObject toMessagePayload(RawMessage rawMessage) {
        JSONObject item = new JSONObject();
        item.set("message_id", rawMessage.getMessageId());
        item.set("sender_open_id", rawMessage.getSenderOpenId());
        item.set("message_type", rawMessage.getMessageType());
        item.set("text", rawMessage.getText());
        item.set("created_at", rawMessage.getCreatedAt() == null ? null : rawMessage.getCreatedAt().toString());
        return item;
    }

    private String buildFallbackMarkdown(SysGroup group, LocalDate summaryDate, List<RawMessage> rawMessages) {
        StringBuilder builder = new StringBuilder();
        builder.append("# Daily Summary ").append(summaryDate).append("\n\n");
        builder.append("- Group: ").append(group == null ? "Unknown" : group.getName()).append('\n');
        builder.append("- Platform: ").append(group == null ? "Unknown" : group.getPlatformTypeDesc()).append('\n');
        builder.append("- Message count: ").append(rawMessages.size()).append("\n\n");

        if (rawMessages.isEmpty()) {
            builder.append("## Summary\n\nNo collected messages for this day.\n");
            return builder.toString();
        }

        builder.append("## Message Digest\n\n");
        for (RawMessage rawMessage : rawMessages) {
            builder.append("- ")
                    .append(formatCreatedAt(rawMessage.getCreatedAt()))
                    .append(" | ")
                    .append(rawMessage.getSenderOpenId())
                    .append(": ")
                    .append(rawMessage.getText() == null || rawMessage.getText().isBlank() ? "[non-text message]" : rawMessage.getText())
                    .append('\n');
        }
        return builder.toString();
    }

    private String formatCreatedAt(LocalDateTime createdAt) {
        if (createdAt == null) {
            return "--:--";
        }
        return createdAt.format(TIME_FORMATTER);
    }
}
