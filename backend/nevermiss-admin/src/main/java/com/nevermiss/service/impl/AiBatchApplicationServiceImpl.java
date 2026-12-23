package com.nevermiss.service.impl;

import cn.hutool.json.JSONUtil;
import org.apache.commons.codec.digest.DigestUtils;
import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.AiBatchOperation;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.mapper.AiBatchMapper;
import com.nevermiss.model.mapper.AiBatchOperationMapper;
import com.nevermiss.service.AiBatchApplicationService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.SysFileService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.Collections;
import java.util.List;
import java.util.Objects;
import java.util.Set;

@Service
public class AiBatchApplicationServiceImpl implements AiBatchApplicationService {

    private static final String STATUS_COMMITTED = "COMMITTED";
    private static final String STATUS_ACKED = "ACKED";
    private static final String STATUS_APPLYING = "APPLYING";
    private static final String STATUS_PENDING = "PENDING";
    private static final String STATUS_APPLIED = "APPLIED";
    private static final Set<String> APPLYABLE_STATUSES = Set.of(
            "CLAIMED", "CONTEXT_READY", "INFER_REQUESTED", STATUS_APPLYING
    );

    @Autowired
    private AiBatchMapper aiBatchMapper;
    @Autowired
    private AiBatchOperationMapper aiBatchOperationMapper;
    @Autowired
    private GroupService groupService;
    @Autowired
    private SysFileService sysFileService;

    @Override
    @Transactional
    public void apply(String batchId,
                      AiBatchRequestDTO request,
                      List<AiExtractedItemResultDTO> results,
                      List<RawMessage> originalMessages) {
        if (request == null || originalMessages == null || originalMessages.isEmpty()) {
            throw new IllegalArgumentException("AI batch application requires a request and messages");
        }

        if (batchId == null || batchId.isBlank()) {
            applyWithoutLedger(request, results, originalMessages);
            return;
        }

        AiBatch batch = aiBatchMapper.selectByBatchId(batchId);
        if (batch == null) {
            throw new IllegalStateException("AI batch ledger record was not found");
        }
        if (STATUS_COMMITTED.equals(batch.getStatus()) || STATUS_ACKED.equals(batch.getStatus())) {
            return;
        }
        if (!APPLYABLE_STATUSES.contains(batch.getStatus())) {
            throw new IllegalStateException("AI batch is not applicable in its current state");
        }
        if (!Objects.equals(batch.getGroupId(), request.getGroupId())
                || !Objects.equals(batch.getTenantId(), request.getTenantId())) {
            throw new IllegalStateException("AI batch request does not match the ledger context");
        }

        List<AiExtractedItemResultDTO> safeResults = results == null ? Collections.emptyList() : results;
        String responseJson = JSONUtil.toJsonStr(safeResults);
        String responseHash = DigestUtils.sha256Hex(responseJson);
        if (batch.getResponseHash() != null && !batch.getResponseHash().equals(responseHash)) {
            throw new IllegalStateException("AI batch response does not match the recorded response");
        }

        List<AiBatchOperation> existingOperations = aiBatchOperationMapper.selectByBatchId(batchId);
        if (existingOperations != null && !existingOperations.isEmpty()) {
            if (!isCompletedReplay(existingOperations, safeResults)) {
                throw new IllegalStateException("AI batch contains incomplete or conflicting operations");
            }
            groupService.updateProcessedStatus(originalMessages, 2);
            aiBatchMapper.updateStatus(batchId, STATUS_COMMITTED, null);
            return;
        }

        if (aiBatchMapper.updateStatus(batchId, STATUS_APPLYING, batch.getLeaseUntil()) != 1) {
            throw new IllegalStateException("AI batch could not enter applying state");
        }
        aiBatchMapper.updateResponseHash(batchId, responseHash);
        for (int index = 0; index < safeResults.size(); index++) {
            AiExtractedItemResultDTO result = safeResults.get(index);
            AiBatchOperation operation = new AiBatchOperation();
            operation.setBatchId(batchId);
            operation.setOperationIndex(index);
            operation.setAction(result == null || result.getAction() == null ? 0 : result.getAction());
            operation.setTargetId(result == null ? null : result.getTargetId());
            operation.setResultJson(result == null ? null : JSONUtil.toJsonStr(result));
            operation.setStatus(STATUS_PENDING);
            operation.setCreatedAt(LocalDateTime.now());
            operation.setUpdatedAt(LocalDateTime.now());
            aiBatchOperationMapper.insert(operation);
        }

        List<ExtractedItem> affectedItems = groupService.applyAiExtractionResults(
                safeResults,
                request.getGroupId(),
                request.getTenantId()
        );
        if (affectedItems.size() != safeResults.size()) {
            throw new IllegalStateException("AI batch application produced an incomplete result");
        }
        if (!affectedItems.isEmpty()) {
            sysFileService.initializeFilesForExtractedItems(affectedItems, originalMessages);
        }
        for (int index = 0; index < affectedItems.size(); index++) {
            aiBatchOperationMapper.updateApplied(
                    batchId,
                    index,
                    STATUS_APPLIED,
                    affectedItems.get(index).getId()
            );
        }

        groupService.updateProcessedStatus(originalMessages, 2);
        aiBatchMapper.updateStatus(batchId, STATUS_COMMITTED, null);
    }

    private boolean isCompletedReplay(List<AiBatchOperation> operations,
                                      List<AiExtractedItemResultDTO> results) {
        if (operations.size() != results.size()) {
            return false;
        }
        for (int index = 0; index < results.size(); index++) {
            AiBatchOperation operation = operations.get(index);
            AiExtractedItemResultDTO result = results.get(index);
            int action = result == null || result.getAction() == null ? 0 : result.getAction();
            String resultJson = result == null ? null : JSONUtil.toJsonStr(result);
            if (operation == null
                    || !Objects.equals(operation.getOperationIndex(), index)
                    || !Objects.equals(operation.getAction(), action)
                    || !Objects.equals(operation.getTargetId(), result == null ? null : result.getTargetId())
                    || !Objects.equals(operation.getResultJson(), resultJson)
                    || !STATUS_APPLIED.equals(operation.getStatus())
                    || operation.getResultItemId() == null) {
                return false;
            }
        }
        return true;
    }

    private void applyWithoutLedger(AiBatchRequestDTO request,
                                    List<AiExtractedItemResultDTO> results,
                                    List<RawMessage> originalMessages) {
        List<AiExtractedItemResultDTO> safeResults = results == null ? Collections.emptyList() : results;
        List<ExtractedItem> affectedItems = groupService.applyAiExtractionResults(
                safeResults,
                request.getGroupId(),
                request.getTenantId()
        );
        if (!affectedItems.isEmpty()) {
            sysFileService.initializeFilesForExtractedItems(affectedItems, originalMessages);
        }
        groupService.updateProcessedStatus(originalMessages, 2);
    }
}
