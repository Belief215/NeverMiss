package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.model.query.HomeTodayKeyTaskQuery;
import com.nevermiss.model.query.InsightQuery;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.entity.SysGroup;
import com.nevermiss.model.mapper.ExtractedItemMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.model.mapper.SysGroupMapper;
import com.nevermiss.model.vo.InternalToolItemVO;
import com.nevermiss.model.vo.InsightContextMessageVO;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.InternalToolScopeService;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * Read-only service-to-service endpoints used by the assistant runtime tools.
 *
 * Access is guarded by {@code ServiceTokenFilter} on {@code /internal/**}.
 * Every request is still scope-validated against the target account so a valid
 * token can never be used to read another account's data.
 */
@Tag(name = "助理内部只读工具接口")
@Validated
@RestController
@RequestMapping("/internal/assistant")
public class InternalAssistantToolController {

    private static final int DEFAULT_LIMIT = 20;
    private static final int MAX_LIMIT = 50;

    /**
     * Item types the {@code /tasks} tool may return.
     *
     * <p>任务是「要用户去做的事」，日程是它的时间形态，两者对用户同属一类，
     * 因此合并为一个工具返回；洞察（INSIGHT）与文件（FILE）不在其中。
     */
    private static final List<String> TASK_ITEM_TYPES = List.of("TASK", "SCHEDULE");

    /** Item types the {@code /insights} tool may return. */
    private static final List<String> INSIGHT_ITEM_TYPES = List.of("INSIGHT");

    @Autowired
    private GroupService groupService;
    @Autowired
    private InternalToolScopeService internalToolScopeService;
    @Autowired
    private ExtractedItemMapper extractedItemMapper;
    @Autowired
    private SysFileMapper sysFileMapper;
    @Autowired
    private SysGroupMapper sysGroupMapper;
    @Autowired
    private com.nevermiss.model.mapper.GeneratedDocumentMapper generatedDocumentMapper;
    @Autowired
    private com.nevermiss.service.DocumentStructureService documentStructureService;
    @Autowired
    private com.nevermiss.service.MinioStorageService minioStorageService;

    @GetMapping("/tasks")
    public Result<List<InternalToolItemVO>> tasks(
            @RequestParam Long accountId,
            @RequestParam(required = false) List<Long> groupIds,
            @RequestParam(defaultValue = "20") @Min(1) @Max(MAX_LIMIT) int limit) {
        List<Long> scope = internalToolScopeService.validateScope(accountId, groupIds);
        if (scope.isEmpty()) {
            return Result.success(List.of());
        }
        // 只返回任务/日程类条目（不含 INSIGHT/FILE）：此前与 /insights 共用同一条
        // 无类型过滤的查询，导致「查任务」和「查洞察」返回同一集合，答案互相重叠。
        return Result.success(toItemVOs(
                extractedItemMapper.selectForAssistant(scope, TASK_ITEM_TYPES, limit)));
    }

    @GetMapping("/files")
    public Result<List<InternalToolItemVO>> files(
            @RequestParam Long accountId,
            @RequestParam(required = false) List<Long> groupIds,
            @RequestParam(defaultValue = "20") @Min(1) @Max(MAX_LIMIT) int limit) {
        List<Long> scope = internalToolScopeService.validateScope(accountId, groupIds);
        if (scope.isEmpty()) {
            return Result.success(List.of());
        }
        List<InternalToolItemVO> result = new java.util.ArrayList<>();

        // 来源一：群聊收到的文件
        for (SysFile file : sysFileMapper.selectForAssistant(scope, limit)) {
            InternalToolItemVO vo = new InternalToolItemVO();
            vo.setId(file.getId());
            vo.setItemType("FILE");
            vo.setTitle(file.getFileName());
            vo.setFileName(file.getFileName());
            vo.setGroupId(file.getGroupId());
            vo.setGroupName(groupName(file.getGroupId()));
            vo.setCreatedAt(file.getCreatedAt() == null ? null : file.getCreatedAt().toString());
            vo.setSource("GROUP");
            result.add(vo);
        }

        // 来源二：助理生成的文档。
        // 生成物存于 generated_document（见 Assistant_Document_Generation.md 第 8 节），
        // 与 sys_file 分表；若不在此合并，助理将无法回答"我刚生成的文件在哪"。
        // 用 source 显式区分，避免生成物被当成"群聊收到的文件"。
        com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper<com.nevermiss.model.entity.GeneratedDocument> genQuery =
                new com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper<>();
        genQuery.eq(com.nevermiss.model.entity.GeneratedDocument::getAccountId, accountId)
                .orderByDesc(com.nevermiss.model.entity.GeneratedDocument::getCreatedAt)
                .last("LIMIT " + limit);
        for (com.nevermiss.model.entity.GeneratedDocument doc : generatedDocumentMapper.selectList(genQuery)) {
            InternalToolItemVO vo = new InternalToolItemVO();
            vo.setId(doc.getId());
            vo.setItemType("FILE");
            vo.setTitle(doc.getFileName());
            vo.setFileName(doc.getFileName());
            vo.setGroupId(doc.getGroupId());
            vo.setGroupName(doc.getGroupId() == null ? null : groupName(doc.getGroupId()));
            vo.setCreatedAt(doc.getCreatedAt() == null ? null : doc.getCreatedAt().toString());
            vo.setSource("GENERATED");
            result.add(vo);
        }

        return Result.success(result);
    }

    @GetMapping("/insights")
    public Result<List<InternalToolItemVO>> insights(
            @RequestParam Long accountId,
            @RequestParam(required = false) List<Long> groupIds,
            @RequestParam(defaultValue = "20") @Min(1) @Max(MAX_LIMIT) int limit) {
        List<Long> scope = internalToolScopeService.validateScope(accountId, groupIds);
        if (scope.isEmpty()) {
            return Result.success(List.of());
        }
        // 只返回洞察类条目（不含 TASK/SCHEDULE/FILE），与 /tasks 彻底分开。
        List<ExtractedItem> items = extractedItemMapper.selectForAssistant(
                scope, INSIGHT_ITEM_TYPES, limit);
        return Result.success(toItemVOs(items));
    }

    /**
     * 读取模板文档的结构（供助理理解模板格式）。
     *
     * <p><b>授权模型</b>：fileId 由用户在前端选择后经请求作用域下发，
     * 且此处仍按 accountId 可见范围二次校验归属——助理无法读取未授权文件。
     *
     * <p>返回结构摘要而非原文件字节；正文受字符上限约束。
     */
    @GetMapping("/document/structure")
    public Result<com.nevermiss.model.vo.DocumentStructureVO> documentStructure(
            @RequestParam Long accountId,
            @RequestParam Long fileId,
            @RequestParam(required = false) List<Long> groupIds) {

        List<Long> scope = internalToolScopeService.validateScope(accountId, groupIds);
        if (scope.isEmpty()) {
            return Result.error("文件不属于该账号的可见范围");
        }

        SysFile file = sysFileMapper.selectById(fileId);
        if (file == null || file.getGroupId() == null || !scope.contains(file.getGroupId())) {
            // 归属校验：不在可见范围内一律拒绝，不区分"不存在"与"无权限"
            return Result.error("文件不属于该账号的可见范围");
        }
        if (file.getStoragePath() == null || file.getStoragePath().isBlank()) {
            return Result.error("文件尚未同步到存储");
        }

        try (java.io.InputStream in = minioStorageService.download(file.getStoragePath())) {
            return Result.success(
                    documentStructureService.extract(
                            String.valueOf(file.getId()), file.getFileName(), in));
        } catch (com.nevermiss.service.DocumentStructureException e) {
            return Result.error(e.getMessage());
        } catch (java.io.IOException e) {
            return Result.error("读取文件失败");
        }
    }

    @GetMapping("/tasks/{taskId}/context")
    public Result<List<InsightContextMessageVO>> taskContext(
            @PathVariable Long taskId,
            @RequestParam Long accountId,
            @RequestParam(required = false) List<Long> groupIds,
            @RequestParam(defaultValue = "20") @Min(1) @Max(MAX_LIMIT) int limit) {
        List<Long> scope = internalToolScopeService.validateScope(accountId, groupIds);
        if (scope.isEmpty()) {
            return Result.success(List.of());
        }
        List<InsightContextMessageVO> context = groupService.queryInsightContext(taskId, scope, null, List.of());
        return Result.success(context.size() > limit ? context.subList(0, limit) : context);
    }

    private List<InternalToolItemVO> toItemVOs(List<ExtractedItem> items) {
        List<InternalToolItemVO> result = new java.util.ArrayList<>();
        for (ExtractedItem item : items) {
            InternalToolItemVO vo = new InternalToolItemVO();
            vo.setId(item.getId());
            vo.setItemType(item.getItemType());
            vo.setTitle(item.getTitle());
            vo.setContent(item.getContent());
            vo.setPriority(item.getPriority());
            vo.setDueTime(item.getDueTime() == null ? null : item.getDueTime().toString());
            vo.setStatus(item.getStatus());
            vo.setGroupId(item.getGroupId());
            vo.setGroupName(groupName(item.getGroupId()));
            vo.setOwners(item.getOwners() == null ? null : String.join(",", item.getOwners()));
            vo.setCreatedAt(item.getCreatedAt() == null ? null : item.getCreatedAt().toString());
            result.add(vo);
        }
        return result;
    }

    private String groupName(Long groupId) {
        if (groupId == null) {
            return null;
        }
        SysGroup group = sysGroupMapper.selectById(groupId);
        return group == null ? null : group.getName();
    }
}
