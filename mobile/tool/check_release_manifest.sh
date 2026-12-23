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

# 反向检查：release **不得**携带 networkSecurityConfig。
# 该配置只允许在 src/debug 出现，用于放行本地明文 HTTP。一旦它进入 release，
# 生产流量就会被允许降级为明文——这是安全回归，必须在这里拦住。
if "$AAPT2" dump xmltree "$APK" --file AndroidManifest.xml 2>/dev/null | grep -qi "networkSecurityConfig"; then
  echo "  ✗ release 包携带 networkSecurityConfig（明文放行不得进入 release）" >&2
  exit 1
fi
echo "  ✓ 未携带 networkSecurityConfig（release 强制 HTTPS）"

echo "release manifest 自检通过"
