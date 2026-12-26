import unittest
from unittest.mock import MagicMock, patch

from fastapi import HTTPException

from providers.base import ChatMessage, ProviderConfig
from providers.deepseek import DeepSeekProvider


class DeepSeekProviderTest(unittest.TestCase):
    def setUp(self):
        self.provider = DeepSeekProvider(
            api_key="test-key",
            base_url="https://test.deepseek.com",
            default_model="test-model",
            timeout_seconds=1.0,
        )

    def test_complete_returns_content(self):
        fake_message = MagicMock()
        fake_message.content = "hello from model"
        fake_choice = MagicMock()
        fake_choice.message = fake_message
        fake_response = MagicMock()
        fake_response.choices = [fake_choice]

        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_response

        with patch.object(self.provider, "_client", return_value=fake_client):
            result = self.provider.complete(
                [
                    ChatMessage(role="system", content="sys"),
                    ChatMessage(role="user", content="hi"),
                ],
                ProviderConfig(model="test-model"),
            )

        self.assertEqual(result, "hello from model")
        fake_client.chat.completions.create.assert_called_once()

    def test_complete_raises_when_no_content(self):
        fake_choice = MagicMock()
        fake_choice.message.content = None
        fake_response = MagicMock()
        fake_response.choices = [fake_choice]

        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_response

        with patch.object(self.provider, "_client", return_value=fake_client):
            with self.assertRaises(RuntimeError):
                self.provider.complete([ChatMessage(role="user", content="hi")], ProviderConfig(model="test-model"))

    def test_missing_api_key_raises_http_503(self):
        # `api_key=""` is not enough: the constructor falls back to the module
        # constant (`api_key or DEEPSEEK_API_KEY`), so a real key in the local
        # `.env` would silently make this assertion vacuous. Blank the constant
        # too so the fail-closed path is genuinely exercised.
        with patch("providers.deepseek.DEEPSEEK_API_KEY", ""):
            provider = DeepSeekProvider(
                api_key="",
                base_url="https://test.deepseek.com",
                default_model="test-model",
                timeout_seconds=1.0,
            )
            with self.assertRaises(HTTPException) as ctx:
                provider._client()
        self.assertEqual(ctx.exception.status_code, 503)

    def test_complete_with_tools_normalises_tool_calls(self):
        fake_function = MagicMock()
        fake_function.name = "query_tasks"
        fake_function.arguments = '{"limit": 5}'
        fake_call = MagicMock()
        fake_call.id = "call-1"
        fake_call.function = fake_function
        fake_message = MagicMock()
        fake_message.content = ""
        fake_message.tool_calls = [fake_call]
        fake_choice = MagicMock()
        fake_choice.message = fake_message
        fake_response = MagicMock()
        fake_response.choices = [fake_choice]

        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_response

        with patch.object(self.provider, "_client", return_value=fake_client):
            turn = self.provider.complete_with_tools(
                [ChatMessage(role="user", content="hi")],
                [{"type": "function", "function": {"name": "query_tasks"}}],
                ProviderConfig(model="test-model"),
            )

        self.assertTrue(turn.wants_tools)
        self.assertEqual(turn.tool_calls[0].name, "query_tasks")
        self.assertEqual(turn.tool_calls[0].arguments, '{"limit": 5}')

    def test_complete_with_tools_extracts_reasoning_content(self):
        fake_message = MagicMock()
        fake_message.content = "最终回答"
        fake_message.tool_calls = []
        fake_message.reasoning_content = "先分析问题，再决定是否需要查询。"
        fake_choice = MagicMock()
        fake_choice.message = fake_message
        fake_response = MagicMock()
        fake_response.choices = [fake_choice]

        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_response

        with patch.object(self.provider, "_client", return_value=fake_client):
            turn = self.provider.complete_with_tools(
                [ChatMessage(role="user", content="hi")],
                [],
                ProviderConfig(model="test-model"),
            )

        self.assertEqual(turn.reasoning, "先分析问题，再决定是否需要查询。")

    def test_complete_with_tools_reads_reasoning_from_model_extra(self):
        fake_message = MagicMock()
        fake_message.content = "回答"
        fake_message.tool_calls = []
        fake_message.reasoning_content = None
        fake_message.model_extra = {"reasoning_content": "来自 model_extra 的思考"}
        fake_choice = MagicMock()
        fake_choice.message = fake_message
        fake_response = MagicMock()
        fake_response.choices = [fake_choice]

        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_response

        with patch.object(self.provider, "_client", return_value=fake_client):
            turn = self.provider.complete_with_tools(
                [ChatMessage(role="user", content="hi")],
                [],
                ProviderConfig(model="test-model"),
            )

        self.assertEqual(turn.reasoning, "来自 model_extra 的思考")

    def test_complete_with_tools_without_reasoning_returns_empty(self):
        fake_message = MagicMock()
        fake_message.content = "回答"
        fake_message.tool_calls = []
        fake_message.reasoning_content = None
        fake_message.model_extra = {}
        fake_choice = MagicMock()
        fake_choice.message = fake_message
        fake_response = MagicMock()
        fake_response.choices = [fake_choice]

        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_response

        with patch.object(self.provider, "_client", return_value=fake_client):
            turn = self.provider.complete_with_tools(
                [ChatMessage(role="user", content="hi")],
                [],
                ProviderConfig(model="test-model"),
            )

        self.assertEqual(turn.reasoning, "")

    def test_complete_with_tools_returns_plain_text_turn(self):
        fake_message = MagicMock()
        fake_message.content = "直接回答"
        fake_message.tool_calls = []
        fake_choice = MagicMock()
        fake_choice.message = fake_message
        fake_response = MagicMock()
        fake_response.choices = [fake_choice]

        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_response

        with patch.object(self.provider, "_client", return_value=fake_client):
            turn = self.provider.complete_with_tools(
                [ChatMessage(role="user", content="hi")],
                [],
                ProviderConfig(model="test-model"),
            )

        self.assertFalse(turn.wants_tools)
        self.assertEqual(turn.content, "直接回答")

    def test_client_is_reused_and_shares_pool_with_stream_client(self):
        provider = DeepSeekProvider(
            api_key="test-key",
            base_url="https://test.deepseek.com",
            default_model="deepseek-chat",
            timeout_seconds=5.0,
            max_retries=2,
        )
        try:
            c1 = provider._client()
            c2 = provider._client()
            stream_c = provider._stream_client()
            self.assertIs(c1, c2)
            self.assertEqual(c1.max_retries, 2)
            self.assertEqual(stream_c.max_retries, 0)
            self.assertIs(c1._client, stream_c._client)
        finally:
            provider.close()
        self.assertIsNone(provider._http_client)

    def test_stream_turn_always_closes_underlying_stream_on_early_exit(self):
        class ClosableStream:
            def __init__(self):
                self.closed = False
                self._emitted = False

            def __iter__(self):
                return self

            def __next__(self):
                if self._emitted:
                    raise StopIteration
                self._emitted = True
                chunk = MagicMock()
                chunk.choices = [MagicMock()]
                chunk.choices[0].delta.content = "hello"
                chunk.choices[0].delta.reasoning_content = None
                chunk.choices[0].delta.model_extra = {}
                return chunk

            def close(self):
                self.closed = True

        fake_stream = ClosableStream()
        fake_client = MagicMock()
        fake_client.chat.completions.create.return_value = fake_stream

        with patch.object(self.provider, "_client", return_value=fake_client):
            with patch("providers.deepseek.ChatCompletionStreamState") as state_cls:
                gen = self.provider.stream_turn(
                    [ChatMessage(role="user", content="hi")],
                    [],
                    ProviderConfig(model="test-model"),
                )
                first = next(gen)
                self.assertEqual(first.content, "hello")
                gen.close()

        self.assertTrue(fake_stream.closed)
        state_cls.assert_called_once()


if __name__ == "__main__":
    unittest.main()
