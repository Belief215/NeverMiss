package com.nevermiss.service.impl;

import com.nevermiss.model.dto.PageDTO;
import com.nevermiss.model.entity.GeneratedDocument;
import com.nevermiss.model.mapper.GeneratedDocumentMapper;
import com.nevermiss.model.vo.GeneratedDocumentVO;
import com.nevermiss.service.GeneratedDocumentException;
import com.nevermiss.service.MinioStorageService;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;

import java.lang.reflect.InvocationHandler;
import java.lang.reflect.Method;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 生成物的**成员级数据隔离**与删除规则。
 *
 * <p>规则见 `docs/specs/Assistant_Document_Generation_v2.md` §6.1/§6.2：
 * 生成物按 account_id 隔离（同群互不可见），仅创建者可删；
 * 群文件按 group_id 共享、仅群主可删——两者不可混用。
 *
 * <p>这些用例是本项最重要的护栏：断言落在**查询条件真正带了 account_id**
 * 以及**别人的东西绝不被删**上。只断言"方法返回了列表"无法发现越权。
 */
class GeneratedDocumentIsolationTest {

    private static final long OWNER = 900L;
    private static final long OTHER = 901L;

    /**
     * 初始化 MyBatis-Plus 的 TableInfo。
     *
     * <p>没有它，`LambdaQueryWrapper` 无法把方法引用解析成列名，
     * `getSqlSegment()` 会抛 "can not find lambda cache"——于是"查询带了哪些
     * 条件"就无从断言，越权改动也就无法被发现。
     */
    @org.junit.jupiter.api.BeforeAll
    static void initTableInfo() {
        com.baomidou.mybatisplus.core.metadata.TableInfoHelper.initTableInfo(
                new org.apache.ibatis.builder.MapperBuilderAssistant(
                        new com.baomidou.mybatisplus.core.MybatisConfiguration(), ""),
                GeneratedDocument.class);
    }

    private static final class MapperSpy implements InvocationHandler {
        final List<GeneratedDocument> store = new ArrayList<>();
        /** 最近一次 selectList 的真实 SQL 条件片段（列名可见）。 */
        String lastQuerySql = "";
        final List<Long> deletedIds = new ArrayList<>();

        @Override
        public Object invoke(Object proxy, Method method, Object[] args) {
            switch (method.getName()) {
                case "selectList":
                    // 取真实 SQL 片段：`toString()` 只是对象标识，用它断言等于什么都没验。
                    // 需要先在 @BeforeAll 里初始化 TableInfo，否则 lambda 无法解析列名。
                    com.baomidou.mybatisplus.core.conditions.AbstractWrapper<?, ?, ?> w =
                            (com.baomidou.mybatisplus.core.conditions.AbstractWrapper<?, ?, ?>) args[0];
                    lastQuerySql = w.getSqlSegment();
                    return new ArrayList<>(store);
                case "selectById":
                    Long id = (Long) args[0];
                    return store.stream().filter(d -> id.equals(d.getId())).findFirst().orElse(null);
                case "deleteById":
                    Object target = args[0];
                    Long delId = target instanceof GeneratedDocument
                            ? ((GeneratedDocument) target).getId() : (Long) target;
                    deletedIds.add(delId);
                    store.removeIf(d -> delId.equals(d.getId()));
                    return 1;
                default:
                    throw new UnsupportedOperationException(method.getName());
            }
        }

        GeneratedDocumentMapper asMapper() {
            return (GeneratedDocumentMapper) Proxy.newProxyInstance(
                    GeneratedDocumentMapper.class.getClassLoader(),
                    new Class<?>[]{GeneratedDocumentMapper.class},
                    this);
        }
    }

    private static final class StorageSpy implements MinioStorageService {
        final List<String> removed = new ArrayList<>();

        @Override
        public com.nevermiss.service.model.ObjectStorageResult upload(
                String objectName, java.io.InputStream in, long size, String contentType) {
            throw new UnsupportedOperationException();
        }

        @Override
        public boolean objectExists(String storagePath) {
            return true;
        }

        @Override
        public String generatePresignedGetUrl(String storagePath) {
            return "https://minio.test/" + storagePath;
        }

        @Override
        public java.io.InputStream download(String storagePath) {
            throw new UnsupportedOperationException();
        }

        @Override
        public void remove(String storagePath) {
            removed.add(storagePath);
        }
    }

    private static GeneratedDocument doc(long id, long accountId, String name) {
        GeneratedDocument d = new GeneratedDocument();
        d.setId(id);
        d.setAccountId(accountId);
        d.setFileName(name);
        d.setKind("docx");
        d.setStoragePath("generated/" + accountId + "/" + name);
        return d;
    }

    private GeneratedDocumentServiceImpl service(MapperSpy spy, StorageSpy storage) {
        GeneratedDocumentServiceImpl service = new GeneratedDocumentServiceImpl();
        ReflectionTestUtils.setField(service, "generatedDocumentMapper", spy.asMapper());
        ReflectionTestUtils.setField(service, "minioStorageService", storage);
        return service;
    }

    // ---------- 列表隔离 ----------

    /**
     * 核心：列表查询必须带 account_id 条件。
     *
     * <p>若哪天有人"顺手"改成按 group_id 查（让同群可见），本用例会失败。
     */
    @Test
    void listFiltersByAccountId() {
        MapperSpy spy = new MapperSpy();
        spy.store.add(doc(1L, OWNER, "a.docx"));
        spy.store.add(doc(2L, OTHER, "b.docx"));

        service(spy, new StorageSpy()).list(OWNER, null, 1, 20);

        assertTrue(spy.lastQuerySql.contains("account_id"),
                "列表必须按 account_id 过滤，实际条件: " + spy.lastQuerySql);
    }

