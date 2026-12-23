package com.nevermiss.service.model;

import lombok.AllArgsConstructor;
import lombok.Getter;
import java.io.IOException;
import java.io.InputStream;

// 流数据载体
@Getter
@AllArgsConstructor
public class DownloadedFileResource implements AutoCloseable {

    private final InputStream inputStream; // 文件数据
    private final long contentLength; // 文件大小
    private final String contentType; // 文件类型
    private final String fileName;//


    @Override
    public void close() throws IOException {
        inputStream.close();
    }
}
