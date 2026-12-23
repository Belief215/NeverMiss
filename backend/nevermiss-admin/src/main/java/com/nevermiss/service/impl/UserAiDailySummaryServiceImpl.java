package com.nevermiss.service.impl;

import cn.hutool.crypto.digest.DigestUtil;
import com.nevermiss.model.dto.DailySummaryGenerateRequestDTO;
import com.nevermiss.model.dto.DailySummaryItemDTO;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.UserAiDailySummary;
import com.nevermiss.model.mapper.AiBatchMapper;
import com.nevermiss.model.mapper.UserAiDailySummaryMapper;
import com.nevermiss.model.vo.UserAiDailySummaryVO;
import com.nevermiss.service.AiHttpClientService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.UserAiDailySummaryService;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.stream.Collectors;

@Service
@RequiredArgsConstructor
public class UserAiDailySummaryServiceImpl implements UserAiDailySummaryService {

    private static final DateTimeFormatter DATE_TIME_FORMATTER = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
    private static final String NO_SUMMARY_TEXT = "今日暂无可总结事项。";
    private static final String BATCH_TYPE_DAILY_SUMMARY = "DAILY_SUMMARY";
    private static final String BATCH_STATUS_CLAIMED = "CLAIMED";
    private static final String BATCH_STATUS_COMMITTED = "COMMITTED";
    private static final String BATCH_STATUS_FAILED = "FAILED";
    private static final long DAILY_SUMMARY_GROUP_ID = 0L;

    /**
     * 本地请求指纹缓存：accountId|summaryDate|requestHash -> summaryText。
     * 仅用于并发防穿透与快速短路；最终幂等以 user_ai_daily_summary 持久化的 request_hash 为准。
     */
    private final Map<String, String> dailySummaryFingerprints = new ConcurrentHashMap<>();

    private final UserAiDailySummaryMapper userAiDailySummaryMapper;
    private final GroupService groupService;
    private final AiHttpClientService aiHttpClientService;
    private final AiBatchMapper aiBatchMapper;

    @Override
    public UserAiDailySummaryVO getCurrentSummary(Long accountId, LocalDate today) {
        // 按 (user_id, summary_date) 精确取"当天"摘要：历史页启用后每用户可保留多天，
        // 原先的 selectByUserId（LIMIT 1 无排序）会返回不确定的行（见 Spec 7.3）。
        UserAiDailySummary summary = userAiDailySummaryMapper.selectByUserAndDate(accountId, today);
        if (summary == null) {
            UserAiDailySummaryVO vo = new UserAiDailySummaryVO();
            vo.setSummaryDate(today);
            vo.setStatus(STATUS_NOT_GENERATED);
            vo.setStatusText(toStatusText(STATUS_NOT_GENERATED));
            vo.setToday(false);
            return vo;
        }
        return toVO(summary, today);
    }

    @Override
    public List<UserAiDailySummaryVO> listSummariesBetween(Long accountId, LocalDate from, LocalDate to) {
        if (accountId == null || from == null || to == null || from.isAfter(to)) {
            return List.of();
        }
        // 注意：不能复用 toVO()——它服务于首页"当天摘要"语义，对非当天记录会
        // 主动清空 summaryText / status / generatedAt。历史页需要的正是这些字段，
        // 故此处按原始记录完整映射。
        return userAiDailySummaryMapper.selectRangeByUser(accountId, from, to).stream()
                .map(this::toHistoryVO)
                .collect(Collectors.toList());
    }

    /** 历史页专用映射：完整保留摘要内容，不做"是否当天"的裁剪。 */
    private UserAiDailySummaryVO toHistoryVO(UserAiDailySummary summary) {
        UserAiDailySummaryVO vo = new UserAiDailySummaryVO();
        vo.setId(summary.getId());
        vo.setSummaryDate(summary.getSummaryDate());
        vo.setSummaryText(summary.getSummaryText());
        vo.setStatus(summary.getStatus());
        vo.setStatusText(toStatusText(summary.getStatus()));
        vo.setErrorMessage(summary.getErrorMessage());
        vo.setGeneratedAt(summary.getGeneratedAt());
        vo.setToday(false);
        return vo;
    }

