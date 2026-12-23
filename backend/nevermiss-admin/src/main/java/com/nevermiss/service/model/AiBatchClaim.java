package com.nevermiss.service.model;

import com.nevermiss.model.entity.AiBatch;
import com.nevermiss.model.entity.RawMessage;

import java.util.List;

public record AiBatchClaim(AiBatch batch, List<RawMessage> messages) {
}
