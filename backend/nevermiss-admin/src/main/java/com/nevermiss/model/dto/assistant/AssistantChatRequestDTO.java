package com.nevermiss.model.dto.assistant;

import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;
import lombok.Data;

import java.util.List;

/**
 * Frontend -> Java request. Identity and data scope are resolved server-side
 * from JWT; the client must not supply accountId or groupIds.
 */
@Data
public class AssistantChatRequestDTO {

    @Size(max = 64)
    private String conversationId;

    @NotEmpty
    @Size(max = 20, message = "messages must not exceed 20 entries")
    private List<AssistantChatMessageDTO> messages;

    /**
     * 用户在对话中选定的<b>参考文件</b> ID（可选）。
     *
     * <p>用户指定一份文件，助理读取其内容与结构，并在此基础上生成新文件。
     * 不限于"空白模板"——把收到的任何文件作为蓝本都适用。
     *
     * <p>作为请求作用域下发给 Python，助理据此读取该文件——
     * 模型无法指定要读哪个文件（见 docs/specs/Assistant_Document_Generation.md 5.2）。
     */
    @Size(max = 10, message = "最多同时指定 10 份参考文件")
    private List<String> referenceFileIds;
}
