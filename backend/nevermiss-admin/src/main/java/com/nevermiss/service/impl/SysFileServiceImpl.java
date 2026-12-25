package com.nevermiss.service.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.ExtractedItemFileRelation;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.entity.SysFile;
import com.nevermiss.model.mapper.ExtractedItemFileRelationMapper;
import com.nevermiss.model.mapper.ExtractedItemMapper;
import com.nevermiss.model.mapper.SysFileMapper;
import com.nevermiss.service.SysFileService;
import com.nevermiss.service.resource.PlatformResourceDownloaderRegistry;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

import java.time.LocalDateTime;
import java.util.Collection;
import java.util.HashSet;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 跨模态资产元数据管理服务 (资产纽带)
 * 职责：
 * 负责建立 AI 提取结果 (ExtractedItem) 与底层文件 (SysFile) 的双向羁绊。
 * 维护文件下载同步的“状态机” (待同步 -> 同步中 -> 成功/失败)。
 *  保证文件元数据入库的幂等性。
 */
@Service
public class SysFileServiceImpl implements SysFileService {

    @Autowired
    private SysFileMapper sysFileMapper;

    @Autowired
    private ExtractedItemFileRelationMapper relationMapper;

    @Autowired
    private ExtractedItemMapper extractedItemMapper;

    @Autowired(required = false)
    private PlatformResourceDownloaderRegistry resourceDownloaderRegistry;

    /**
     * 架构核心点：AI 结果与实体文件的“交收大厅”
     * 当 AI 从一堆聊天记录中提取出任务，且其中包含了文件引用时，通过此方法建立血缘关系。
     */
    @Override
    public void initializeFilesForExtractedItems(List<ExtractedItem> extractedItems, List<RawMessage> rawMessages) {
        if (rawMessages == null || rawMessages.isEmpty()) {
            return;
        }

        Map<String, RawMessage> rawMessageMap = new HashMap<>();
        List<RawMessage> resourceMessages = new java.util.ArrayList<>();
        for (RawMessage rawMessage : rawMessages) {
            rawMessageMap.put(rawMessage.getMessageId(), rawMessage);
            if (isDownloadableResource(rawMessage)) {
                resourceMessages.add(rawMessage);
            }
        }

        if (extractedItems != null && !extractedItems.isEmpty()) {
            for (ExtractedItem extractedItem : extractedItems) {
                Set<String> relatedFileMessageIds = new HashSet<>();

                if (extractedItem.getSourceMsgIds() != null) {
                    for (String sourceMsgId : extractedItem.getSourceMsgIds()) {
                        RawMessage rawMessage = rawMessageMap.get(sourceMsgId);
                        if (!isDownloadableResource(rawMessage)) {
                            continue;
                        }
                        registerResourceForExtractedItem(rawMessage, extractedItem);
                        relatedFileMessageIds.add(rawMessage.getMessageId());
                    }
                }

                if (relatedFileMessageIds.isEmpty() && isFileItem(extractedItem)) {
                    for (RawMessage resourceMessage : resourceMessages) {
                        if (!matchesFileReference(extractedItem, resourceMessage)) {
                            continue;
                        }
                        registerResourceForExtractedItem(resourceMessage, extractedItem);
                        relatedFileMessageIds.add(resourceMessage.getMessageId());
                    }
                }

                if (!relatedFileMessageIds.isEmpty()) {
                    extractedItem.setFileCount(relatedFileMessageIds.size());
                    extractedItemMapper.updateFileCountById(extractedItem.getId(), relatedFileMessageIds.size());
                }
            }
        }

        // AI 关联结果不稳定时，仍先把真实可下载的资源消息登记为待同步文件，避免文件资产丢失。
        for (RawMessage resourceMessage : resourceMessages) {
            findOrCreateSysFile(resourceMessage, null);
        }
    }

