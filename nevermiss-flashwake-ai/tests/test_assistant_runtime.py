import unittest
import dataclasses
from dataclasses import dataclass

from providers.base import AssistantTurn, ChatMessage, ChatProvider, ProviderConfig, ToolCallRequest
from runtimes.assistant.runtime import AssistantBudgetError, AssistantLimits, AssistantRuntime
from runtimes.assistant.tools import TOOL_SPECS, ToolError, known_tool_names
from schemas.assistant import AssistantChatRequestDTO


class FakeProvider(ChatProvider):
    """Scripted provider: returns queued turns in order."""

    def __init__(self, turns):
        self._turns = list(turns)

    def complete(self, messages, config):
        return ""

    def complete_with_tools(self, messages, tools, config):
        if not self._turns:
            return AssistantTurn(content="done")
        return self._turns.pop(0)


def request(**overrides):
    payload = {"accountId": 1, "groupIds": [10], "messages": [{"role": "user", "content": "今天有哪些任务？"}]}
    # referenceFileId 由调用方按需覆盖（见 DocumentProposalTest）
    payload.update(overrides)
    return AssistantChatRequestDTO.model_validate(payload)


class ToolWhitelistTest(unittest.TestCase):
    def test_whitelist_contains_only_read_only_tools(self):
        # 白名单是安全控制：任何新增都必须在此显式登记，避免被静默扩大。
        self.assertEqual(
            set(known_tool_names()),
            {
                "query_tasks",
                "query_files",
                "query_insights",
                "get_task_context",
                # 文档模板结构读取（只读，无 fileId 参数，模板来自请求作用域）
                "read_document_structure",
                # 文档提案（无 I/O、无副作用，只校验并回传模型意图）
                "propose_document",
            },
        )

    def test_no_write_tool_names_registered(self):
        forbidden = ("create", "update", "delete", "archive", "send", "write", "receive")
        for name in known_tool_names():
            for word in forbidden:
                self.assertNotIn(word, name, f"write-like tool registered: {name}")

    def test_all_tool_schemas_are_openai_functions(self):
        for spec in TOOL_SPECS.values():
            schema = spec.to_openai_schema()
            self.assertEqual(schema["type"], "function")
            self.assertIn("parameters", schema["function"])


