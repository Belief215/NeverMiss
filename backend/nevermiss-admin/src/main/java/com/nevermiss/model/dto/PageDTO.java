package com.nevermiss.model.dto;

import cn.hutool.core.bean.BeanUtil;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import io.swagger.v3.oas.annotations.media.Schema;
import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.NoArgsConstructor;

import java.io.Serializable;
import java.util.List;
import java.util.stream.Collectors;

/**
 * <p>
 *  分页数据对象
 * </p>
 *
 * @author nevermiss
 * @since 2026-03-24
 */
@Data
@AllArgsConstructor
@NoArgsConstructor
public class PageDTO<T> implements Serializable {
    /**
     * 当前页码
     */
    @Schema(description = "当前页码", example = "1")
    protected Long pageIndex;

    /**
     * 每页显示最大数据条数
     */
    @Schema(description = "每页显示最大数据条数", example = "10")
    protected Long pageSize;

    /**
     * 数据的总条数
     */
    @Schema(description = "总条数", example = "100000")
    protected Long total;

    /**
     * 数据的总页数
     */
    @Schema(description = "总页数", example = "100")
    protected Long pages;

    /**
     * 当前页数据列表
     */
    @Schema(description = "当前页数据列表")
    protected List<T> rows;

    /**
     * 静态构建方法，将分页插件的page对象转换成当前pageDto对象
     * @param page 分页插件的page对象
     * @param <T>  列表元素类型模板一般是DO
     * @return 返回分页数据对象
     */
    public static <T> PageDTO<T> create(Page<T> page) {
        PageDTO<T> pageResult = new PageDTO<>();
        pageResult.setTotal(page.getTotal());
        pageResult.setRows(page.getRecords());
        pageResult.setPageIndex(page.getCurrent());
        pageResult.setPageSize(page.getSize());
        pageResult.setPages(page.getPages());
        return pageResult;
    }

    /**
     *利用 Hutool 自动进行属性拷贝 (Entity -> VO)
     * 用法：PageDTO<BizTaskVO> result = PageDTO.create(taskPage, BizTaskVO.class);
     */
    public static <T, V> PageDTO<V> create(Page<T> page, Class<V> targetClass) {
        PageDTO<V> pageResult = new PageDTO<>();
        pageResult.setTotal(page.getTotal());
        pageResult.setPageIndex(page.getCurrent());
        pageResult.setPageSize(page.getSize());
        pageResult.setPages(page.getPages());
        // 利用 Hutool 将底层的 Entity 列表一键拷贝为前端需要的 VO 列表
        pageResult.setRows(BeanUtil.copyToList(page.getRecords(), targetClass));
        return pageResult;
    }

    /**
     *：支持自定义转换逻辑 (Entity -> VO)
     * 用法：PageDTO<BizTaskVO> result = PageDTO.create(taskPage, entity -> new BizTaskVO(entity.getName()));
     */
    public static <T, V> PageDTO<V> create(Page<T> page, java.util.function.Function<T, V> converter) {
        PageDTO<V> pageResult = new PageDTO<>();
        pageResult.setTotal(page.getTotal());
        pageResult.setPageIndex(page.getCurrent());
        pageResult.setPageSize(page.getSize());
        pageResult.setPages(page.getPages());
        // 利用 Java 8 Stream 处理复杂的对象转换
        if (page.getRecords() != null) {
            List<V> voList = page.getRecords().stream().map(converter).collect(Collectors.toList());
            pageResult.setRows(voList);
        }
        return pageResult;
    }

    /**
     * 防呆设计：快速返回一个空的分页对象 (查不到数据时用)
     */
    public static <T> PageDTO<T> empty(Long pageIndex, Long pageSize) {
        return new PageDTO<>(pageIndex, pageSize, 0L, 0L, java.util.Collections.emptyList());
    }
}
