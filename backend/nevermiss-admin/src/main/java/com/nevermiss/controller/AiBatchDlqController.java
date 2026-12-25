package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.model.dto.AiBatchDiscardRequest;
import com.nevermiss.model.dto.AiBatchRetryRequest;
import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.service.AiBatchService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@Tag(name = "AI Agent死信运维管理")
@RestController
@RequestMapping("/api/admin/ai/dlq")
public class AiBatchDlqController {

    private static final int MAX_PAGE_SIZE = 100;

    @Autowired
    private AiBatchService aiBatchService;

    @Operation(summary = "分页查询死信批次列表")
    @GetMapping("/batches")
    public Result<List<AiBatch>> listDeadLetters(
            @RequestParam(defaultValue = "1") int page,
            @RequestParam(defaultValue = "20") int size) {
        int safePage = Math.max(1, page);
        int safeSize = Math.max(1, Math.min(size, MAX_PAGE_SIZE));
        List<AiBatch> list = aiBatchService.listDeadLetters(safePage, safeSize);
        return Result.success(list);
    }

    @Operation(summary = "重试死信批次并放回队列")
    @PostMapping("/retry")
    public Result<Void> retryDeadLetter(@RequestBody AiBatchRetryRequest request) {
        if (request == null || request.getBatchId() == null || request.getBatchId().isBlank()) {
            return Result.error(400, "batchId is required");
        }
        boolean reset = request.getResetAttempts() != null ? request.getResetAttempts() : true;
        aiBatchService.retryDeadLetter(request.getBatchId(), reset);
        return Result.success(null);
    }

    @Operation(summary = "手动废弃死信批次")
    @PostMapping("/discard")
    public Result<Void> discardDeadLetter(@RequestBody AiBatchDiscardRequest request) {
        if (request == null || request.getBatchId() == null || request.getBatchId().isBlank()) {
            return Result.error(400, "batchId is required");
        }
        aiBatchService.discardDeadLetter(request.getBatchId());
        return Result.success(null);
    }
}
