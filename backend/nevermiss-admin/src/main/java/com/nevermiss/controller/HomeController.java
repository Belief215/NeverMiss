package com.nevermiss.controller;

import com.nevermiss.common.Result;
import com.nevermiss.common.security.CurrentUserContext;
import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.query.HomeTodayKeyTaskQuery;
import com.nevermiss.model.query.HomeWorkScheduleQuery;
import com.nevermiss.model.vo.ExtractedItemVO;
import com.nevermiss.model.vo.FileInfoVO;
import com.nevermiss.model.vo.UserAiDailySummaryVO;
import com.nevermiss.service.AccountAccessScopeService;
import com.nevermiss.service.GroupService;
import com.nevermiss.service.UserAiDailySummaryService;
import com.nevermiss.service.model.AccountAccessScope;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;
@RestController
@RequestMapping("/home")
public class HomeController {

    // 今日关键任务
    @Autowired
    private GroupService groupService;
    @Autowired
    private AccountAccessScopeService accountAccessScopeService;
    @Autowired
    private com.nevermiss.service.DocumentGenerationService documentGenerationService;
    @Autowired
    private com.nevermiss.service.DocumentConversionService documentConversionService;
    @Autowired
    private com.nevermiss.service.GeneratedDocumentService generatedDocumentService;
    @Autowired
    private UserAiDailySummaryService userAiDailySummaryService;
    @GetMapping("/key/task")
    public Result<PageDTO<ExtractedItemVO>> getExtractedItems(HomeTodayKeyTaskQuery query) { // 默认只查未结案的
        query.setUserId(null);
        query.setGroupIds(resolveHomeMonitoringGroupIds());
        PageDTO<ExtractedItemVO> items = groupService.queryExtractedItems(query);
        return Result.success(items);
    }
    // 工作日程
    @GetMapping("/work/schedule")
    public Result<List<ExtractedItemVO>> getWorkSchedule(HomeWorkScheduleQuery query) {
        query.setUserId(null);
        query.setGroupIds(resolveHomeMonitoringGroupIds());
        List<ExtractedItemVO> items = groupService.queryWorkSchedule(query);
        return Result.success(items);
    }

    @GetMapping("/today/file")
    public Result<List<FileInfoVO>> getRecentFiles(HomeTodayKeyTaskQuery query) {
        List<Long> groupIds = resolveHomeMonitoringGroupIds();
        List<FileInfoVO> files = groupService.queryRecentFiles(groupIds);
        return Result.success(files);
    }

    /**
     * 列出可指定为参考文件的文件（支持关键词与分页）。
     *
     * <p>供对话中的「指定模板」面板使用（见
     * {@code docs/specs/Assistant_Document_Generation.md} G5）。
     * 范围来自 JWT 解析出的可见群组，客户端不能指定。
     */
    @GetMapping("/document/reference-files")
    public Result<PageDTO<FileInfoVO>> listReferenceFiles(
            @RequestParam(required = false) String keyword,
            @RequestParam(defaultValue = "1") int current,
            @RequestParam(defaultValue = "20") int size) {
        return Result.success(groupService.queryFilesForPicker(
                resolveHomeMonitoringGroupIds(), keyword, current, size));
    }

    @PostMapping("/download/file")
    public Result<String> downloadFile(@RequestParam Long fileId ) {
        String url = groupService.downloadFile(fileId, resolveHomeMonitoringGroupIds());
        return Result.success(url);
    }

    /**
     * 删除群文件（**仅群聊所有者**）。
     *
     * <p>与生成物删除是两套规则：群文件在群内共享、只有群主能删；
     * 生成物按账号隔离、只有创建者能删（见
     * `docs/specs/Assistant_Document_Generation_v2.md` §6.2）。
     *
     * <p>不做幂等静默：删除失败要让群主知道原因（不在可见范围 / 不是群主 /
     * 群主未同步），否则用户会以为删掉了而其实没有。
     */
    @DeleteMapping("/download/file/{fileId}")
    public Result<Void> deleteGroupFile(@PathVariable Long fileId) {
        Long accountId = CurrentUserContext.requireAccountId();
        List<Long> groupIds = resolveHomeMonitoringGroupIds();
        groupService.deleteGroupFile(accountId, fileId, groupIds);
        return Result.success(null);
    }

    @PostMapping("/download/file/resync")
    public Result<String> resyncFile(@RequestParam Long fileId) {
        String url = groupService.resyncFile(fileId, resolveHomeMonitoringGroupIds());
        return Result.success(url);
    }

