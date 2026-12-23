import asyncio
import json
import os
import unittest
from unittest.mock import patch

import main
from api.auth import SERVICE_TOKEN_ENV, SERVICE_TOKEN_HEADER, verify_service_token
from api.routes import assistant as assistant_route
from providers.base import AssistantTurn, ChatProvider
from runtimes.assistant.runtime import AssistantRuntime
from schemas import DailySummaryResponseDTO


async def _asgi_request(app, method: str, path: str, *, headers: dict[str, str] | None = None, body: bytes = b""):
    raw_headers = [(b"host", b"127.0.0.1:8000")]
    if body:
        raw_headers.append((b"content-type", b"application/json"))
        raw_headers.append((b"content-length", str(len(body)).encode("ascii")))
    for k, v in (headers or {}).items():
        raw_headers.append((k.lower().encode("latin-1"), v.encode("latin-1")))

    scope = {
        "type": "http",
        "asgi": {"version": "3.0"},
        "http_version": "1.1",
        "method": method.upper(),
        "scheme": "http",
        "path": path,
        "raw_path": path.encode("ascii"),
        "query_string": b"",
        "headers": raw_headers,
        "client": ("127.0.0.1", 12345),
        "server": ("127.0.0.1", 8000),
    }

    sent_body = False
    response_complete = asyncio.Event()

    async def receive():
        nonlocal sent_body
        if not sent_body:
            sent_body = True
            return {"type": "http.request", "body": body, "more_body": False}
        await response_complete.wait()
        return {"type": "http.disconnect"}

    status_code = None
    response_headers: dict[str, str] = {}
    chunks: list[bytes] = []

    async def send(message):
        nonlocal status_code
        if message["type"] == "http.response.start":
            status_code = message["status"]
            for k, v in message.get("headers", []):
                response_headers[k.decode("latin-1").lower()] = v.decode("latin-1")
        elif message["type"] == "http.response.body":
            chunks.append(message.get("body", b""))
            if not message.get("more_body", False):
                response_complete.set()

    await app(scope, receive, send)
    return status_code, response_headers, b"".join(chunks)


class _StubAssistantProvider(ChatProvider):
    def complete(self, messages, config):
        return ""

    def complete_with_tools(self, messages, tools, config):
        return AssistantTurn(content="已鉴权回复")

    def stream_with_tools(self, messages, tools, config):
        yield ("text_delta", "流式鉴权通过")
        yield ("turn_done", AssistantTurn(content="流式鉴权通过"))


class ServiceTokenVerificationUnitTest(unittest.TestCase):
    def test_verify_rejects_empty_expected_or_presented(self):
        self.assertFalse(verify_service_token("any", expected=""))
        self.assertFalse(verify_service_token("any", expected="   "))
        self.assertFalse(verify_service_token("", expected="secret-token"))
        self.assertFalse(verify_service_token(None, expected="secret-token"))

    def test_verify_checks_exact_match_with_trim(self):
        self.assertTrue(verify_service_token("secret-token", expected="secret-token"))
        self.assertTrue(verify_service_token(" secret-token ", expected="secret-token"))
        self.assertFalse(verify_service_token("wrong-token", expected="secret-token"))


