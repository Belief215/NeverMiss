#!/usr/bin/env bash
#
# 开发用：在真机或模拟器上跑 NeverMiss，并自动打通后端链路。
#
# 解决的问题：`flutter run` 本身不处理"设备怎么访问后端"。模拟器与真机都需要
# 把设备的 localhost:8080 转发到开发机（`adb reverse`），否则 App 一起就报
# 连接失败；真机若走局域网 IP，则每次 IP 变化都要重新编译。
#
# 用法：
#   ./tool/dev-run.sh                      # 自动挑设备（优先真机）
#   ./tool/dev-run.sh <device-id>          # 指定设备，如 emulator-5554（真机 id 用 flutter devices 查）
#   ./tool/dev-run.sh --emulator           # 启动模拟器 nm_test 后再跑
#   ./tool/dev-run.sh --list               # 只列出可用设备
#   SKIP_BACKEND_CHECK=1 ./tool/dev-run.sh # 跳过后端存活检查
#
# 退出后如端口映射仍在，可用 `adb reverse --remove-all` 清理。
set -euo pipefail

# ---------------------------------------------------------------------------
# 路径与工具
# ---------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOBILE_DIR="$(dirname "$SCRIPT_DIR")"

ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
ADB="$ANDROID_HOME/platform-tools/adb"
EMULATOR="$ANDROID_HOME/emulator/emulator"

# 后端默认监听 8080（见 backend/.../application.yml 的 server.port）
BACKEND_PORT="${BACKEND_PORT:-8080}"
# 模拟器/真机里统一用 127.0.0.1，靠 adb reverse 转发，避免依赖局域网 IP。
API_BASE_URL="${API_BASE_URL:-http://127.0.0.1:$BACKEND_PORT}"
AVD_NAME="${AVD_NAME:-nm_test}"