class DocumentProposalTest(unittest.TestCase):
    """文档提案的校验（见 docs/specs/Assistant_Document_Generation.md 6.2 / 6.4）。

    本工具不产生任何副作用：只校验并回传模型的结构化意图，
    真正生成由 Java 在用户确认后执行。
    """

    def setUp(self):
        self.req = request(referenceFileIds=["2076306954909630465"])

    def test_generate_proposal_is_accepted(self):
        from runtimes.assistant.tools import _tool_propose_document

        records = _tool_propose_document(
            self.req,
            action="generate_document",
            output_kind="docx",
            file_name="报价单.docx",
            content={"paragraphs": [{"index": 1, "text": "客户：X公司"}]},
        )
        self.assertEqual(1, len(records))
        self.assertEqual("generate_document", records[0]["action"])
        self.assertEqual("docx", records[0]["outputKind"])

    def test_reference_id_comes_from_request_scope_not_arguments(self):
        """模型无法指定文件：工具没有 fileId 参数，值只能来自请求作用域。"""
        from runtimes.assistant.tools import _tool_propose_document

        records = _tool_propose_document(
            self.req, action="generate_document", output_kind="docx", content={},
        )
        self.assertEqual("2076306954909630465", records[0]["referenceFileId"])

    def test_rejects_when_no_reference_file_attached(self):
        from runtimes.assistant.tools import _tool_propose_document

        with self.assertRaises(ToolError):
            _tool_propose_document(
                request(), action="generate_document", output_kind="docx", content={},
            )

    def test_rejects_generate_without_output_kind(self):
        from runtimes.assistant.tools import _tool_propose_document

        with self.assertRaises(ToolError):
            _tool_propose_document(self.req, action="generate_document", content={})

    def test_rejects_generate_without_content(self):
        from runtimes.assistant.tools import _tool_propose_document

        with self.assertRaises(ToolError):
            _tool_propose_document(
                self.req, action="generate_document", output_kind="docx",
            )

    def test_rejects_convert_without_valid_target(self):
        from runtimes.assistant.tools import _tool_propose_document

        with self.assertRaises(ToolError):
            _tool_propose_document(self.req, action="convert_document")
        with self.assertRaises(ToolError):
            _tool_propose_document(
                self.req, action="convert_document", target_format="exe",
            )

    def test_accepts_convert_with_pdf(self):
        from runtimes.assistant.tools import _tool_propose_document

        records = _tool_propose_document(
            self.req, action="convert_document", target_format="pdf",
        )
        self.assertEqual("pdf", records[0]["targetFormat"])

    def test_rejects_oversized_content(self):
        """列表上限防 prompt/内存膨胀——超限必须在进 Java 之前被拒。"""
        from runtimes.assistant.tools import _tool_propose_document

        oversized = {"paragraphs": [{"index": i, "text": "x"} for i in range(2500)]}
        with self.assertRaises(ToolError):
            _tool_propose_document(
                self.req, action="generate_document", output_kind="docx", content=oversized,
            )

    def test_rejects_unknown_fields(self):
        """extra=forbid：模型不得夹带未定义字段。"""
        from runtimes.assistant.tools import _tool_propose_document

        with self.assertRaises(ToolError):
            _tool_propose_document(
                self.req, action="generate_document", output_kind="docx", content={},
            ) if False else _tool_propose_document(
                self.req,
                action="generate_document",
                output_kind="docx",
                content={"paragraphs": [{"index": 0, "text": "x", "evil": "y"}]},
            )

    def test_extra_argument_reports_allowed_parameters(self):
        """多传字段必须给出可诊断原因。

        回归：该场景曾抛 TypeError 逃出校验，被统一包装成含糊的
        "tool execution failed"，既无法自查也让模型无法纠正。
        """
        from runtimes.assistant.tools import execute_tool

        # 必须经 execute_tool：TypeError 的包装发生在此层，
        # 直接调 handler 会绕过它（那样测的就不是真实路径）
        with self.assertRaises(ToolError) as ctx:
            execute_tool(
                "propose_document",
                {"action": "generate_document", "output_kind": "docx",
                 "content": {}, "reason": "因为"},
                self.req,
            )
        message = str(ctx.exception)
        self.assertIn("unexpected keyword", message)
        self.assertIn("allowed parameters", message)

    def test_malformed_content_reports_field_path(self):
        """字段级原因：模型据此可自我纠正，而非反复重试同样的错误形状。"""
        from runtimes.assistant.tools import _tool_propose_document

        with self.assertRaises(ToolError) as ctx:
            _tool_propose_document(
                self.req, action="generate_document", output_kind="docx",
                content={"paragraphs": [{"index": 1, "text": "x", "extra": 1}]},
            )
        self.assertIn("content.paragraphs", str(ctx.exception))

    def test_invalid_action_reports_expected_values(self):
        from runtimes.assistant.tools import _tool_propose_document

        with self.assertRaises(ToolError) as ctx:
            _tool_propose_document(self.req, action="do_something", content={})
        self.assertIn("generate_document", str(ctx.exception))

    def test_proposal_surfaces_as_event(self):
        """工具结果应被提升为 document_proposal 事件（无副作用）。"""
        from runtimes.assistant.runtime import AssistantRunResult
        from runtimes.assistant.runtime import AssistantRuntime
        from schemas.assistant import DocumentProposalEvent

        result = AssistantRunResult()
        records = [{
            "action": "generate_document",
            "referenceFileId": "1",
            "outputKind": "docx",
            "fileName": "a.docx",
            "content": {"paragraphs": [], "tables": []},
            "targetFormat": None,
        }]
        AssistantRuntime._collect_document_proposal("propose_document", records, result)
        self.assertEqual(1, len(result.events))
        self.assertIsInstance(result.events[0], DocumentProposalEvent)

    def test_malformed_proposal_does_not_abort_turn(self):
        from runtimes.assistant.runtime import AssistantRunResult, AssistantRuntime

        result = AssistantRunResult()
        AssistantRuntime._collect_document_proposal(
            "propose_document", [{"action": "bogus"}], result,
        )
        self.assertEqual(0, len(result.events))


