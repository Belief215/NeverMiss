package com.nevermiss.service;

import com.nevermiss.service.model.ObjectStorageResult;

import java.io.InputStream;

public interface MinioStorageService {

    ObjectStorageResult upload(String objectName, InputStream inputStream, long objectSize, String contentType);

    boolean objectExists(String storagePath);

    String generatePresignedGetUrl(String storagePath);

    /**
     * 读取对象内容。
     *
     * <p>供服务端内部消费（如文档结构提取），不对外暴露。调用方负责关闭流。
     *
     * @param storagePath {@code sys_file.storage_path}
     * @return 对象内容流
     * @throws MinioObjectNotFoundException 对象不存在
     */
    InputStream download(String storagePath);

    /**
     * 删除对象。
     *
     * <p>供助理生成物的用户主动删除使用（见
     * `docs/specs/Assistant_Document_Generation_v2.md` §6.2）。
     * 群文件**不**走这里——群文件由群聊所有者删除，当前尚未开放。
     *
     * <p>对象不存在时视为删除成功（幂等）：用户重复点击删除、
     * 或对象此前已被清理，都不应报错。
     *
     * @param storagePath 对象存储路径
     */
    void remove(String storagePath);
}
