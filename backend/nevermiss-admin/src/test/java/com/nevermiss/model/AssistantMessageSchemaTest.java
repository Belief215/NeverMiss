package com.nevermiss.model;

import com.nevermiss.model.entity.AssistantMessage;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Guards the assistant message schema against silent entity/DDL drift.
 *
 * The thinking-chain columns were added for the streaming reasoning feature; if
 * one side is renamed or dropped, persistence would fail at runtime rather than
 * at build time.
 */
class AssistantMessageSchemaTest {

    @Test
    void entityExposesReasoningColumns() throws NoSuchFieldException {
        assertEquals(String.class, AssistantMessage.class.getDeclaredField("reasoning").getType());
        assertEquals(Integer.class, AssistantMessage.class.getDeclaredField("thinkingDurationMs").getType());
    }

    @Test
    void initSqlContainsReasoningColumns() throws IOException {
        String initSql = Files.readString(Path.of("init.sql"));

        assertTrue(initSql.contains("CREATE TABLE `assistant_message`"));
        assertTrue(initSql.contains("`reasoning` longtext"));
        assertTrue(initSql.contains("`thinking_duration_ms` int(11)"));
    }

    @Test
    void initSqlReasoningColumnsLiveOnAssistantMessage() throws IOException {
        String initSql = Files.readString(Path.of("init.sql"));

        // Scoped check: the columns must be inside the assistant_message block,
        // not merely present somewhere in the file.
        int start = initSql.indexOf("CREATE TABLE `assistant_message`");
        int end = initSql.indexOf("ENGINE=InnoDB", start);
        String block = initSql.substring(start, end);

        assertTrue(block.contains("`reasoning` longtext"));
        assertTrue(block.contains("`thinking_duration_ms` int(11)"));
    }
}
