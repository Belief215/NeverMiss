package com.nevermiss.model.dto.assistant;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import lombok.Data;

@Data
public class AssistantChatMessageDTO {

    @NotBlank
    @Pattern(regexp = "user|assistant", message = "role must be user or assistant")
    private String role;

    @NotBlank
    private String content;
}
