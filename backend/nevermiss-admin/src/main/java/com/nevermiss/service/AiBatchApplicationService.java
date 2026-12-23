package com.nevermiss.service;

import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.AiExtractedItemResultDTO;
import com.nevermiss.model.entity.RawMessage;

import java.util.List;

public interface AiBatchApplicationService {

    void apply(String batchId,
               AiBatchRequestDTO request,
               List<AiExtractedItemResultDTO> results,
               List<RawMessage> originalMessages);
}