class FastApiAuthMiddlewareTest(unittest.TestCase):
    TEST_TOKEN = "test-shared-service-token-123"

    def tearDown(self):
        assistant_route.set_runtime(None)

    def _post_json(self, path: str, payload: dict, token: str | None = None):
        headers = {}
        if token is not None:
            headers[SERVICE_TOKEN_HEADER] = token
        return asyncio.run(
            _asgi_request(
                main.app,
                "POST",
                path,
                headers=headers,
                body=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
            )
        )

    def test_healthz_is_public_and_leaks_no_sensitive_info_even_when_token_unset(self):
        with patch.dict(os.environ, {SERVICE_TOKEN_ENV: ""}, clear=False):
            status, _, body = asyncio.run(_asgi_request(main.app, "GET", "/healthz"))
        self.assertEqual(status, 200)
        parsed = json.loads(body.decode("utf-8"))
        self.assertEqual(parsed["code"], 200)
        self.assertEqual(parsed["data"], {"status": "ok", "service": "nevermiss-flashwake-ai"})
        text = body.decode("utf-8").lower()
        for sensitive in ("token", "key", "secret", "password", "deepseek", "backend"):
            self.assertNotIn(sensitive, text)

    def test_non_get_healthz_is_not_bypassed(self):
        with patch.dict(os.environ, {SERVICE_TOKEN_ENV: self.TEST_TOKEN}, clear=False):
            status, _, _ = asyncio.run(_asgi_request(main.app, "POST", "/healthz"))
        self.assertEqual(status, 401)

    def test_fail_closed_when_service_token_unconfigured(self):
        payloads = [
            ("/api/analyze_group_messages", {"groupId": 1, "messages": [], "extractedItems": []}),
            ("/api/generate_daily_summary", {"summaryDate": "2026-12-23", "items": []}),
            ("/api/assistant/chat", {"accountId": 1, "groupIds": [1], "messages": [{"role": "user", "content": "hi"}]}),
            ("/api/assistant/chat/stream", {"accountId": 1, "groupIds": [1], "messages": [{"role": "user", "content": "hi"}]}),
        ]
        with patch.dict(os.environ, {SERVICE_TOKEN_ENV: ""}, clear=False):
            for path, payload in payloads:
                status, _, body = self._post_json(path, payload, token="anything")
                self.assertEqual(status, 401, f"{path} must fail-closed when token is unset")
                self.assertEqual(json.loads(body.decode("utf-8"))["code"], 401)

            docs_status, _, _ = asyncio.run(_asgi_request(main.app, "GET", "/openapi.json"))
            self.assertEqual(docs_status, 401)

    def test_business_endpoints_reject_missing_or_wrong_token(self):
        payloads = [
            ("/api/analyze_group_messages", {"groupId": 1, "messages": [], "extractedItems": []}),
            ("/api/generate_daily_summary", {"summaryDate": "2026-12-23", "items": []}),
            ("/api/assistant/chat", {"accountId": 1, "groupIds": [1], "messages": [{"role": "user", "content": "hi"}]}),
            ("/api/assistant/chat/stream", {"accountId": 1, "groupIds": [1], "messages": [{"role": "user", "content": "hi"}]}),
        ]
        with patch.dict(os.environ, {SERVICE_TOKEN_ENV: self.TEST_TOKEN}, clear=False):
            for path, payload in payloads:
                s_missing, _, _ = self._post_json(path, payload, token=None)
                s_wrong, _, body_wrong = self._post_json(path, payload, token="wrong-token")
                self.assertEqual(s_missing, 401, f"{path} must reject missing token")
                self.assertEqual(s_wrong, 401, f"{path} must reject wrong token")
                self.assertNotIn(self.TEST_TOKEN, body_wrong.decode("utf-8"))

    def test_authorized_requests_succeed_on_all_business_endpoints(self):
        original_group = main.process_group_messages
        original_summary = main.process_daily_summary
        assistant_route.set_runtime(
            AssistantRuntime(_StubAssistantProvider(), tool_executor=lambda *_: [])
        )
        try:
            main.process_group_messages = lambda _: []
            main.process_daily_summary = lambda _: DailySummaryResponseDTO(summaryText="今日一切正常")

            with patch.dict(os.environ, {SERVICE_TOKEN_ENV: self.TEST_TOKEN}, clear=False):
                s1, _, b1 = self._post_json(
                    "/api/analyze_group_messages",
                    {"groupId": 1, "messages": [], "extractedItems": []},
                    token=self.TEST_TOKEN,
                )
                self.assertEqual(s1, 200)
                self.assertEqual(json.loads(b1.decode("utf-8"))["code"], 200)

                s2, _, b2 = self._post_json(
                    "/api/generate_daily_summary",
                    {"summaryDate": "2026-12-23", "items": []},
                    token=self.TEST_TOKEN,
                )
                self.assertEqual(s2, 200)
                self.assertEqual(json.loads(b2.decode("utf-8"))["data"]["summaryText"], "今日一切正常")

                s3, _, b3 = self._post_json(
                    "/api/assistant/chat",
                    {"accountId": 1, "groupIds": [1], "messages": [{"role": "user", "content": "你好"}]},
                    token=self.TEST_TOKEN,
                )
                self.assertEqual(s3, 200)
                self.assertEqual(json.loads(b3.decode("utf-8"))["code"], 200)

                s4, h4, b4 = self._post_json(
                    "/api/assistant/chat/stream",
                    {"accountId": 1, "groupIds": [1], "messages": [{"role": "user", "content": "你好"}]},
                    token=self.TEST_TOKEN,
                )
                self.assertEqual(s4, 200)
                self.assertIn("text/event-stream", h4.get("content-type", ""))
                self.assertIn("event: done", b4.decode("utf-8"))
        finally:
            main.process_group_messages = original_group
            main.process_daily_summary = original_summary


if __name__ == "__main__":
    unittest.main()
