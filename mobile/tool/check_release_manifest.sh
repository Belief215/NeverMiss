#!/usr/bin/env bash
# release 包的关键权限自检。
#
# 为什么需要这道检查：集成测试全部跑在 debug 包上，而 debug 与 release 的
# manifest 合并结果不同（Flutter 模板只在 src/debug 与 src/profile 声明
# INTERNET）。这导致"debug 正常、release 静默失效"的缺陷无法被测试发现。
# 本脚本直接对**已构建的 release APK** 断言必需权限，堵住这个缺口。
#
# 用法：cd mobile && ./tool/check_release_manifest.sh [apk路径]
# 退出码 0 = 通过；1 = 缺失必需权限。
set -euo pipefail

APK="${1:-build/app/outputs/flutter-apk/app-arm64-v8a-release.apk}"
ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"

if [ ! -f "$APK" ]; then
  echo "找不到 APK: $APK（先运行 MOBILE-BUILD-RELEASE）" >&2
  exit 2
fi

# 定位 aapt2
AAPT2=""
for v in "$ANDROID_HOME"/build-tools/*/aapt2; do
  [ -x "$v" ] && AAPT2="$v"
done
if [ -z "$AAPT2" ]; then
  echo "找不到 aapt2（检查 ANDROID_HOME）" >&2
  exit 2
fi

PERMS="$("$AAPT2" dump permissions "$APK" 2>/dev/null)"

# 本应用全部功能依赖网络，因此 INTERNET 是硬性要求。
REQUIRED=("android.permission.INTERNET")
missing=0
for p in "${REQUIRED[@]}"; do
  if echo "$PERMS" | grep -q "$p"; then
    echo "  ✓ $p"
  else
    echo "  ✗ 缺失 $p"
    missing=$((missing+1))
  fi
done

if [ "$missing" -gt 0 ]; then
  echo
  echo "release 包缺少必需权限——debug 与 release 的 manifest 合并结果不同，"
  echo "请检查 android/app/src/main/AndroidManifest.xml。" >&2
  exit 1
fi

# T1 方案 A 安全基线检查：
# Android XML 无法按 RFC1918/Tailscale CIDR 配置白名单，因此方案 A 在 manifest 挂载
# network_security_config.xml 并在应用层由 ServerUrlValidator 强制拦截公网明文 http://。
# 此处核验：1) manifest 已声明 networkSecurityConfig；2) XML 未信任自定义 CA / 绕过证书校验；
# 3) 应用层护栏文件存在。
if ! "$AAPT2" dump xmltree "$APK" --file AndroidManifest.xml 2>/dev/null | grep -qi "networkSecurityConfig"; then
  echo "  ✗ release 包缺少 networkSecurityConfig（方案 A 要求显式挂载配置）" >&2
  exit 1
fi
echo "  ✓ 已绑定 networkSecurityConfig（方案 A）"

NSC_XML="android/app/src/main/res/xml/network_security_config.xml"
if [ ! -f "$NSC_XML" ]; then
  echo "  ✗ 找不到 $NSC_XML" >&2
  exit 1
fi
if grep -E 'src="user"|overridePins="true"' "$NSC_XML" >/dev/null 2>&1; then
  echo "  ✗ $NSC_XML 放宽了证书信任链（不得信任用户 CA 或绕过证书校验）" >&2
  exit 1
fi
if [ ! -f "lib/core/server_url_validator.dart" ]; then
  echo "  ✗ 缺少应用层明文护栏 lib/core/server_url_validator.dart" >&2
  exit 1
fi
echo "  ✓ 证书链未放宽，应用层 ServerUrlValidator 护栏就绪"

echo "release manifest 自检通过"
