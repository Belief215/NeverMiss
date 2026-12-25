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

    private static final Path BASELINE_MIGRATION =
            Path.of("src/main/resources/db/migration/V1__baseline_schema.sql");

    @Test
    void baselineSchemaContainsReasoningColumns() throws IOException {
        String schemaSql = Files.readString(BASELINE_MIGRATION);

        assertTrue(schemaSql.contains("CREATE TABLE `assistant_message`"));
        assertTrue(schemaSql.contains("`reasoning` longtext"));
        assertTrue(schemaSql.contains("`thinking_duration_ms` int(11)"));
    }

    @Test
    void baselineSchemaReasoningColumnsLiveOnAssistantMessage() throws IOException {
        String schemaSql = Files.readString(BASELINE_MIGRATION);

        // Scoped check: the columns must be inside the assistant_message block,
        // not merely present somewhere in the file.
        int start = schemaSql.indexOf("CREATE TABLE `assistant_message`");
        int end = schemaSql.indexOf("ENGINE=InnoDB", start);
        String block = schemaSql.substring(start, end);

        assertTrue(block.contains("`reasoning` longtext"));
        assertTrue(block.contains("`thinking_duration_ms` int(11)"));
    }
}
