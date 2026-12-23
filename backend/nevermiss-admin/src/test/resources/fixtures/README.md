# 测试文档夹具说明

本目录包含后端文档结构提取与转换链路回归测试所需的合成样本：

- `legacy-template.doc`：由 [`generate-legacy-fixtures.sh`](./generate-legacy-fixtures.sh) 从零生成的完全虚构 `.doc` 测试样本（包含若干虚构段落与一张 3×3 示例表格）。
- `legacy-template.docx`：由 LibreOffice 从上述 `legacy-template.doc` 无头转换生成的同名 `.docx` 样本。
- `fake-soffice.sh`：用于隔离测试 `ProcessBuilder` 调用参数、超时与清理逻辑的 LibreOffice 测试替身。

以上样本全部为合成内容，不包含任何真实模板或私有数据，可按项目协议（Apache-2.0）自由再分发。如需重新生成，在安装了 LibreOffice 的环境中运行：

```bash
bash generate-legacy-fixtures.sh
```
