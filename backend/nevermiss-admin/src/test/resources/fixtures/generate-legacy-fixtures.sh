#!/usr/bin/env bash
# 合成测试夹具生成脚本：从零生成完全虚构的 ODT 源文档，由 LibreOffice 导出为 legacy-template.doc，
# 再由 LibreOffice 将 legacy-template.doc 转换为同名 legacy-template.docx。
# 生成产物仅包含虚构示例文本与表格，不含任何真实组织或模板内容，可按 Apache-2.0 自由再分发。
#
# 依赖：LibreOffice (libreoffice / soffice) + python3
# 用法：bash generate-legacy-fixtures.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOFFICE="${SOFFICE_BIN:-$(command -v libreoffice || command -v soffice || true)}"

if [[ -z "${SOFFICE}" ]]; then
  echo "ERROR: 未找到 libreoffice / soffice，请先安装 LibreOffice。" >&2
  exit 1
fi

TMP_DIR="$(mktemp -d)"
PROFILE_DIR="${TMP_DIR}/lo-profile"
trap 'rm -rf "${TMP_DIR}"' EXIT

SRC_ODT="${TMP_DIR}/legacy-template.odt"

python3 - "${SRC_ODT}" << 'EOF'
import sys, zipfile

out_path = sys.argv[1]

mimetype = "application/vnd.oasis.opendocument.text"

manifest_xml = """<?xml version="1.0" encoding="UTF-8"?>
<manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.2">
  <manifest:file-entry manifest:full-path="/" manifest:version="1.2" manifest:media-type="application/vnd.oasis.opendocument.text"/>
  <manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/>
</manifest:manifest>
"""

content_xml = """<?xml version="1.0" encoding="UTF-8"?>
<office:document-content
    xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
    xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"
    xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0"
    office:version="1.2">
  <office:body>
    <office:text>
      <text:p>合成测试文档标题（示例模板）</text:p>
      <text:p>这是一份用于自动化单元测试的完全虚构文档样本，用于验证旧版 .doc 解析及经 LibreOffice 转换为 .docx 后的结构提取与就地编辑链路。</text:p>
      <text:p>文档内容不包含任何真实机构、个人或业务数据，可随开源仓库自由再分发。</text:p>
      <table:table table:name="SyntheticTable1">
        <table:table-column table:number-columns-repeated="3"/>
        <table:table-row>
          <table:table-cell office:value-type="string"><text:p>序号</text:p></table:table-cell>
          <table:table-cell office:value-type="string"><text:p>示例任务</text:p></table:table-cell>
          <table:table-cell office:value-type="string"><text:p>状态</text:p></table:table-cell>
        </table:table-row>
        <table:table-row>
          <table:table-cell office:value-type="string"><text:p>1</text:p></table:table-cell>
          <table:table-cell office:value-type="string"><text:p>验证旧版文档段落提取</text:p></table:table-cell>
          <table:table-cell office:value-type="string"><text:p>待核验</text:p></table:table-cell>
        </table:table-row>
        <table:table-row>
          <table:table-cell office:value-type="string"><text:p>2</text:p></table:table-cell>
          <table:table-cell office:value-type="string"><text:p>验证转换后表格结构保持</text:p></table:table-cell>
          <table:table-cell office:value-type="string"><text:p>进行中</text:p></table:table-cell>
        </table:table-row>
      </table:table>
    </office:text>
  </office:body>
</office:document-content>
"""

with zipfile.ZipFile(out_path, "w") as zf:
    zf.writestr("mimetype", mimetype, compress_type=zipfile.ZIP_STORED)
    zf.writestr("META-INF/manifest.xml", manifest_xml.encode("utf-8"), compress_type=zipfile.ZIP_DEFLATED)
    zf.writestr("content.xml", content_xml.encode("utf-8"), compress_type=zipfile.ZIP_DEFLATED)
EOF

# 1. 从零生成合成 .doc (MS Word 97)
"${SOFFICE}" --headless --norestore \
  "-env:UserInstallation=file://${PROFILE_DIR}" \
  --convert-to "doc:MS Word 97" \
  --outdir "${TMP_DIR}" \
  "${SRC_ODT}" >/dev/null

# 2. 由合成 .doc 经 LibreOffice 转为同名 .docx
"${SOFFICE}" --headless --norestore \
  "-env:UserInstallation=file://${PROFILE_DIR}" \
  --convert-to docx \
  --outdir "${TMP_DIR}" \
  "${TMP_DIR}/legacy-template.doc" >/dev/null

cp "${TMP_DIR}/legacy-template.doc" "${SCRIPT_DIR}/legacy-template.doc"
cp "${TMP_DIR}/legacy-template.docx" "${SCRIPT_DIR}/legacy-template.docx"

echo "Generated synthetic fixtures:"
ls -lh "${SCRIPT_DIR}/legacy-template.doc" "${SCRIPT_DIR}/legacy-template.docx"
