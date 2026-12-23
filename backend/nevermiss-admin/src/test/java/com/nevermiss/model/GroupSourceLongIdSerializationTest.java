package com.nevermiss.model;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.nevermiss.model.vo.GroupSourceVO;
import com.nevermiss.model.vo.PlatformIdentityVO;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class GroupSourceLongIdSerializationTest {

    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void groupSourceIdsSerializeAsStringsForFrontendPrecision() throws Exception {
        GroupSourceVO source = new GroupSourceVO();
        source.setGroupId(2048650706458456000L);
        source.setPlatformIdentityId(2048650706458456123L);

        JsonNode json = objectMapper.readTree(objectMapper.writeValueAsString(source));

        assertTrue(json.get("groupId").isTextual());
        assertTrue(json.get("platformIdentityId").isTextual());
        assertEquals("2048650706458456000", json.get("groupId").asText());
        assertEquals("2048650706458456123", json.get("platformIdentityId").asText());
    }

    @Test
    void platformIdentityIdSerializesAsStringForFrontendPrecision() throws Exception {
        PlatformIdentityVO identity = new PlatformIdentityVO();
        identity.setId(2048650706458456123L);

        JsonNode json = objectMapper.readTree(objectMapper.writeValueAsString(identity));

        assertTrue(json.get("id").isTextual());
        assertEquals("2048650706458456123", json.get("id").asText());
    }
}