class AssistantRuntimeTest(unittest.TestCase):
    def _runtime(self, provider, **kwargs):
        executor = kwargs.pop("executor", lambda name, args, req: [{"id": "1", "title": "任务A"}])
        return AssistantRuntime(provider, tool_executor=executor, **kwargs)

    def test_direct_answer_without_tools(self):
        provider = FakeProvider([AssistantTurn(content="今天没有待办。")])
        result = self._runtime(provider).execute(request())
        types = [e.type for e in result.events]
        self.assertIn("text", types)
        self.assertEqual(result.turns, 1)

    def test_no_thinking_event_when_model_has_no_reasoning(self):
        provider = FakeProvider([AssistantTurn(content="直接回答")])
        result = self._runtime(provider).execute(request())
        self.assertNotIn("thinking", [e.type for e in result.events])

    def test_thinking_event_uses_real_reasoning_text(self):
        provider = FakeProvider([
            AssistantTurn(content="回答", reasoning="这是我的真实思考过程。"),
        ])
        result = self._runtime(provider).execute(request())
        thinking = next(e for e in result.events if e.type == "thinking")
        self.assertEqual(thinking.text, "这是我的真实思考过程。")

    def test_reasoning_accumulates_across_tool_turns(self):
        provider = FakeProvider([
            AssistantTurn(reasoning="第一步：需要查任务。",
                          tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")]),
            AssistantTurn(content="结论", reasoning="第二步：根据结果作答。"),
        ])
        result = self._runtime(provider).execute(request())
        thinking = next(e for e in result.events if e.type == "thinking")
        self.assertIn("第一步", thinking.text)
        self.assertIn("第二步", thinking.text)

    def test_tool_then_answer_emits_events(self):
        provider = FakeProvider([
            AssistantTurn(tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")]),
            AssistantTurn(content="今天有 1 项任务。"),
        ])
        result = self._runtime(provider).execute(request())
        types = [e.type for e in result.events]
        self.assertIn("tool_call", types)
        self.assertIn("text", types)
        tool_event = next(e for e in result.events if e.type == "tool_call")
        self.assertEqual(tool_event.status, "success")
        self.assertEqual(tool_event.label, "查询任务")
        self.assertEqual(result.citations[0].type, "task")
        self.assertIsNone(result.citations[0].source)

    def test_citations_only_assign_source_for_files(self):
        provider = FakeProvider([
            AssistantTurn(tool_calls=[
                ToolCallRequest(id="c1", name="query_tasks", arguments="{}"),
                ToolCallRequest(id="c2", name="query_insights", arguments="{}"),
                ToolCallRequest(id="c3", name="query_files", arguments="{}"),
            ]),
            AssistantTurn(content="汇总完成。"),
        ])
        result = self._runtime(provider).execute(request())
        by_type = {c.type: c for c in result.citations}
        self.assertIn("task", by_type)
        self.assertIsNone(by_type["task"].source)
        if "insight" in by_type:
            self.assertIsNone(by_type["insight"].source)
        if "file" in by_type:
            self.assertEqual(by_type["file"].source, "GROUP")

    def test_unknown_tool_from_model_is_rejected(self):
        provider = FakeProvider([
            AssistantTurn(tool_calls=[ToolCallRequest(id="c1", name="write_task", arguments="{}")]),
        ])
        with self.assertRaises(ToolError):
            self._runtime(provider).execute(request())

    def test_tool_call_budget_is_enforced(self):
        calls = [ToolCallRequest(id=f"c{i}", name="query_tasks", arguments="{}") for i in range(4)]
        provider = FakeProvider([
            AssistantTurn(tool_calls=calls),
            AssistantTurn(tool_calls=calls),
            AssistantTurn(content="done"),
        ])
        runtime = self._runtime(provider, limits=AssistantLimits(max_turns=5, max_tool_calls=3))
        with self.assertRaises(AssistantBudgetError):
            runtime.execute(request())

    def test_turn_budget_is_enforced(self):
        provider = FakeProvider([
            AssistantTurn(tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")])
            for _ in range(5)
        ])
        runtime = self._runtime(provider, limits=AssistantLimits(max_turns=2, max_tool_calls=10))
        with self.assertRaises(AssistantBudgetError):
            runtime.execute(request())

    def test_history_budget_is_enforced(self):
        many = [{"role": "user", "content": "q"}] * 30
        with self.assertRaises(AssistantBudgetError):
            self._runtime(FakeProvider([])).execute(request(messages=many))

    def test_question_length_budget_is_enforced(self):
        long_q = [{"role": "user", "content": "x" * 5000}]
        with self.assertRaises(AssistantBudgetError):
            self._runtime(FakeProvider([])).execute(request(messages=long_q))

    def test_empty_question_is_rejected(self):
        with self.assertRaises(AssistantBudgetError):
            self._runtime(FakeProvider([])).execute(request(messages=[{"role": "user", "content": "  "}]))

    def test_tool_failure_degrades_instead_of_aborting(self):
        """A failing tool must not kill the conversation: the model still answers."""

        def failing_executor(name, args, req):
            raise ToolError("boom")

        provider = FakeProvider([
            AssistantTurn(tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")]),
            AssistantTurn(content="查询失败了，但我仍然可以回答。", reasoning="工具出错，直接说明情况。"),
        ])
        runtime = AssistantRuntime(provider, tool_executor=failing_executor)
        result = runtime.execute(request())

        tool_events = [e for e in result.events if e.type == "tool_call"]
        self.assertEqual(1, len(tool_events))
        self.assertEqual("failed", tool_events[0].status)
        # The turn continues and a final answer is produced.
        self.assertIn("text", [e.type for e in result.events])


class ToolReasoningEchoTest(unittest.TestCase):
    """Regression: the assistant turn that issues a tool call must repeat its
    `reasoning_content` on the follow-up request.

    DeepSeek thinking mode answers a dropped reasoning with HTTP 400
    ("The `reasoning_content` in the thinking mode must be passed back to the
    API"), which surfaced to users as a generic "execution failed" bubble right
    after three successful tool calls. The failure only appears from the second
    model call onwards, so a single-turn test cannot catch it.
    """

    def _recording_provider(self):
        seen = {}

        class RecordingProvider(ChatProvider):
            def __init__(self):
                self._turns = [
                    AssistantTurn(
                        tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")],
                        reasoning="先查任务，再决定要不要继续。",
                    ),
                    AssistantTurn(content="共 8 条任务。"),
                ]

            def complete(self, messages, config):
                return ""

            def complete_with_tools(self, messages, tools, config):
                seen["messages"] = list(messages)
                return self._turns.pop(0)

        return RecordingProvider(), seen

    def test_reasoning_is_echoed_on_the_follow_up_turn(self):
        provider, seen = self._recording_provider()
        runtime = AssistantRuntime(provider, tool_executor=lambda n, a, r: [{"id": "1", "title": "任务A"}])
        runtime.execute(request())

        assistant_with_tools = [
            m for m in seen["messages"] if m.tool_calls
        ]
        self.assertTrue(assistant_with_tools, "the assistant tool-call turn must be in the conversation")
        self.assertEqual(
            "先查任务，再决定要不要继续。",
            assistant_with_tools[0].reasoning_content,
            "reasoning_content must be echoed back or DeepSeek rejects the request",
        )

    def test_payload_carries_reasoning_content_only_when_present(self):
        from providers.deepseek import DeepSeekProvider

        with_reasoning = DeepSeekProvider._build_payload([
            ChatMessage(role="assistant", content="", tool_calls=[{"id": "c1"}],
                        reasoning_content="思考内容"),
        ])
        self.assertEqual("思考内容", with_reasoning[0]["reasoning_content"])

        without_reasoning = DeepSeekProvider._build_payload([ChatMessage(role="user", content="hi")])
        self.assertNotIn("reasoning_content", without_reasoning[0])

    def test_streaming_path_also_echoes_reasoning(self):
        seen = {}

        class RealStreaming(ChatProvider):
            def __init__(self):
                self._turns = [
                    AssistantTurn(
                        tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")],
                        reasoning="流式下的推理内容。",
                    ),
                    AssistantTurn(content="完成。"),
                ]

            def complete(self, messages, config):
                return ""

            def complete_with_tools(self, messages, tools, config):
                return self._turns.pop(0)

            def stream_turn(self, messages, tools, config):
                from providers.base import StreamDelta

                seen["messages"] = list(messages)
                turn = self.complete_with_tools(messages, tools, config)
                if turn.reasoning:
                    yield StreamDelta(reasoning=turn.reasoning)
                if turn.content:
                    yield StreamDelta(content=turn.content)
                yield StreamDelta(tool_calls=list(turn.tool_calls))

        runtime = AssistantRuntime(RealStreaming(),
                                   tool_executor=lambda n, a, r: [{"id": "1", "title": "任务A"}])
        for _ in runtime.execute_stream(request()):
            pass

        tool_turns = [m for m in seen["messages"] if m.tool_calls]
        self.assertTrue(tool_turns)
        self.assertEqual("流式下的推理内容。", tool_turns[0].reasoning_content)

    def test_parallel_tool_calls_append_single_assistant_turn_and_single_reasoning(self):
        """回归：同一轮并行调用多个工具必须拼成 1 条 assistant 消息 + N 条 tool 消息。"""
        seen = {}

        class ParallelProvider(ChatProvider):
            def __init__(self):
                self._turns = [
                    AssistantTurn(
                        reasoning="一次并行查任务、文件和洞察。",
                        tool_calls=[
                            ToolCallRequest(id="c1", name="query_tasks", arguments="{}"),
                            ToolCallRequest(id="c2", name="query_files", arguments="{}"),
                            ToolCallRequest(id="c3", name="query_insights", arguments="{}"),
                        ],
                    ),
                    AssistantTurn(content="已汇总全部结果。"),
                ]

            def complete(self, messages, config):
                return ""

            def complete_with_tools(self, messages, tools, config):
                seen["messages"] = list(messages)
                return self._turns.pop(0)

        runtime = AssistantRuntime(
            ParallelProvider(),
            tool_executor=lambda n, a, r: [{"id": "1", "title": f"{n}-项"}],
        )
        runtime.execute(request())

        assistant_tool_msgs = [m for m in seen["messages"] if m.role == "assistant" and m.tool_calls]
        tool_result_msgs = [m for m in seen["messages"] if m.role == "tool"]
        self.assertEqual(len(assistant_tool_msgs), 1)
        self.assertEqual(len(assistant_tool_msgs[0].tool_calls), 3)
        self.assertEqual(assistant_tool_msgs[0].reasoning_content, "一次并行查任务、文件和洞察。")
        self.assertEqual([m.tool_call_id for m in tool_result_msgs], ["c1", "c2", "c3"])

    def test_document_tool_labels_summaries_and_citation_dedup_and_budgets(self):
        from runtimes.assistant.tools import execute_tool

        turns = [
            AssistantTurn(tool_calls=[
                ToolCallRequest(id="c1", name="query_tasks", arguments="{}"),
                ToolCallRequest(id="c2", name="query_tasks", arguments="{}"),
            ]),
            AssistantTurn(tool_calls=[
                ToolCallRequest(
                    id="c3",
                    name="propose_document",
                    arguments='{"action":"create_document","output_kind":"docx",'
                              '"file_name":"周报.docx","create_content":{"title":"周报",'
                              '"sections":[{"body":"本周进展"}]}}',
                ),
            ]),
            AssistantTurn(content="方案已就绪。"),
        ]

        def mixed_executor(name, args, req):
            if name == "propose_document":
                return execute_tool(name, args, req)
            return [{"id": "42", "title": "核心任务"}]

        result = AssistantRuntime(FakeProvider(turns), tool_executor=mixed_executor).execute(request())
        # Repeated query_tasks for the same item produces one deduplicated citation.
        self.assertEqual(len(result.citations), 1)
        self.assertEqual(result.citations[0].id, "42")

        proposal_tool_event = next(
            e for e in result.events if e.type == "tool_call" and e.tool == "propose_document"
        )
        self.assertEqual(proposal_tool_event.label, "生成文档提案")
        self.assertEqual(proposal_tool_event.summary, "已生成文档方案，等待确认")

        # Total history character budget is enforced even if each single message <= 4000 chars.
        big_history = [{"role": "user", "content": "a" * 3500} for _ in range(10)]
        with self.assertRaises(AssistantBudgetError):
            AssistantRuntime(FakeProvider([])).execute(request(messages=big_history))

        # Wall-clock duration budget fails closed.
        with self.assertRaises(AssistantBudgetError):
            AssistantRuntime(
                FakeProvider([AssistantTurn(content="ok")]),
                limits=AssistantLimits(max_duration_seconds=-1.0),
            ).execute(request())

    def test_intermediate_tool_turn_text_matches_between_stream_and_buffered(self):
        turns = [
            AssistantTurn(
                content="我先帮你查一下当前任务。",
                tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")],
            ),
            AssistantTurn(content="共找到 1 条任务。"),
        ]
        captured = collect_stream(
            AssistantRuntime(StreamingFakeProvider(turns), tool_executor=lambda n, a, r: [{"id": "1", "title": "A"}]),
            request(),
        )
        buffered = AssistantRuntime(
            FakeProvider(turns), tool_executor=lambda n, a, r: [{"id": "1", "title": "A"}]
        ).execute(request())
        self.assertIn("我先帮你查一下当前任务。", captured.done_text)
        self.assertIn("共找到 1 条任务。", captured.done_text)
        self.assertEqual(_semantic_text(buffered), captured.done_text)
        self.assertEqual(_squash(_semantic_text(buffered)), _squash(captured.text))


class AssistantRouteTest(unittest.TestCase):
    def tearDown(self):
        from api.routes import assistant as route

        route.set_runtime(None)

    def test_route_returns_success_envelope(self):
        import asyncio

        from api.routes import assistant as route
        from runtimes.assistant.runtime import AssistantRunResult
        from schemas.assistant import TextEvent

        class StubRuntime:
            def execute(self, req):
                result = AssistantRunResult(model="stub", turns=1)
                result.events.append(TextEvent(content="ok"))
                return result

        route.set_runtime(StubRuntime())
        response = asyncio.run(route.assistant_chat(request()))

        self.assertEqual(response.code, 200)
        self.assertEqual(response.data["events"][0]["type"], "text")
        self.assertEqual(response.data["turns"], 1)

    def test_route_returns_error_envelope_on_budget(self):
        import asyncio

        from api.routes import assistant as route

        class RejectingRuntime:
            def execute(self, req):
                raise AssistantBudgetError("too many turns")

        route.set_runtime(RejectingRuntime())
        response = asyncio.run(route.assistant_chat(request()))

        self.assertEqual(response.code, 500)
        self.assertNotIn("too many turns", response.msg)


class StreamingFakeProvider(FakeProvider):
    """Provider that really streams, delivering text and tool calls fragmented.

    Mirrors how DeepSeek splits `tool_calls` across deltas, so the equivalence
    tests exercise the same fragmentation the real provider produces.
    """

    def __init__(self, turns, chunks=3):
        super().__init__(turns)
        self._chunks = chunks

    def stream_turn(self, messages, tools, config):
        from providers.base import StreamDelta

        turn = self.complete_with_tools(messages, tools, config)

        for piece in _split(turn.reasoning, self._chunks):
            yield StreamDelta(reasoning=piece)
        for piece in _split(turn.content, self._chunks):
            yield StreamDelta(content=piece)
        yield StreamDelta(tool_calls=list(turn.tool_calls))


def _split(text, parts):
    if not text:
        return []
    size = max(1, len(text) // parts)
    return [text[i:i + size] for i in range(0, len(text), size)]


def collect_stream(runtime, req):
    """Drain a streaming run, capturing deltas and the authoritative done payload.

    Deltas matter on their own: the UI renders them live, so a delta that
    disagrees with the stored result would show the user one text while history
    later shows another. `kinds` alone would not catch that.
    """
    from api.routes.assistant import _accumulated_reasoning, _accumulated_text

    result = None
    kinds = []
    reasoning_deltas = []
    text_deltas = []
    collected = []
    for chunk in runtime.execute_stream(req):
        collected.append(chunk)
        kinds.append(chunk.kind)
        if chunk.kind == "thinking_delta":
            reasoning_deltas.append(chunk.data.get("text", ""))
        elif chunk.kind == "text_delta":
            text_deltas.append(chunk.data.get("content", ""))
        elif chunk.kind == "done":
            result = chunk.result
    return StreamCapture(
        result=result,
        kinds=kinds,
        reasoning="".join(reasoning_deltas),
        text="".join(text_deltas),
        done_reasoning=_accumulated_reasoning(result) if result else "",
        done_text=_accumulated_text(result) if result else "",
        chunks=collected,
    )


@dataclass
class StreamCapture:
    result: object
    kinds: list
    reasoning: str
    text: str
    done_reasoning: str
    done_text: str
    # 保留原始 chunk：仅靠 kinds 无法断言事件负载（如提案内容）
    chunks: list = dataclasses.field(default_factory=list)


def _semantic(event):
    """Event payload without wall-clock-only fields."""
    data = event.model_dump()
    data.pop("durationMs", None)
    return data


def _semantic_reasoning(result):
    for event in result.events:
        if getattr(event, "type", None) == "thinking":
            return event.text or ""
    return ""


def _semantic_text(result):
    return "".join(
        event.content or ""
        for event in result.events
        if getattr(event, "type", None) == "text"
    )


def _squash(text):
    """Collapse all whitespace runs, for comparing live deltas with stored text."""
    return "".join(text.split())


class StreamEquivalenceTest(unittest.TestCase):
    """L3: streaming and non-streaming paths must agree event-for-event.

    Streaming is a separate code path; without this assertion a fragmented
    tool call or a dropped reasoning fragment would fail silently at runtime.
    """

    def _runtime(self, provider, **kwargs):
        executor = kwargs.pop("executor", lambda name, args, req: [{"id": "1", "title": "任务A"}])
        return AssistantRuntime(provider, tool_executor=executor, **kwargs)

    def _assert_equivalent(self, turns, **kwargs):
        captured = collect_stream(self._runtime(StreamingFakeProvider(turns), **kwargs), request())
        buffered = self._runtime(FakeProvider(turns), **kwargs).execute(request())

        streamed = captured.result
        self.assertIsNotNone(streamed, "streaming run must terminate with a done chunk")
        self.assertEqual([e.type for e in buffered.events], [e.type for e in streamed.events])
        # `durationMs` is wall-clock and differs between two runs; it is not part
        # of the semantic contract, so it is normalised out of the comparison.
        self.assertEqual(
            [_semantic(e) for e in buffered.events],
            [_semantic(e) for e in streamed.events],
        )
        self.assertEqual(
            [c.model_dump() for c in buffered.citations],
            [c.model_dump() for c in streamed.citations],
        )
        # The terminal payload is authoritative: the UI finalises from it and it
        # is what gets persisted, so it must match history byte-for-byte.
        self.assertEqual(_semantic_reasoning(buffered), captured.done_reasoning)
        self.assertEqual(_semantic_text(buffered), captured.done_text)
        # Live deltas drive the animation. They are compared ignoring whitespace
        # only: per-turn stripping and the blank-line join between reasoning parts
        # happen at turn boundaries, which a progressive stream cannot retroactively
        # rewrite. Content and order must still match, and the exact formatting is
        # guaranteed by the `done` payload asserted above.
        self.assertEqual(_squash(_semantic_reasoning(buffered)), _squash(captured.reasoning))
        self.assertEqual(_squash(_semantic_text(buffered)), _squash(captured.text))
        return captured

    def test_streamed_deltas_match_accumulated_result(self):
        long_reasoning = "逐步推理：" + "需要核对任务与文件。" * 4
        captured = self._assert_equivalent([
            AssistantTurn(content="最终回答内容", reasoning=long_reasoning),
        ])
        self.assertEqual(long_reasoning, captured.reasoning)
        self.assertEqual("最终回答内容", captured.text)

    def test_direct_answer_is_equivalent(self):
        streamed = self._assert_equivalent([
            AssistantTurn(content="今天没有待办。", reasoning="用户问任务，先看结果。"),
        ]).result
        thinking = next(e for e in streamed.events if e.type == "thinking")
        self.assertEqual(thinking.text, "用户问任务，先看结果。")

    def test_fragmented_reasoning_is_reassembled_exactly(self):
        long_reasoning = "第一步：需要查询今天的任务。" * 6
        captured = self._assert_equivalent([
            AssistantTurn(content="回答", reasoning=long_reasoning),
        ])
        streamed, kinds = captured.result, captured.kinds
        thinking = next(e for e in streamed.events if e.type == "thinking")
        self.assertEqual(thinking.text, long_reasoning)
        # Proves it really streamed rather than arriving in one piece.
        self.assertGreater(len([k for k in kinds if k == "thinking_delta"]), 1)

    def test_fragmented_tool_call_is_reassembled_exactly(self):
        turns = [
            AssistantTurn(reasoning="先查任务。",
                          tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments='{"limit": 5}')]),
            AssistantTurn(content="今天有 1 项任务。", reasoning="根据结果作答。"),
        ]
        captured = self._assert_equivalent(turns)
        streamed, kinds = captured.result, captured.kinds

        tool_event = next(e for e in streamed.events if e.type == "tool_call")
        self.assertEqual(tool_event.tool, "query_tasks")
        self.assertEqual(tool_event.status, "success")
        self.assertIn("tool_call", kinds)
        self.assertEqual([c.type for c in streamed.citations], ["task"])

    def test_reasoning_accumulates_across_tool_turns_in_stream(self):
        turns = [
            AssistantTurn(reasoning="第一步：查任务。",
                          tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")]),
            AssistantTurn(content="结论", reasoning="第二步：作答。"),
        ]
        streamed = self._assert_equivalent(turns).result
        thinking = next(e for e in streamed.events if e.type == "thinking")
        self.assertIn("第一步", thinking.text)
        self.assertIn("第二步", thinking.text)

    def test_no_thinking_event_when_model_has_no_reasoning(self):
        streamed = self._assert_equivalent([AssistantTurn(content="直接回答")]).result
        self.assertNotIn("thinking", [e.type for e in streamed.events])

    def test_failed_tool_degrades_in_stream_too(self):
        def failing_executor(name, args, req):
            raise ToolError("boom")

        turns = [
            AssistantTurn(tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")]),
            AssistantTurn(content="查询失败了。", reasoning="工具出错。"),
        ]
        streamed = self._assert_equivalent(turns, executor=failing_executor).result
        tool_event = next(e for e in streamed.events if e.type == "tool_call")
        self.assertEqual("failed", tool_event.status)

    def test_proposal_streams_as_its_own_event(self):
        """回归：提案事件曾被当作工具事件序列化而抛 AttributeError。

        流式循环原先对 `_run_single_tool` 新增的每个事件都按 tool_call 处理，
        但该函数现在也可能追加 DocumentProposalEvent——它没有 tool/label 属性，
        导致 AttributeError，用户看到"AI assistant execution failed"。
        """
        turns = [
            AssistantTurn(tool_calls=[ToolCallRequest(
                id="c1", name="propose_document",
                arguments='{"action":"generate_document","output_kind":"docx",'
                          '"file_name":"a.docx","content":{"paragraphs":[]}}',
            )]),
            AssistantTurn(content="方案已给出。", reasoning="已提方案。"),
        ]
        # 必须用真实 execute_tool：默认 executor 返回任务数据，不会产出提案
        from runtimes.assistant.tools import execute_tool

        captured = collect_stream(
            self._runtime(StreamingFakeProvider(turns), executor=execute_tool),
            request(referenceFileIds=["999"]),
        )

        # 提案必须以自己的事件类型出现，而不是混进 tool_call
        self.assertIn("document_proposal", captured.kinds,
                      f"实际事件序列: {captured.kinds}")
        proposal_chunk = next(
            c for c in captured.chunks if c.kind == "document_proposal")
        self.assertEqual("generate_document", proposal_chunk.data.get("action"))

    def test_proposal_is_not_serialised_as_tool_call(self):
        """工具事件与提案事件必须分开：混用会在前端渲染出错误的工具条目。"""
        turns = [
            AssistantTurn(tool_calls=[ToolCallRequest(
                id="c1", name="propose_document",
                arguments='{"action":"generate_document","output_kind":"docx",'
                          '"file_name":"a.docx","content":{"paragraphs":[]}}',
            )]),
            AssistantTurn(content="ok", reasoning="r"),
        ]
        from runtimes.assistant.tools import execute_tool

        captured = collect_stream(
            self._runtime(StreamingFakeProvider(turns), executor=execute_tool),
            request(referenceFileIds=["999"]),
        )
        tool_calls = [c for c in captured.chunks if c.kind == "tool_call"]
        # 提案工具仍会产生一条 tool_call（工具自身状态），但不含提案负载
        for chunk in tool_calls:
            self.assertNotIn("outputKind", chunk.data)

    def test_stream_emits_exactly_one_terminal_chunk(self):
        captured = collect_stream(
            self._runtime(StreamingFakeProvider([AssistantTurn(content="ok")])), request())
        self.assertEqual(1, captured.kinds.count("done"))

    def test_stream_enforces_turn_budget(self):
        provider = StreamingFakeProvider([
            AssistantTurn(tool_calls=[ToolCallRequest(id="c1", name="query_tasks", arguments="{}")])
            for _ in range(5)
        ])
        runtime = self._runtime(provider, limits=AssistantLimits(max_turns=2, max_tool_calls=10))
        with self.assertRaises(AssistantBudgetError):
            collect_stream(runtime, request())

    def test_stream_enforces_tool_budget(self):
        calls = [ToolCallRequest(id=f"c{i}", name="query_tasks", arguments="{}") for i in range(4)]
        provider = StreamingFakeProvider([
            AssistantTurn(tool_calls=calls),
            AssistantTurn(content="done"),
        ])
        runtime = self._runtime(provider, limits=AssistantLimits(max_turns=5, max_tool_calls=3))
        with self.assertRaises(AssistantBudgetError):
            collect_stream(runtime, request())


class AssistantStreamRouteTest(unittest.TestCase):
    def tearDown(self):
        from api.routes import assistant as route

        route.set_runtime(None)

    def _drain(self, runtime):
        import asyncio

        from api.routes import assistant as route

        route.set_runtime(runtime)
        response = asyncio.run(route.assistant_chat_stream(request()))

        async def collect():
            # Starlette wraps a sync generator into an async one.
            return "".join([chunk async for chunk in response.body_iterator])

        return asyncio.run(collect())

    def test_stream_route_emits_sse_frames(self):
        provider = StreamingFakeProvider([
            AssistantTurn(content="今天有 1 项任务。", reasoning="先看任务。"),
        ])
        executor = lambda name, args, req: [{"id": "1", "title": "任务A"}]
        body = self._drain(AssistantRuntime(provider, tool_executor=executor))

        self.assertIn("event: thinking_delta", body)
        self.assertIn("event: text_delta", body)
        self.assertIn("event: done", body)
        # Exactly one terminal event.
        self.assertEqual(1, body.count("event: done"))
        self.assertNotIn("event: error", body)

    def test_stream_route_done_carries_accumulated_payload(self):
        import json

        provider = StreamingFakeProvider([
            AssistantTurn(content="完整回答", reasoning="完整思考"),
        ])
        executor = lambda name, args, req: [{"id": "1", "title": "任务A"}]
        body = self._drain(AssistantRuntime(provider, tool_executor=executor))

        frame = body.split("event: done\ndata: ", 1)[1].split("\n\n", 1)[0]
        payload = json.loads(frame)
        self.assertEqual("完整回答", payload["text"])
        self.assertEqual("完整思考", payload["reasoning"])

    def test_stream_route_reports_error_without_leaking_internals(self):
        class RejectingRuntime:
            def execute_stream(self, req):
                raise AssistantBudgetError("too many turns")

        body = self._drain(RejectingRuntime())

        self.assertIn("event: error", body)
        self.assertNotIn("too many turns", body)
        self.assertNotIn("event: done", body)

    def test_stream_route_fails_fast_when_concurrency_saturated(self):
        import threading
        from unittest.mock import patch
        from api.routes import assistant as route

        sem = threading.BoundedSemaphore(1)
        sem.acquire()
        try:
            with patch.object(route, "ASSISTANT_SEMAPHORE", sem), patch.object(
                route, "ASSISTANT_ACQUIRE_TIMEOUT_SECONDS", 0.01
            ):
                body = self._drain(AssistantRuntime(FakeProvider([AssistantTurn(content="ok")])))
            self.assertIn("event: error", body)
            self.assertIn("busy", body)
        finally:
            sem.release()


if __name__ == "__main__":
    unittest.main()