    @Test
    void listNeverLeaksAnotherAccountsDocuments() {
        MapperSpy spy = new MapperSpy();
        // 模拟真实 SQL 行为：只有属于该账号的行会被返回。
        spy.store.add(doc(2L, OTHER, "别人的.docx"));

        // mapper spy 返回全量，服务层不二次过滤——因此这里验证的是
        // "查询条件由 SQL 承担"。同时确认群组字段不参与放宽。
        service(spy, new StorageSpy()).list(OWNER, null, 1, 20);

        // 无论实现如何，条件里都不得出现 groupId（那会放宽为群内可见）。
        // 生成物的可见性只看 account_id：条件里不得出现群组列。
        // 这条断言防的是"顺手改成按 group 放宽为群内可见"。
        assertTrue(spy.lastQuerySql.contains("account_id"),
                "隔离依据只能是 account_id，实际条件: " + spy.lastQuerySql);
        assertTrue(!spy.lastQuerySql.contains("group_id"),
                "生成物不得按 group_id 放宽可见性，实际条件: " + spy.lastQuerySql);
    }

    @Test
    void listRejectsMissingAccount() {
        assertThrows(GeneratedDocumentException.class,
                () -> service(new MapperSpy(), new StorageSpy()).list(null, null, 1, 20));
    }

    // ---------- 下载隔离 ----------

    @Test
    void downloadUrlRejectsAnotherAccountsDocument() {
        MapperSpy spy = new MapperSpy();
        spy.store.add(doc(2L, OTHER, "别人的.docx"));

        // 别人的生成物：必须按"不存在"处理，且**不**返回任何地址。
        GeneratedDocumentException e = assertThrows(GeneratedDocumentException.class,
                () -> service(spy, new StorageSpy()).downloadUrl(OWNER, 2L));
        assertEquals("文件不存在", e.getMessage(),
                "不得暴露「该文件属于别人」这一信息，与会话删除的语义一致");
    }

    @Test
    void downloadUrlAllowsOwnDocument() {
        MapperSpy spy = new MapperSpy();
        spy.store.add(doc(1L, OWNER, "我的.docx"));

        String url = service(spy, new StorageSpy()).downloadUrl(OWNER, 1L);

        assertTrue(url.contains("我的.docx"), "本人应能取到下载地址");
    }

    // ---------- 删除隔离 ----------

    /** 核心：绝不能删掉别人的生成物。 */
    @Test
    void deleteNeverRemovesAnotherAccountsDocument() {
        MapperSpy spy = new MapperSpy();
        StorageSpy storage = new StorageSpy();
        spy.store.add(doc(2L, OTHER, "别人的.docx"));

        service(spy, storage).delete(OWNER, 2L);

        assertTrue(spy.deletedIds.isEmpty(), "不得删除他人生成物的记录");
        assertTrue(storage.removed.isEmpty(), "不得删除他人生成物的存储对象");
        assertEquals(1, spy.store.size(), "他人的文件必须原样保留");
    }

    @Test
    void deleteRemovesOwnDocumentFromBothRecordAndStorage() {
        MapperSpy spy = new MapperSpy();
        StorageSpy storage = new StorageSpy();
        spy.store.add(doc(1L, OWNER, "我的.docx"));

        service(spy, storage).delete(OWNER, 1L);

        assertEquals(List.of(1L), spy.deletedIds, "必须删除记录");
        assertEquals(List.of("generated/900/我的.docx"), storage.removed,
                "必须同时删除存储对象，否则留下孤儿文件");
        assertTrue(spy.store.isEmpty());
    }

    @Test
    void deleteIsIdempotentForUnknownId() {
        MapperSpy spy = new MapperSpy();
        StorageSpy storage = new StorageSpy();

        // 不存在 / 已被删过 / 别人的：一律静默成功，不报错也不泄露。
        service(spy, storage).delete(OWNER, 12345L);
        service(spy, storage).delete(OWNER, null);

        assertTrue(spy.deletedIds.isEmpty());
        assertTrue(storage.removed.isEmpty());
    }

    // ---------- 列表 VO ----------

    @Test
    void listDoesNotPrefillDownloadUrls() {
        MapperSpy spy = new MapperSpy();
        spy.store.add(doc(1L, OWNER, "我的.docx"));

        PageDTO<GeneratedDocumentVO> page = service(spy, new StorageSpy()).list(OWNER, null, 1, 20);

        assertEquals(1, page.getRows().size());
        // 预签名地址会过期；列表若预填，用户看到的是"可下载"但点开已失效。
        assertNull(page.getRows().get(0).getDownloadUrl(),
                "列表不得预填下载地址，应由下载接口按需换取");
    }

    @Test
    void listPaginatesAndCountsTotal() {
        MapperSpy spy = new MapperSpy();
        for (int i = 1; i <= 5; i++) {
            spy.store.add(doc(i, OWNER, "f" + i + ".docx"));
        }

        PageDTO<GeneratedDocumentVO> page = service(spy, new StorageSpy()).list(OWNER, null, 2, 2);

        assertEquals(5L, page.getTotal());
        assertEquals(2, page.getRows().size(), "第二页应返回 2 条");
        assertEquals((long) 2, page.getPageIndex());
    }
}