    /**
     * 按用户确认的提案生成文档。
     *
     * <p>副作用发生在服务端：模型只产出结构化提案，此处才真正渲染并落库
     * （见 docs/specs/Assistant_Document_Generation.md G3）。
     * 身份与可见范围一律从 JWT 解析，不接受客户端传入。
     */
    @PostMapping("/document/generate")
    public Result<com.nevermiss.model.vo.GeneratedDocumentVO> generateDocument(
            @jakarta.validation.Valid @org.springframework.web.bind.annotation.RequestBody
            com.nevermiss.model.dto.document.DocumentGenerateDTO request) {
        Long accountId = CurrentUserContext.requireAccountId();
        AccountAccessScope scope = resolveHomeScope(accountId);
        return Result.success(documentGenerationService.generate(
                accountId, scope.monitoringGroupIds(), request));
    }

    /**
     * 转换文档格式（如 doc/docx → pdf）。
     *
     * <p>同为服务端副作用：模型只能提议转换，实际执行在此处
     * （见 docs/specs/Assistant_Document_Generation.md G4）。
     * 源文件归属与可见范围从 JWT 解析并二次校验。
     */
    @PostMapping("/document/convert")
    public Result<com.nevermiss.model.vo.GeneratedDocumentVO> convertDocument(
            @RequestParam Long fileId,
            @RequestParam String targetFormat) {
        Long accountId = CurrentUserContext.requireAccountId();
        AccountAccessScope scope = resolveHomeScope(accountId);
        return Result.success(documentConversionService.convert(
                accountId, scope.monitoringGroupIds(), fileId, targetFormat));
    }

    /**
     * 当前账号的生成物列表。
     *
     * <p>生成物按 account_id 隔离——同一群的其他人看不到别人的生成物，
     * 因此这里**不**传群组范围（见
     * `docs/specs/Assistant_Document_Generation_v2.md` §6.1）。
     */
    @GetMapping("/document/generated")
    public Result<PageDTO<com.nevermiss.model.vo.GeneratedDocumentVO>> listGeneratedDocuments(
            @RequestParam(defaultValue = "1") int current,
            @RequestParam(defaultValue = "20") int size,
            @RequestParam(required = false) String kind) {
        return Result.success(generatedDocumentService.list(
                CurrentUserContext.requireAccountId(), kind, current, size));
    }

    /**
     * 取生成物的下载地址。
     *
     * <p>与群文件不同：生成物不能走 {@code /home/download/file}（那查的是
     * sys_file，生成物在 generated_document，分表存放），必须由本接口按
     * account_id 校验归属后换取预签名地址。
     */
    @PostMapping("/document/generated/{id}/download")
    public Result<String> generatedDocumentDownload(@PathVariable Long id) {
        return Result.success(generatedDocumentService.downloadUrl(
                CurrentUserContext.requireAccountId(), id));
    }

    /**
     * 删除生成物（仅创建者本人）。
     *
     * <p>幂等：重复删除、或 ID 不属于当前账号，都返回成功——不泄露某个 ID
     * 是否真实存在。群文件**不**走此接口，其删除规则是「仅群聊所有者」。
     */
    @DeleteMapping("/document/generated/{id}")
    public Result<Void> deleteGeneratedDocument(@PathVariable Long id) {
        generatedDocumentService.delete(CurrentUserContext.requireAccountId(), id);
        return Result.success(null);
    }

    @GetMapping("/daily-summary")
    public Result<UserAiDailySummaryVO> getDailySummary() {
        UserAiDailySummaryVO summary = userAiDailySummaryService.getCurrentSummary(
                CurrentUserContext.requireAccountId(),
                LocalDate.now());
        return Result.success(summary);
    }

    @PostMapping("/daily-summary/generate")
    public Result<UserAiDailySummaryVO> generateDailySummary() {
        Long accountId = CurrentUserContext.requireAccountId();
        AccountAccessScope scope = resolveHomeScope(accountId);
        UserAiDailySummaryVO summary = userAiDailySummaryService.generateDailySummary(
                accountId,
                scope.monitoringGroupIds(),
                LocalDate.now());
        return Result.success(summary);
    }

    private List<Long> resolveHomeMonitoringGroupIds() {
        return resolveHomeScope().monitoringGroupIds();
    }

    private AccountAccessScope resolveHomeScope() {
        return resolveHomeScope(CurrentUserContext.requireAccountId());
    }

    private AccountAccessScope resolveHomeScope(Long accountId) {
        return accountAccessScopeService.resolveScope(accountId);
    }

}