    /**
     * 仅登记具备真实平台资源标识且存在对应平台下载器的附件消息，
     * 避免无下载器平台（如 Webhook）产生永久滞留 sync_status=0 的孤立记录。
     */
    boolean isDownloadableResource(RawMessage rawMessage) {
        if (rawMessage == null || !rawMessage.isResourceMessage()) {
            return false;
        }
        boolean hasResourceKey = (rawMessage.getImageKey() != null && !rawMessage.getImageKey().isBlank())
                || (rawMessage.getFileKey() != null && !rawMessage.getFileKey().isBlank());
        if (!hasResourceKey) {
            return false;
        }
        if (resourceDownloaderRegistry != null && rawMessage.getPlatformType() != null) {
            return resourceDownloaderRegistry.supports(rawMessage.getPlatformType());
        }
        return true;
    }

    // 状态机流转区：供FileSyncJob 定时任务调用
    @Override
    public List<SysFile> listPendingSyncFiles(int limit) {
        int pageSize = limit <= 0 ? 20 : limit;
        LambdaQueryWrapper<SysFile> wrapper = new LambdaQueryWrapper<>();
        // 0-待同步，按创建时间排队，保证先发的文件先下载
        wrapper.eq(SysFile::getSyncStatus, 0)
                .orderByAsc(SysFile::getCreatedAt)
                .last("LIMIT " + pageSize);
        return sysFileMapper.selectList(wrapper);
    }

    @Override
    public List<SysFile> listPendingSyncFiles(int limit, Collection<Integer> supportedPlatformTypes) {
        if (supportedPlatformTypes == null || supportedPlatformTypes.isEmpty()) {
            return List.of();
        }
        int pageSize = limit <= 0 ? 20 : limit;
        LambdaQueryWrapper<SysFile> wrapper = new LambdaQueryWrapper<>();
        wrapper.eq(SysFile::getSyncStatus, 0)
                .in(SysFile::getPlatformType, supportedPlatformTypes)
                .orderByAsc(SysFile::getCreatedAt)
                .last("LIMIT " + pageSize);
        return sysFileMapper.selectList(wrapper);
    }

    @Override
    public void markSyncing(Long sysFileId) {
        SysFile sysFile = new SysFile();
        sysFile.setId(sysFileId);
        sysFile.setSyncStatus(1); // 1-同步中 (锁定状态，防并发重复下载)
        sysFile.setUpdatedAt(LocalDateTime.now());
        sysFileMapper.updateById(sysFile);
    }

    @Override
    public void markSyncSuccess(Long sysFileId, String storagePath, String accessUrl, Long size) {
        SysFile sysFile = new SysFile();
        sysFile.setId(sysFileId);
        sysFile.setStoragePath(storagePath);
        sysFile.setAccessUrl(accessUrl); // 注入最终能访问的 S3 链接
        sysFile.setSyncStatus(2); // 2-成功
        sysFile.setFileSize(size);
        sysFile.setUpdatedAt(LocalDateTime.now());
        sysFileMapper.updateById(sysFile);
    }

    @Override
    public void markSyncFailed(Long sysFileId) {
        SysFile sysFile = new SysFile();
        sysFile.setId(sysFileId);
        sysFile.setSyncStatus(3); // 3-失败 (进入重试队列或死信池)
        sysFile.setUpdatedAt(LocalDateTime.now());
        sysFileMapper.updateById(sysFile);
    }

