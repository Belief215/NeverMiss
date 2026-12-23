package com.nevermiss.model.dto.assistant;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import lombok.Data;

/**
 * Frontend -> Java request for renaming a conversation.
 *
 * The conversationId travels in the path, and the account is resolved
 * server-side from the JWT, so a client cannot rename someone else's
 * conversation by guessing an id.
 */
@Data
public class AssistantConversationRenameDTO {

    /**
     * New title. The upper bound matches the automatic title limit
     * (TITLE_MAX_LENGTH in the service) so a manual rename can never produce a
     * longer title than an automatically generated one.
     */
    @NotBlank
    @Size(max = 32)
    private String title;
}
