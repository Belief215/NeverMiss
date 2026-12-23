package com.nevermiss.model.vo;

import io.swagger.v3.oas.annotations.media.Schema;
import lombok.Data;

import java.util.List;

/**
 * <p>
 * 群组列表视图对象（包含分页信息）
 * </p>
 * 
 * @author nevermiss
 * @since 2026-03-17
 */
@Data
@Schema(description = "群组列表响应")
public class GroupListVO {
    
    @Schema(description = "群组列表")
    private List<GroupVO> list;
    
    @Schema(description = "当前页码", example = "1")
    private Integer page;
    
    @Schema(description = "每页大小", example = "10")
    private Integer size;
    
    @Schema(description = "总记录数", example = "100")
    private Long total;
    
    @Schema(description = "总页数", example = "10")
    private Integer pages;
    
    @Schema(description = "是否有上一页", example = "false")
    private Boolean hasPrevious;
    
    @Schema(description = "是否有下一页", example = "true")
    private Boolean hasNext;
    
    /**
     * 静态工厂方法：创建分页响应
     */
    public static GroupListVO of(List<GroupVO> list, Integer page, Integer size, Long total) {
        GroupListVO vo = new GroupListVO();
        vo.setList(list);
        vo.setPage(page);
        vo.setSize(size);
        vo.setTotal(total);
        
        // 计算总页数
        if (size > 0 && total > 0) {
            vo.setPages((int) Math.ceil((double) total / size));
        } else {
            vo.setPages(0);
        }
        
        // 计算是否有上一页/下一页
        vo.setHasPrevious(page > 1);
        vo.setHasNext(page < vo.getPages());
        
        return vo;
    }
}