    /**
     * 查找或创建系统文件记录 (幂等操作)
     */
    private SysFile findOrCreateSysFile(RawMessage rawMessage, Long extractedItemId) {
        LambdaQueryWrapper<SysFile> wrapper = new LambdaQueryWrapper<>();
        wrapper.eq(SysFile::getMessageId, rawMessage.getMessageId());
        SysFile existing = sysFileMapper.selectOne(wrapper);

        // 如果文件已经存在（可能是之前别的 AI 任务已经关联过了，或者是二次重试）
        if (existing != null) {
            // 如果旧记录缺少关联的提取任务 ID，给它补上
            if (existing.getExtractedItemId() == null && extractedItemId != null) {
                existing.setExtractedItemId(extractedItemId);
                existing.setUpdatedAt(LocalDateTime.now());
                sysFileMapper.updateById(existing);
            }
            return existing;
        }

        // 全新文件：进行“胚胎”注册，等待 FileSyncJob 给它注入灵魂(真实文件流)
        SysFile sysFile = new SysFile();
        sysFile.setTenantId(rawMessage.getTenantId());
        sysFile.setGroupId(rawMessage.getGroupId());
        sysFile.setMessageId(rawMessage.getMessageId());
        sysFile.setExtractedItemId(extractedItemId);
        sysFile.setSenderOpenId(rawMessage.getSenderOpenId());
        sysFile.setPlatformType(rawMessage.getPlatformType());
        sysFile.setFileType(rawMessage.getMessageType());
        sysFile.setImageKey(rawMessage.getImageKey());
        sysFile.setFileKey(rawMessage.getFileKey());
        sysFile.setFileName(rawMessage.getFileName());

        // 核心触媒：设置状态为 0，这行代码就像是扣动了扳机，FileSyncJob 会立马捕捉到它并开始下载
        sysFile.setSyncStatus(0);
        LocalDateTime now = LocalDateTime.now();
        sysFile.setCreatedAt(rawMessage.getCreatedAt() == null ? now : rawMessage.getCreatedAt());
        sysFile.setUpdatedAt(now);
        sysFileMapper.insert(sysFile);
        return sysFile;
    }

    private void registerResourceForExtractedItem(RawMessage rawMessage, ExtractedItem extractedItem) {
        SysFile sysFile = findOrCreateSysFile(rawMessage, extractedItem.getId());
        createRelationIfAbsent(extractedItem.getId(), sysFile.getId());
    }

    private boolean isFileItem(ExtractedItem extractedItem) {
        return extractedItem != null && "FILE".equalsIgnoreCase(extractedItem.getItemType());
    }

    private boolean matchesFileReference(ExtractedItem extractedItem, RawMessage rawMessage) {
        String fileName = rawMessage.getFileName();
        if (fileName == null || fileName.isBlank()) {
            return false;
        }
        String normalizedFileName = normalizeText(fileName);
        String normalizedFileStem = normalizeText(stripExtension(fileName));
        String haystack = normalizeText(
                nullToEmpty(extractedItem.getTitle()) + " " + nullToEmpty(extractedItem.getContent())
        );
        return haystack.contains(normalizedFileName)
                || (!normalizedFileStem.isBlank() && haystack.contains(normalizedFileStem));
    }

    private String stripExtension(String fileName) {
        int lastDotIndex = fileName.lastIndexOf('.');
        if (lastDotIndex <= 0) {
            return fileName;
        }
        return fileName.substring(0, lastDotIndex);
    }

    private String normalizeText(String value) {
        if (value == null) {
            return "";
        }
        return value.toLowerCase().replaceAll("\\s+", "");
    }

    private String nullToEmpty(String value) {
        return value == null ? "" : value;
    }

    /**
     * 创建 AI 结果与文件的绑定关系 (幂等操作)
     */
    private void createRelationIfAbsent(Long extractedItemId, Long sysFileId) {
        LambdaQueryWrapper<ExtractedItemFileRelation> wrapper = new LambdaQueryWrapper<>();
        wrapper.eq(ExtractedItemFileRelation::getExtractedItemId, extractedItemId)
                .eq(ExtractedItemFileRelation::getSysFileId, sysFileId);

        // 防重判断，避免唯一索引冲突报错
        if (relationMapper.selectOne(wrapper) != null) {
            return;
        }

        ExtractedItemFileRelation relation = new ExtractedItemFileRelation();
        relation.setExtractedItemId(extractedItemId);
        relation.setSysFileId(sysFileId);
        relation.setRelationType("ATTACHMENT"); // 为以后的“关联类型”拓展留足了后路
        relationMapper.insert(relation);
    }
}
