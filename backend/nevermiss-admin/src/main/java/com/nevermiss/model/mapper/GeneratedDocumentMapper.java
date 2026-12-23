package com.nevermiss.model.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.nevermiss.model.entity.GeneratedDocument;
import org.apache.ibatis.annotations.Mapper;

/**
 * 助理生成文档的存储访问。
 *
 * <p>仅通过 MyBatis-Plus 的 BaseMapper 提供基础读写——生成物的查询很简单
 * （按账号、按 ID），无需自定义 SQL。
 */
@Mapper
public interface GeneratedDocumentMapper extends BaseMapper<GeneratedDocument> {
}
