package com.nevermiss.service.impl;

import cn.hutool.json.JSONObject;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

class MarkdownSummaryServiceImplTest {

    private final MarkdownSummaryServiceImpl service = new MarkdownSummaryServiceImpl();

    @Test
    void parseMarkdownSummaryResponse_successEnvelope_returnsContent() {
        JSONObject obj = new JSONObject();
        obj.set("code", 200);
        obj.set("msg", "success");
        obj.set("data", "# Summary\n- Task 1");
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertEquals("# Summary\n- Task 1", result);
    }

    @Test
    void parseMarkdownSummaryResponse_nonSuccessEnvelope_returnsNull() {
        JSONObject obj = new JSONObject();
        obj.set("code", 500);
        obj.set("msg", "internal error");
        obj.set("data", null);
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertNull(result);
    }

    @Test
    void parseMarkdownSummaryResponse_missingData_returnsNull() {
        JSONObject obj = new JSONObject();
        obj.set("code", 200);
        obj.set("msg", "success");
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertNull(result);
    }

    @Test
    void parseMarkdownSummaryResponse_blankData_returnsNull() {
        JSONObject obj = new JSONObject();
        obj.set("code", 200);
        obj.set("msg", "success");
        obj.set("data", "   ");
        String result = service.parseMarkdownSummaryResponse(obj.toString());
        assertNull(result);
    }

    @Test
    void parseMarkdownSummaryResponse_nullOrEmptyInput_returnsNull() {
        assertNull(service.parseMarkdownSummaryResponse(null));
        assertNull(service.parseMarkdownSummaryResponse(""));
        assertNull(service.parseMarkdownSummaryResponse("   "));
    }
}
