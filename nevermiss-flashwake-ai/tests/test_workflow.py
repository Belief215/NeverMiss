import asyncio
import json
import unittest

from llm_service import AgentLimits, GroupAnalysisWorkflow
from schemas import AiBatchRequestDTO
from validators.errors import AgentProtocolError
from validators.json_parser import parse_json_array
from validators.schema_validator import validate_action_plan


class WorkflowTest(unittest.TestCase):
    def setUp(self):
        self.request = AiBatchRequestDTO.model_validate(
            {
                "groupId": 12,
                "messages": [
                    {"message_id": "msg-1", "content": "完成接口联调"},
                    {"msgId": "msg-2", "content": "周五前提交"},
                ],
                "extracted_items": [
                    {"id": 101, "itemType": "TASK", "title": "接口联调"},
                ],
            }
        )

    def result(self, action=0, target_id=None, source_ids=None):
        return {
            "item_type": "TASK",
            "title": "完成接口联调",
            "content": "完成接口联调并提交结果",
            "priority": "P1",
            "due_time": None,
            "ai_reasoning": "消息包含明确行动",
            "source_msg_ids": source_ids or ["msg-1"],
            "importance_percentage": 80,
            "tag": "联调",
            "file_count": 0,
            "owners": ["工程组"],
            "action": action,
            "target_id": target_id,
        }

    def test_parser_accepts_single_json_array_and_code_fence(self):
        payload = json.dumps([self.result()], ensure_ascii=False)
        self.assertEqual(parse_json_array(payload)[0]["title"], "完成接口联调")
        self.assertEqual(parse_json_array(f"```json\n{payload}\n```")[0]["action"], 0)

    def test_parser_rejects_prose_and_trailing_content(self):
        with self.assertRaises(AgentProtocolError):
            parse_json_array("说明文字\n[]")
        with self.assertRaises(AgentProtocolError):
            parse_json_array("[]\n补充说明")
        with self.assertRaises(AgentProtocolError):
            parse_json_array("```json\n[]")

    def test_action_plan_accepts_aliases_and_valid_ids(self):
        items = validate_action_plan(
            [self.result(action=1, target_id=101, source_ids=["msg-1", "msg-2"])],
            self.request,
        )
        self.assertEqual(items[0].target_id, 101)
        self.assertEqual(items[0].source_msg_ids, ["msg-1", "msg-2"])

    def test_action_plan_rejects_unknown_source_and_target(self):
        with self.assertRaises(AgentProtocolError):
            validate_action_plan([self.result(source_ids=["not-in-batch"])], self.request)
        with self.assertRaises(AgentProtocolError):
            validate_action_plan([self.result(action=1, target_id=999)], self.request)

    def test_action_plan_rejects_inconsistent_target_actions(self):
        with self.assertRaises(AgentProtocolError):
            validate_action_plan(
                [
                    self.result(action=1, target_id=101),
                    self.result(action=2, target_id=101, source_ids=["msg-2"]),
                ],
                self.request,
            )

    def test_action_zero_rejects_target(self):
        with self.assertRaises(AgentProtocolError):
            validate_action_plan([self.result(action=0, target_id=101)], self.request)

    def test_due_time_accepts_valid_datetime_and_rejects_invalid_format(self):
        valid_item = self.result()
        valid_item["due_time"] = "2026-12-24 20:00:00"
        items = validate_action_plan([valid_item], self.request)
        self.assertEqual(items[0].due_time, "2026-12-24 20:00:00")

        invalid_item = self.result()
        invalid_item["due_time"] = "2026/12/24 20:00"
        with self.assertRaises(AgentProtocolError):
            validate_action_plan([invalid_item], self.request)

        bogus_calendar = self.result()
        bogus_calendar["due_time"] = "2026-02-30 12:00:00"
        with self.assertRaises(AgentProtocolError):
            validate_action_plan([bogus_calendar], self.request)

    def test_normalizer_handles_iso_date_null_like_int_ids_and_dedup(self):
        numeric_req = AiBatchRequestDTO.model_validate(
            {
                "groupId": 12,
                "messages": [
                    {"msgId": "10086", "content": "修复告警"},
                    {"msgId": "10087", "content": "明天前完成"},
                ],
                "extractedItems": [{"id": 101, "itemType": "TASK", "title": "旧任务"}],
            }
        )
        raw = self.result()
        raw["due_time"] = "2026-12-24T20:00"
        raw["source_msg_ids"] = [10086, "10086", " 10087 "]
        raw["action"] = "1"
        raw["target_id"] = "101"
        raw["priority"] = "p0"
        raw["item_type"] = "task"
        items = validate_action_plan([raw], numeric_req)
        self.assertEqual(items[0].due_time, "2026-12-24 20:00:00")
        self.assertEqual(items[0].source_msg_ids, ["10086", "10087"])
        self.assertEqual(items[0].action, 1)
        self.assertEqual(items[0].target_id, 101)
        self.assertEqual(items[0].priority, "P0")

        null_due = self.result()
        null_due["due_time"] = ""
        null_due["source_msg_ids"] = ["10086"]
        self.assertIsNone(validate_action_plan([null_due], numeric_req)[0].due_time)

    def test_workflow_repair_turn_recovers_after_protocol_error(self):
        prompts_seen = []
        outputs = ["不是 JSON 的开场白", json.dumps([self.result()], ensure_ascii=False)]

        def flaky_infer(system_prompt, user_prompt):
            prompts_seen.append(user_prompt)
            return outputs.pop(0)

        workflow = GroupAnalysisWorkflow(
            flaky_infer,
            limits=AgentLimits(max_messages=2, max_turns=2),
        )
        items = workflow.execute(self.request, "system", "user")
        self.assertEqual(len(items), 1)
        self.assertEqual(len(prompts_seen), 2)
        self.assertIn("<validation_feedback>", prompts_seen[1])

    def test_workflow_is_bounded_and_exposes_no_tools(self):
        calls = []

        def fake_infer(system_prompt, user_prompt):
            calls.append((system_prompt, user_prompt))
            return json.dumps([self.result()])

        workflow = GroupAnalysisWorkflow(
            fake_infer,
            limits=AgentLimits(max_messages=2, max_turns=1),
        )
        items = workflow.execute(self.request, "system", "user")
        self.assertEqual(len(items), 1)
        self.assertEqual(workflow.run.state, "RESPONSE_READY")
        self.assertEqual(workflow.available_tools, ())
        self.assertEqual(len(calls), 1)

    def test_workflow_rejects_input_budget(self):
        workflow = GroupAnalysisWorkflow(
            lambda *_: "[]",
            limits=AgentLimits(max_messages=1),
        )
        with self.assertRaises(AgentProtocolError):
            workflow.execute(self.request, "system", "user")

    def test_workflow_rejects_negative_group_id(self):
        req = AiBatchRequestDTO(groupId=-1, messages=[], extractedItems=[])
        workflow = GroupAnalysisWorkflow(lambda *_: '[]')
        with self.assertRaises(AgentProtocolError) as ctx:
            workflow.execute(req, 'sys', 'user')
        self.assertIn('group ID must be positive', str(ctx.exception))

    def test_workflow_rejects_history_limit(self):
        req = AiBatchRequestDTO(groupId=1, messages=[], extractedItems=[{'id': i} for i in range(5)])
        workflow = GroupAnalysisWorkflow(lambda *_: '[]', limits=AgentLimits(max_history_tasks=3))
        with self.assertRaises(AgentProtocolError) as ctx:
            workflow.execute(req, 'sys', 'user')
        self.assertIn('history task list exceeds', str(ctx.exception))

    def test_workflow_rejects_character_budget(self):
        req = AiBatchRequestDTO(
            groupId=1,
            messages=[{'message_id': 'm1', 'content': 'A' * 100}],
            extractedItems=[]
        )
        workflow = GroupAnalysisWorkflow(lambda *_: '[]', limits=AgentLimits(max_input_chars=50))
        with self.assertRaises(AgentProtocolError) as ctx:
            workflow.execute(req, 'sys', 'user')
        self.assertIn('configured input limit', str(ctx.exception))



