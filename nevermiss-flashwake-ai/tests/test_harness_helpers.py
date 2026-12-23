import unittest
from pathlib import Path

from harness.prompt_loader import load_prompt
from harness.response import Result


class PromptLoaderTest(unittest.TestCase):
    def test_load_prompt_reads_prompt_template(self):
        content = load_prompt("prompts/task_extractor.txt")
        self.assertIn("企业群聊信息解析专家", content)

    def test_load_prompt_reads_daily_summary(self):
        content = load_prompt("prompts/daily_summary.txt")
        self.assertIn("每日总结助手", content)

    def test_load_prompt_missing_file_returns_empty(self):
        self.assertEqual(load_prompt("prompts/not_exist.txt"), "")


class ResponseHelperTest(unittest.TestCase):
    def test_success_returns_envelope(self):
        result = Result.success({"a": 1})
        self.assertEqual(result.code, 200)
        self.assertEqual(result.msg, "success")
        self.assertEqual(result.data, {"a": 1})

    def test_success_without_data_has_no_data_attribute(self):
        result = Result.success()
        self.assertEqual(result.code, 200)
        self.assertFalse(hasattr(result, "data"))

    def test_error_returns_500(self):
        result = Result.error("boom")
        self.assertEqual(result.code, 500)
        self.assertEqual(result.msg, "boom")
        self.assertEqual(result.message, "boom")


if __name__ == "__main__":
    unittest.main()
