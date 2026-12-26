import os
import unittest
from unittest.mock import patch

from api.response import Result
from config import AIProviderConfig
from llm_service import load_prompt


class PromptLoaderTest(unittest.TestCase):
    def test_load_prompt_reads_prompt_template(self):
        content = load_prompt("prompts/task_extractor.txt")
        self.assertIn("NeverMiss", content)
        self.assertIn("多源消息结构化提取引擎", content)
        self.assertIn("空数组 `[]`", content)

    def test_load_prompt_reads_daily_summary(self):
        content = load_prompt("prompts/daily_summary.txt")
        self.assertIn("每日总结助手", content)
        self.assertIn("<summary_items>", content)

    def test_load_prompt_missing_file_raises_fail_fast(self):
        with self.assertRaises(FileNotFoundError):
            load_prompt("prompts/not_exist.txt")


class ConfigDefaultsTest(unittest.TestCase):
    def test_defaults_use_official_deepseek_chat_and_support_workflow_overrides(self):
        clean_env = {
            "DEEPSEEK_CHAT_MODEL": "",
            "DEEPSEEK_EXTRACTION_MODEL": "",
            "DEEPSEEK_SUMMARY_MODEL": "",
            "DEEPSEEK_ASSISTANT_MODEL": "",
        }
        with patch.dict(os.environ, clean_env, clear=False):
            cfg = AIProviderConfig.from_env()
            self.assertEqual(cfg.default_model, "deepseek-chat")
            self.assertEqual(cfg.extraction_model, "deepseek-chat")
            self.assertEqual(cfg.summary_model, "deepseek-chat")
            self.assertEqual(cfg.assistant_model, "deepseek-chat")

        override_env = {
            "DEEPSEEK_CHAT_MODEL": "deepseek-chat",
            "DEEPSEEK_EXTRACTION_MODEL": "fast-extract",
            "DEEPSEEK_SUMMARY_MODEL": "fast-summary",
            "DEEPSEEK_ASSISTANT_MODEL": "deepseek-reasoner",
        }
        with patch.dict(os.environ, override_env, clear=False):
            cfg = AIProviderConfig.from_env()
            self.assertEqual(cfg.extraction_model, "fast-extract")
            self.assertEqual(cfg.summary_model, "fast-summary")
            self.assertEqual(cfg.assistant_model, "deepseek-reasoner")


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
