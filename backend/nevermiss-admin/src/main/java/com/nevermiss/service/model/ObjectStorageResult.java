package com.nevermiss.service.model;

public record ObjectStorageResult(String storagePath, String accessUrl, long objectSize) {

    public ObjectStorageResult(String storagePath, String accessUrl) {
        this(storagePath, accessUrl, -1L);
    }
}
