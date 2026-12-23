package com.nevermiss.service;

import com.nevermiss.model.entity.ExtractedItem;
import com.nevermiss.model.entity.RawMessage;
import com.nevermiss.model.entity.SysFile;

import java.util.List;

public interface SysFileService {
    void initializeFilesForExtractedItems(List<ExtractedItem> extractedItems, List<RawMessage> rawMessages);

    List<SysFile> listPendingSyncFiles(int limit);

    void markSyncing(Long sysFileId);

    void markSyncSuccess(Long sysFileId, String storagePath, String accessUrl, Long size);

    void markSyncFailed(Long sysFileId);
}
