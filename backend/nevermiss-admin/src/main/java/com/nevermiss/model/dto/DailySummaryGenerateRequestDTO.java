package com.nevermiss.model.dto;

import lombok.Data;

import java.util.List;

@Data
public class DailySummaryGenerateRequestDTO {

    private String summaryDate;

    private List<DailySummaryItemDTO> items;
}