info()  { printf '\033[0;36m%s\033[0m\n' "$*"; }
ok()    { printf '\033[0;32m✓ %s\033[0m\n' "$*"; }
warn()  { printf '\033[0;33m! %s\033[0m\n' "$*"; }
die()   { printf '\033[0;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

require_tools() {
  [ -x "$ADB" ] || die "找不到 adb：$ADB（设置 ANDROID_HOME 或安装 platform-tools）"
  command -v flutter >/dev/null 2>&1 || die "找不到 flutter（检查 PATH）"
}

# ---------------------------------------------------------------------------
# 设备选择
# ---------------------------------------------------------------------------
list_devices() {
  "$ADB" devices | awk 'NR>1 && $2=="device" {print "  "$1}'
  # 直接读 AVD 目录，不用 `flutter emulators`：后者启动慢，且输出是带表头的
  # 表格，解析起来脆弱（表头 "Id" 和提示文字很容易被误当成设备名）。
  if [ -x "$EMULATOR" ]; then
    local avds
    avds="$("$EMULATOR" -list-avds 2>/dev/null || true)"
    if [ -n "$avds" ]; then
      echo "可用模拟器（未启动）："
      echo "$avds" | sed 's/^/  /'
    fi
  fi
}

# 打印 adb 认到但未授权的设备，帮助用户知道要去手机上点“允许”。
warn_unauthorized() {
  local bad
  bad="$("$ADB" devices | awk 'NR>1 && $2!="device" && NF>1 {print "  "$1" ("$2")"}')"
  if [ -n "$bad" ]; then
    warn "以下设备未授权，请在手机屏幕上点「允许 USB 调试」："
    echo "$bad"
    echo
  fi
}

pick_device() {
  # 优先真机（形如序列号），其次模拟器（emulator-xxxx）。
  local real emu
  real="$("$ADB" devices | awk 'NR>1 && $2=="device" && $1 !~ /^emulator-/ {print $1; exit}')"
  emu="$("$ADB" devices | awk 'NR>1 && $2=="device" && $1 ~ /^emulator-/ {print $1; exit}')"
  if [ -n "$real" ]; then echo "$real"; return; fi
  if [ -n "$emu" ]; then echo "$emu"; return; fi
  echo ""
}

start_emulator() {
  [ -x "$EMULATOR" ] || die "找不到 emulator：$EMULATOR"
  if "$ADB" devices | awk 'NR>1 && $2=="device" && $1 ~ /^emulator-/ {exit 0} END{exit 1}'; then
    ok "模拟器已在运行"
    return
  fi
  info "启动模拟器 $AVD_NAME（首次约 1-2 分钟）…"
  # 不加 -no-window：开发时要能看见界面。
  # swiftshader_indirect 是软件渲染，兼容性最好；显卡驱动正常可去掉该参数换取性能。
  nohup "$EMULATOR" -avd "$AVD_NAME" -gpu swiftshader_indirect \
    >/tmp/nm-emulator.log 2>&1 &
  info "等待模拟器就绪…"
  "$ADB" wait-for-device
  # boot 完成才算真的可用
  for _ in $(seq 1 60); do
    if [ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; then
      ok "模拟器已就绪"
      return
    fi
    sleep 2
  done
  die "模拟器启动超时，日志见 /tmp/nm-emulator.log"
}

# ---------------------------------------------------------------------------
# 后端检查与端口映射
# ---------------------------------------------------------------------------
check_backend() {
  [ "${SKIP_BACKEND_CHECK:-0}" = "1" ] && return
  if curl -sf -m 5 "http://127.0.0.1:$BACKEND_PORT/actuator/health" >/dev/null 2>&1; then
    ok "后端在 127.0.0.1:$BACKEND_PORT 存活"
    return
  fi
  warn "后端未响应 127.0.0.1:$BACKEND_PORT/actuator/health"
  cat <<EOF

  请先启动后端（另开一个终端）：
    cd backend/nevermiss-admin && ./mvnw spring-boot:run

  助理页的流式回答还需要 AI 服务（注意清理代理变量，否则 httpx 会报
  Unknown scheme / Invalid port）：
    cd nevermiss-flashwake-ai && \\
      NO_PROXY="localhost,127.0.0.1" ALL_PROXY= all_proxy= \\
      .venv/bin/python -m uvicorn main:app --host 127.0.0.1 --port 8000

EOF
  read -r -p "  仍然继续？[y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]] || exit 1
}

setup_reverse() {
  local dev="$1"
  # adb reverse 让设备内的 127.0.0.1:PORT 指向开发机，因此 App 不需要知道
  # 开发机的局域网 IP，IP 变化也不用重新编译。
  "$ADB" -s "$dev" reverse "tcp:$BACKEND_PORT" "tcp:$BACKEND_PORT" >/dev/null
  ok "端口映射就绪：设备 localhost:$BACKEND_PORT → 开发机 $BACKEND_PORT"
}

# ---------------------------------------------------------------------------
# 主流程
# ---------------------------------------------------------------------------
main() {
  local arg="${1:-}"

  require_tools

  case "$arg" in
    --list|-l)
      echo "adb 已授权设备："
      list_devices
      warn_unauthorized
      exit 0
      ;;
    --emulator|-e)
      start_emulator
      arg=""
      ;;
    --help|-h)
      sed -n '3,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
  esac

  warn_unauthorized
  local dev="$arg"
  if [ -z "$dev" ]; then
    dev="$(pick_device)"
  fi
  if [ -z "$dev" ]; then
    die "没有可用设备。插上真机（并在手机上允许 USB 调试）或先用 --emulator 启动模拟器。"
  fi
  ok "使用设备：$dev"

  check_backend
  setup_reverse "$dev"

  info "启动 App（API=$API_BASE_URL）"
  echo "  热重载：r    热重启：R    退出：q"
  echo

  cd "$MOBILE_DIR"
  exec flutter run -d "$dev" --dart-define="NM_API_BASE_URL=$API_BASE_URL"
}

main "$@"
