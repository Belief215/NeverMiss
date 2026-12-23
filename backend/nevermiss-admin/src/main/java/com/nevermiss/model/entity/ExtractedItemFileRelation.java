package com.nevermiss.model.entity;

import com.baomidou.mybatisplus.annotation.FieldFill;
import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableField;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableName;
import lombok.Data;

import java.time.LocalDateTime;

@Data
@TableName("extracted_item_file_relation")
public class ExtractedItemFileRelation {
    @TableId(type = IdType.ASSIGN_ID)
    private Long id;

    private Long extractedItemId;
    private Long sysFileId;
    private String relationType;

    @TableField(fill = FieldFill.INSERT)
    private LocalDateTime createdAt;
}