    @Override
    public UserAiDailySummaryVO generateDailySummary(Long accountId, List<Long> groupIds, LocalDate summaryDate) {
        List<ExtractedItem> sourceItems = groupService.queryDailySummarySourceItems(groupIds);
        String tenantId = resolveSummaryTenantId(accountId, sourceItems);
        String batchId = null;
        String requestHash = null;
        if (tenantId != null) {
            markGenerating(tenantId, accountId, summaryDate);
        }

        try {
            if (sourceItems.isEmpty()) {
                if (tenantId == null) {
                    return transientGeneratedSummary(summaryDate, NO_SUMMARY_TEXT);
                }
                saveGenerated(tenantId, accountId, summaryDate, null, null, NO_SUMMARY_TEXT);
                return getCurrentSummary(accountId, summaryDate);
            }

            DailySummaryGenerateRequestDTO requestDTO = new DailySummaryGenerateRequestDTO();
            requestDTO.setSummaryDate(summaryDate.toString());
            requestDTO.setItems(sourceItems.stream()
                    .map(this::toDailySummaryItemDTO)
                    .collect(Collectors.toList()));

            requestHash = fingerprint(accountId, summaryDate, requestDTO);

            // DB-level idempotency: if today already has a generated summary for same request hash, reuse it.
            UserAiDailySummary existing = userAiDailySummaryMapper.selectByUserAndDate(accountId, summaryDate);
            if (existing != null
                    && existing.getStatus() != null
                    && existing.getStatus() == STATUS_GENERATED
                    && requestHash.equals(existing.getRequestHash())) {
                return toVO(existing, summaryDate);
            }

            String cacheKey = cacheKey(accountId, summaryDate, requestHash);
            String cached = dailySummaryFingerprints.get(cacheKey);
            if (cached != null && !cached.isBlank()) {
                saveGenerated(tenantId, accountId, summaryDate, null, requestHash, cached);
                return getCurrentSummary(accountId, summaryDate);
            }

            batchId = createDailySummaryLedger(tenantId, requestHash);
            markGenerating(tenantId, accountId, summaryDate, batchId, requestHash);

            String summaryText = aiHttpClientService.generateDailySummary(requestDTO);
            completeDailySummaryLedger(batchId, summaryText);
            dailySummaryFingerprints.put(cacheKey, summaryText);
            saveGenerated(tenantId, accountId, summaryDate, batchId, requestHash, summaryText);
            return getCurrentSummary(accountId, summaryDate);
        } catch (Exception e) {
            if (tenantId != null) {
                failDailySummaryLedger(batchId, e.getMessage());
                saveFailed(tenantId, accountId, summaryDate, batchId, requestHash, e.getMessage());
            }
            if (e instanceof RuntimeException runtimeException) {
                throw runtimeException;
            }
            throw new IllegalStateException(e);
        }
    }

    private String createDailySummaryLedger(String tenantId, String requestHash) {
        if (tenantId == null || tenantId.isBlank()) {
            return null;
        }
        LocalDateTime now = LocalDateTime.now();
        AiBatch batch = new AiBatch();
        String batchId = "DS-" + UUID.randomUUID();
        batch.setBatchId(batchId);
        batch.setTenantId(tenantId);
        batch.setGroupId(DAILY_SUMMARY_GROUP_ID);
        batch.setBatchType(BATCH_TYPE_DAILY_SUMMARY);
        batch.setStatus(BATCH_STATUS_CLAIMED);
        batch.setAttempt(1);
        batch.setLeaseOwner("daily-summary:" + batchId);
        batch.setLeaseUntil(now.plusSeconds(300));
        batch.setRequestHash(requestHash);
        batch.setCreatedAt(now);
        batch.setUpdatedAt(now);
        aiBatchMapper.insert(batch);
        return batchId;
    }

    private void completeDailySummaryLedger(String batchId, String summaryText) {
        if (batchId == null || batchId.isBlank()) {
            return;
        }
        AiBatch batch = aiBatchMapper.selectByBatchId(batchId);
        if (batch == null) {
            return;
        }
        String responseHash = DigestUtil.sha256Hex(summaryText == null ? "" : summaryText);
        aiBatchMapper.updateResponseHash(batchId, responseHash);
        aiBatchMapper.updateStatus(batchId, BATCH_STATUS_COMMITTED, null);
    }

    private void failDailySummaryLedger(String batchId, String errorMessage) {
        if (batchId == null || batchId.isBlank()) {
            return;
        }
        AiBatch batch = aiBatchMapper.selectByBatchId(batchId);
        if (batch == null) {
            return;
        }
        aiBatchMapper.updateFailure(batchId, BATCH_STATUS_FAILED, "DAILY_SUMMARY_FAILED", errorMessage);
    }

    private String resolveSummaryTenantId(Long accountId, List<ExtractedItem> sourceItems) {
        if (sourceItems != null) {
            for (ExtractedItem item : sourceItems) {
                if (item.getTenantId() != null && !item.getTenantId().isBlank()) {
                    return item.getTenantId();
                }
            }
        }
        // 仅用于推断既有租户：取最近一条即可，与"今天"无关。
        UserAiDailySummary existing = userAiDailySummaryMapper.selectLatestByUserId(accountId);
        if (existing == null || existing.getTenantId() == null || existing.getTenantId().isBlank()) {
            return null;
        }
        return existing.getTenantId();
    }

    private UserAiDailySummaryVO transientGeneratedSummary(LocalDate summaryDate, String summaryText) {
        UserAiDailySummaryVO vo = new UserAiDailySummaryVO();
        vo.setSummaryDate(summaryDate);
        vo.setSummaryText(summaryText);
        vo.setStatus(STATUS_GENERATED);
        vo.setStatusText(toStatusText(STATUS_GENERATED));
        vo.setToday(true);
        vo.setGeneratedAt(LocalDateTime.now());
        return vo;
    }

