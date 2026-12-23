import unittest

from harness.pipeline import Pipeline
from harness.runtime import Runtime, RuntimeResult
from providers.base import ChatMessage, ChatProvider, ProviderConfig
from runtimes.controlled_agent.group_analysis import GroupAnalysisRuntime
from schemas import AiBatchRequestDTO


class HarnessSkeletonTest(unittest.TestCase):
    def test_runtime_abstraction_is_importable(self):
        self.assertTrue(hasattr(Runtime, "execute"))
        self.assertTrue(hasattr(Runtime, "validate_input"))

    def test_pipeline_runs_steps_and_returns_trace(self):
        pipeline = Pipeline("test")
        pipeline.add("double", lambda x: x * 2).add("add_one", lambda x: x + 1)
        result = pipeline.run(1)
        self.assertEqual(result.output, 3)
        self.assertTrue(result.trace["double"])
        self.assertTrue(result.trace["add_one"])

    def test_group_runtime_validates_input(self):
        runtime = GroupAnalysisRuntime(executor=lambda _: [])
        with self.assertRaises(ValueError):
            runtime.validate_input(AiBatchRequestDTO(groupId=-1, messages=[], extractedItems=[]))

    def test_group_runtime_executes_with_injected_executor(self):
        runtime = GroupAnalysisRuntime(executor=lambda request: ["ok"])
        result = runtime.execute(AiBatchRequestDTO(groupId=1, messages=[], extractedItems=[]))
        self.assertIsInstance(result, RuntimeResult)
        self.assertEqual(result.output, ["ok"])
        self.assertEqual(result.trace["runtime"], "controlled_agent.group_analysis")
        self.assertEqual(result.trace["input_messages"], 0)
        self.assertEqual(result.trace["output_items"], 1)
        self.assertIn("elapsed_ms", result.trace)

    def test_daily_summary_runtime_records_trace(self):
        from runtimes.controlled_agent.daily_summary import DailySummaryRuntime
        from schemas import DailySummaryRequestDTO, DailySummaryResponseDTO

        def fake_executor(request):
            return DailySummaryResponseDTO(summaryText="今日摘要")

        runtime = DailySummaryRuntime(executor=fake_executor)
        result = runtime.execute(
            DailySummaryRequestDTO(
                summaryDate="2026-09-05",
                items=[
                    {"id": 1, "title": "任务A", "content": "内容", "owners": []},
                ],
            )
        )
        self.assertEqual(result.trace["runtime"], "controlled_agent.daily_summary")
        self.assertEqual(result.trace["input_items"], 1)
        self.assertEqual(result.trace["summary_chars"], 4)
        self.assertIn("elapsed_ms", result.trace)


if __name__ == "__main__":
    unittest.main()
