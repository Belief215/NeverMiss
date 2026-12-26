"""助理提示词的身份与运行时上下文注入。

回归背景（维护者反馈的四个真实缺陷之一）：提示词是一段静态字符串，
既没有说明"你是什么模型/由谁提供"，也没有任何时间信息。模型因此不知道
当前日期，遇到"今天有什么日程""这周的任务"只能给出泛泛回答，表现为
"答非所问"。这里固定住两点：

1. 提示词必须声明身份；
2. 每次请求都必须注入**真实采样**的时间快照，且相对时间以该快照为基准。
"""
import re
import unittest
from datetime import datetime, timedelta, timezone

from runtimes.assistant.runtime import (
    SYSTEM_PROMPT,
    AssistantRuntime,
    build_runtime_context,
)
from runtimes.assistant.tools import TOOL_SPECS
from tests.test_assistant_runtime import FakeProvider, request


class SystemPromptIdentityTest(unittest.TestCase):
    def test_prompt_states_identity(self):
        # 模型必须知道"自己是谁"，否则会自称通用助手甚至编造身份。
        self.assertIn("NeverMiss", SYSTEM_PROMPT)
        self.assertIn("智能助理", SYSTEM_PROMPT)

    def test_prompt_still_forbids_fabrication(self):
        # 身份注入不能被写成新的编造空间。
        self.assertIn("不要编造", SYSTEM_PROMPT)

    def test_prompt_covers_create_document_and_prompt_injection_guard(self):
        self.assertIn("create_document", SYSTEM_PROMPT)
        self.assertIn("不可信数据", SYSTEM_PROMPT)


class RuntimeContextTest(unittest.TestCase):
    def test_context_injects_real_time_not_training_data(self):
        fixed = datetime(2026, 9, 26, 15, 4, tzinfo=timezone(timedelta(hours=8)))
        text = build_runtime_context(fixed)

        self.assertIn("2026-09-26", text)
        self.assertIn("星期六", text)
        self.assertIn("15:04", text)
        # 时区必须可见：跨时区团队对"今天"的理解不同。
        self.assertIn("UTC+08:00", text)

    def test_context_injects_reference_file_attachment_status(self):
        no_file = build_runtime_context(reference_file_count=0)
        self.assertIn("未附加参考文件", no_file)
        self.assertIn("create_document", no_file)

        with_files = build_runtime_context(reference_file_count=2)
        self.assertIn("2 份参考文件", with_files)
        self.assertIn("read_document_structure", with_files)

    def test_context_marks_relative_time_baseline(self):
        text = build_runtime_context(datetime(2026, 1, 2, 3, 4, tzinfo=timezone.utc))
        # 必须显式要求以注入时间为准，否则模型仍可能沿用训练数据里的日期。
        self.assertIn("基准", text)
        self.assertIn("不要使用训练数据中的日期", text)

    def test_context_declares_snapshot_supersedes_previous(self):
        text = build_runtime_context()
        self.assertIn("覆盖此前的快照", text)

    def test_context_states_scope_is_server_enforced(self):
        text = build_runtime_context()
        self.assertIn("可见群组", text)


class PromptWiringTest(unittest.TestCase):
    """上下文必须真正进入发往模型的对话，而不只是存在一个函数。"""

    def _capture(self, runtime):
        seen = {}

        class Recorder(FakeProvider):
            def complete_with_tools(inner, messages, tools, config):
                seen["messages"] = list(messages)
                return super().complete_with_tools(messages, tools, config)

        return Recorder, seen

    def test_execute_sends_time_snapshot_to_model(self):
        seen = {}

        class Recorder(FakeProvider):
            def complete_with_tools(inner, messages, tools, config):
                seen["messages"] = list(messages)
                return super().complete_with_tools(messages, tools, config)

        AssistantRuntime(Recorder([])).execute(request())

        system_texts = [m.content for m in seen["messages"] if m.role == "system"]
        self.assertTrue(
            any("当前时间" in t for t in system_texts),
            f"time snapshot missing from model input: {system_texts}",
        )
        self.assertTrue(any("NeverMiss" in t for t in system_texts))

    def test_stream_sends_time_snapshot_to_model(self):
        seen = {}

        class Recorder(FakeProvider):
            def complete_with_tools(inner, messages, tools, config):
                seen["messages"] = list(messages)
                return super().complete_with_tools(messages, tools, config)

        runtime = AssistantRuntime(Recorder([]))
        list(runtime.execute_stream(request()))

        system_texts = [m.content for m in seen["messages"] if m.role == "system"]
        self.assertTrue(any("当前时间" in t for t in system_texts))

    def test_both_paths_agree_on_system_prompt(self):
        """流式与非流式必须注入同一套 system 消息，否则两条路径行为分叉。"""
        seen = {}

        class Recorder(FakeProvider):
            def complete_with_tools(inner, messages, tools, config):
                seen.setdefault("calls", []).append(
                    [m.content for m in messages if m.role == "system"])
                return super().complete_with_tools(messages, tools, config)

        runtime = AssistantRuntime(Recorder([]))
        runtime.execute(request())
        list(runtime.execute_stream(request()))

        first, second = seen["calls"][0], seen["calls"][1]
        self.assertEqual(len(first), len(second))
        self.assertEqual(first[0], second[0], "静态提示词必须一致")
        # 时间快照两次都必须在（允许秒级差异，不比对具体值）。
        self.assertTrue(all("当前时间" in t for t in (first[1], second[1])))


class ToolDescriptionTest(unittest.TestCase):
    """任务与洞察必须是两个语义不同的工具，否则模型会给出重叠答案。

    背景：两个工具曾共用同一条无类型过滤的查询，返回完全相同的集合，
    用户看到的"任务"和"洞察"内容重叠。修复分两层——后端按 item_type 过滤，
    工具描述也必须把边界讲清楚，否则模型仍会把两者混为一谈。
    """

    def test_task_and_insight_tools_have_distinct_descriptions(self):
        task_desc = TOOL_SPECS["query_tasks"].description
        insight_desc = TOOL_SPECS["query_insights"].description
        self.assertNotEqual(task_desc, insight_desc)

    def test_task_tool_declares_what_it_returns(self):
        desc = TOOL_SPECS["query_tasks"].description
        # 必须说清返回的是"要用户去做的事"，并点名 TASK/SCHEDULE。
        self.assertIn("任务", desc)
        self.assertIn("TASK", desc)
        self.assertIn("SCHEDULE", desc)
        # 必须显式排除洞察，否则模型会用它回答"有哪些洞察"。
        self.assertIn("不含", desc)

    def test_insight_tool_declares_what_it_returns(self):
        desc = TOOL_SPECS["query_insights"].description
        self.assertIn("洞察", desc)
        self.assertIn("INSIGHT", desc)
        # 必须显式说明它不是待办事项。
        self.assertIn("不是", desc)

    def test_tools_point_at_each_other_so_model_can_switch(self):
        # 模型选错工具时，描述本身要给出纠正路径。
        self.assertIn("查询任务", TOOL_SPECS["query_insights"].description)
        self.assertIn("工具", TOOL_SPECS["query_tasks"].description)


if __name__ == "__main__":
    unittest.main()
