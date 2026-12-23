package com.nevermiss.service;

import com.nevermiss.model.dto.AiBatchRequestDTO;
import com.nevermiss.model.dto.DailySummaryGenerateRequestDTO;
import com.nevermiss.model.entity.RawMessage;

import java.util.List;

public interface AiHttpClientService {
    void callPythonAgentAsync(AiBatchRequestDTO requestDTO, List<RawMessage> originalMsgs);

    String generateDailySummary(DailySummaryGenerateRequestDTO requestDTO);
}