    @Override
    public void markGenerating(String tenantId, Long userId, LocalDate summaryDate) {
        markGenerating(tenantId, userId, summaryDate, null, null);
    }

    private void markGenerating(String tenantId, Long userId, LocalDate summaryDate, String batchId, String requestHash) {
        upsert(tenantId, userId, summaryDate, batchId, requestHash, null, STATUS_GENERATING, null, null);
    }

    @Override
    public void saveGenerated(String tenantId, Long userId, LocalDate summaryDate, String summaryText) {
        saveGenerated(tenantId, userId, summaryDate, null, null, summaryText);
    }

    private void saveGenerated(String tenantId, Long userId, LocalDate summaryDate, String batchId, String requestHash, String summaryText) {
        upsert(tenantId, userId, summaryDate, batchId, requestHash, summaryText, STATUS_GENERATED, null, LocalDateTime.now());
    }

    @Override
    public void saveFailed(String tenantId, Long userId, LocalDate summaryDate, String errorMessage) {
        saveFailed(tenantId, userId, summaryDate, null, null, errorMessage);
    }

    private void saveFailed(String tenantId, Long userId, LocalDate summaryDate, String batchId, String requestHash, String errorMessage) {
        upsert(tenantId, userId, summaryDate, batchId, requestHash, null, STATUS_FAILED, errorMessage, null);
    }

    private void upsert(String tenantId,
                        Long userId,
                        LocalDate summaryDate,
                        String batchId,
                        String requestHash,
                        String summaryText,
                        Integer status,
                        String errorMessage,
                        LocalDateTime generatedAt) {
        // 按 (user_id, summary_date) 更新：每用户可保留多天记录，按 user_id 更新会覆盖历史摘要。
        int updated = userAiDailySummaryMapper.updateByUserAndDate(
                tenantId,
                userId,
                summaryDate,
                batchId,
                requestHash,
                summaryText,
                status,
                errorMessage,
                generatedAt
        );
        if (updated > 0) {
            return;
        }

        UserAiDailySummary summary = new UserAiDailySummary();
        summary.setTenantId(tenantId);
        summary.setUserId(userId);
        summary.setSummaryDate(summaryDate);
        summary.setBatchId(batchId);
        summary.setRequestHash(requestHash);
        summary.setSummaryText(summaryText);
        summary.setStatus(status);
        summary.setErrorMessage(errorMessage);
        summary.setGeneratedAt(generatedAt);
        userAiDailySummaryMapper.insert(summary);
    }

    private UserAiDailySummaryVO toVO(UserAiDailySummary summary, LocalDate today) {
        boolean isToday = today != null && today.equals(summary.getSummaryDate());

        UserAiDailySummaryVO vo = new UserAiDailySummaryVO();
        vo.setId(summary.getId());
        vo.setSummaryDate(summary.getSummaryDate());
        vo.setSummaryText(isToday ? summary.getSummaryText() : null);
        vo.setStatus(isToday ? summary.getStatus() : STATUS_NOT_GENERATED);
        vo.setStatusText(toStatusText(vo.getStatus()));
        vo.setErrorMessage(isToday ? summary.getErrorMessage() : null);
        vo.setToday(isToday);
        vo.setGeneratedAt(isToday ? summary.getGeneratedAt() : null);
        return vo;
    }

    private DailySummaryItemDTO toDailySummaryItemDTO(ExtractedItem item) {
        DailySummaryItemDTO dto = new DailySummaryItemDTO();
        dto.setId(item.getId());
        dto.setGroupId(item.getGroupId());
        dto.setItemType(item.getItemType());
        dto.setTitle(item.getTitle());
        dto.setContent(item.getContent());
        dto.setPriority(item.getPriority());
        dto.setDueTime(item.getDueTime() == null ? null : item.getDueTime().format(DATE_TIME_FORMATTER));
        dto.setOwners(item.getOwners());
        dto.setStatus(item.getStatus());
        dto.setTag(item.getTag());
        dto.setFileCount(item.getFileCount());
        dto.setImportancePercentage(item.getImportancePercentage());
        dto.setCreatedAt(item.getCreatedAt() == null ? null : item.getCreatedAt().format(DATE_TIME_FORMATTER));

        if (item.getGroupId() != null) {
            var group = groupService.getGroupById(item.getGroupId());
            if (group != null) {
                dto.setGroupName(group.getName());
            }
        }
        return dto;
    }

    private String fingerprint(Long accountId, LocalDate summaryDate, DailySummaryGenerateRequestDTO requestDTO) {
        String payload = accountId + "|" + summaryDate + "|" + (requestDTO == null ? "" : requestDTO.toString());
        return DigestUtil.sha256Hex(payload);
    }

    private String cacheKey(Long accountId, LocalDate summaryDate, String requestHash) {
        return accountId + "|" + summaryDate + "|" + requestHash;
    }

    private String toStatusText(Integer status) {
        if (STATUS_GENERATING == status) {
            return "生成中";
        }
        if (STATUS_GENERATED == status) {
            return "已生成";
        }
        if (STATUS_FAILED == status) {
            return "生成失败";
        }
        return "未生成";
    }
}
