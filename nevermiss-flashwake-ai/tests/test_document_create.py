"""从零创建文档的提案校验。

回归背景（维护者指出的最大硬伤）：助理**只能出方案、不能真正生成文件**，
而且更根本的问题是——**没有参考文件就完全无法生成任何东西**：
`generate()` 首先按 `referenceFileId` 查文件，查不到即拒绝；
`propose_document` 也在无附件时直接抛错。于是用户说「帮我写一份周报」时，
助理只能回答「请先上传模板」。这里固定住修复后的契约。
"""
import unittest

from runtimes.assistant.tools import ToolError, execute_tool
from schemas.assistant import AssistantChatRequestDTO


def request(**overrides):
    payload = {
        "accountId": 1,
        "groupIds": [10],
        "messages": [{"role": "user", "content": "帮我写一份周报"}],
    }
    payload.update(overrides)
    return AssistantChatRequestDTO.model_validate(payload)


class CreateWithoutReferenceFileTest(unittest.TestCase):
    """核心：没有附加任何文件时，create_document 必须可用。"""

    def test_create_document_succeeds_without_reference_file(self):
        req = request()
        records = execute_tool("propose_document", {
            "action": "create_document",
            "output_kind": "docx",
            "file_name": "周报.docx",
            "create_content": {
                "title": "本周周报",
                "sections": [
                    {"heading": "本周进展", "body": "完成了接口联调。", "bullets": ["联调通过"]},
                ],
            },
        }, req)

        self.assertEqual(1, len(records))
        proposal = records[0]
        self.assertEqual("create_document", proposal["action"])
        self.assertIsNone(proposal["referenceFileId"],
                          "从零创建不应绑定参考文件")
        self.assertEqual("本周周报", proposal["createContent"]["title"])

    def test_generate_document_still_requires_reference_file(self):
        """填充模板仍必须绑定用户附加的文件——不能借新动作绕过授权。"""
        with self.assertRaises(ToolError) as ctx:
            execute_tool("propose_document", {
                "action": "generate_document",
                "output_kind": "docx",
                "content": {"paragraphs": [{"index": 0, "text": "x"}]},
            }, request())
        self.assertIn("no reference file", str(ctx.exception))

    def test_convert_document_still_requires_reference_file(self):
        with self.assertRaises(ToolError) as ctx:
            execute_tool("propose_document", {
                "action": "convert_document",
                "target_format": "pdf",
            }, request())
        self.assertIn("no reference file", str(ctx.exception))


class CreateValidationTest(unittest.TestCase):
    """空文档不能被当作"创建成功"。"""

    def test_docx_requires_at_least_one_section(self):
        with self.assertRaises(ToolError) as ctx:
            execute_tool("propose_document", {
                "action": "create_document",
                "output_kind": "docx",
                "create_content": {"title": "空文件"},
            }, request())
        self.assertIn("at least one section", str(ctx.exception))

    def test_xlsx_requires_at_least_one_sheet(self):
        with self.assertRaises(ToolError) as ctx:
            execute_tool("propose_document", {
                "action": "create_document",
                "output_kind": "xlsx",
                "create_content": {"title": "空表"},
            }, request())
        self.assertIn("at least one sheet", str(ctx.exception))

    def test_create_requires_supported_output_kind(self):
        with self.assertRaises(ToolError) as ctx:
            execute_tool("propose_document", {
                "action": "create_document",
                "output_kind": "pdf",
                "create_content": {"sections": [{"body": "x"}]},
            }, request())
        self.assertIn("outputKind", str(ctx.exception))

    def test_create_requires_content(self):
        with self.assertRaises(ToolError) as ctx:
            execute_tool("propose_document", {
                "action": "create_document",
                "output_kind": "docx",
            }, request())
        self.assertIn("createContent", str(ctx.exception))

    def test_unknown_field_is_rejected(self):
        """extra='forbid' 仍然生效，模型不能夹带未定义字段。"""
        with self.assertRaises(ToolError):
            execute_tool("propose_document", {
                "action": "create_document",
                "output_kind": "docx",
                "create_content": {"sections": [{"body": "x"}], "sneaky": "field"},
            }, request())

    def test_xlsx_sheet_rows_shape_is_validated(self):
        records = execute_tool("propose_document", {
            "action": "create_document",
            "output_kind": "xlsx",
            "file_name": "台账.xlsx",
            "create_content": {
                "title": "台账",
                "sheets": [
                    {"name": "明细", "headers": ["名称", "负责人"],
                     "rows": [["接口联调", "张三"]]},
                ],
            },
        }, request())
        sheets = records[0]["createContent"]["sheets"]
        self.assertEqual("明细", sheets[0]["name"])
        self.assertEqual([["接口联调", "张三"]], sheets[0]["rows"])


class ToolDescriptionTest(unittest.TestCase):
    """描述必须让模型知道：没有附件时用 create_document，而不是要用户先上传。"""

    def test_description_mentions_create_and_no_template(self):
        from runtimes.assistant.tools import TOOL_SPECS

        desc = TOOL_SPECS["propose_document"].description
        self.assertIn("create_document", desc)
        self.assertIn("从零", desc)
        # 必须明确告诉模型不要要求用户先上传模板。
        self.assertIn("不要要求用户先上传模板", desc)

    def test_action_enum_contains_create(self):
        from runtimes.assistant.tools import TOOL_SPECS

        props = TOOL_SPECS["propose_document"].parameters["properties"]
        self.assertIn("create_document", props["action"]["enum"])

    def test_create_content_schema_is_declared(self):
        """结构必须显式声明：模型靠猜会被 extra='forbid' 拒绝成含糊失败。"""
        from runtimes.assistant.tools import TOOL_SPECS

        props = TOOL_SPECS["propose_document"].parameters["properties"]
        self.assertIn("create_content", props)
        inner = props["create_content"]["properties"]
        self.assertIn("sections", inner)
        self.assertIn("sheets", inner)


if __name__ == "__main__":
    unittest.main()
