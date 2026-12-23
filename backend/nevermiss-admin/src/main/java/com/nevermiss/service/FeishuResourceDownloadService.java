package com.nevermiss.service;

import com.nevermiss.model.entity.SysFile;
import com.nevermiss.service.model.DownloadedFileResource;

public interface FeishuResourceDownloadService {

    DownloadedFileResource downloadResource(SysFile sysFile);
}