class FastApiBoundaryTest(unittest.TestCase):
    def test_group_endpoint_runs_sync_provider_off_event_loop(self):
        import main

        request = AiBatchRequestDTO(groupId=1, messages=[], extractedItems=[])
        original = main.process_group_messages
        try:
            main.process_group_messages = lambda _: []
            response = asyncio.run(main.analyze_messages(request))
            self.assertEqual(response.code, 200)
            self.assertEqual(response.data, [])
        finally:
            main.process_group_messages = original

    def test_healthz_endpoint_returns_ok_status(self):
        import main
        response = asyncio.run(main.healthz())
        self.assertEqual(response.code, 200)
        self.assertEqual(response.data["status"], "ok")
        self.assertEqual(response.data["service"], "nevermiss-flashwake-ai")

    def test_protocol_error_is_generic_and_non_success(self):
        import main

        request = AiBatchRequestDTO(groupId=1, messages=[], extractedItems=[])
        original = main.process_group_messages
        try:
            main.process_group_messages = lambda _: (_ for _ in ()).throw(
                AgentProtocolError("secret model response")
            )
            response = asyncio.run(main.analyze_messages(request))
            self.assertEqual(response.status_code, 502)
            body = json.loads(response.body)
            self.assertEqual(body["code"], 502)
            self.assertNotIn("secret", body["msg"])
        finally:
            main.process_group_messages = original


if __name__ == "__main__":
    unittest.main()
