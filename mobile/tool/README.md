# 开发运行说明（Flutter 移动端）

## 一条命令跑起来

```bash
cd mobile
./tool/dev-run.sh
```

脚本会依次完成：挑设备 → 检查后端 → 建立端口映射 → `flutter run`。

## 常用变体

```bash
./tool/dev-run.sh <device-id>        # 指定设备，如 emulator-5554（真机 id 用 flutter devices 查）
./tool/dev-run.sh --emulator         # 启动 nm_test 模拟器后再跑
./tool/dev-run.sh --list             # 只列出可用真机与模拟器
./tool/dev-run.sh --help             # 用法
```

## 热重载

`flutter run` 起来后，改代码**不需要重新安装**：

| 按键 | 作用 |
| --- | --- |
| `r` | 热重载（秒级生效，保留当前页面状态） |
| `R` | 热重启（状态重置） |
| `q` | 退出 |

这是日常改 UI 的主要方式，比每次装 APK 快得多。

## 为什么需要 `adb reverse`

App 里的 API 地址是 `http://127.0.0.1:8080`。对**设备**而言 `127.0.0.1` 是它自己，
所以脚本执行 `adb reverse tcp:8080 tcp:8080`，把设备的 8080 转发到开发机。

这样做的好处是不依赖开发机的局域网 IP——**IP 变了不用重新编译**。代价是
**每次重新插拔 USB 后要重新执行**（脚本会自动做）。

## 启动后端与 AI 服务

脚本会检查后端；若未启动，会打印以下命令：

```bash
# 后端
cd backend/nevermiss-admin && ./mvnw spring-boot:run

# AI 服务（助理页的流式回答需要）
cd nevermiss-flashwake-ai && \
  NO_PROXY="localhost,127.0.0.1" ALL_PROXY= all_proxy= \
  .venv/bin/python -m uvicorn main:app --host 127.0.0.1 --port 8000
```

> AI 服务那两个环境变量不能省。本机 `ALL_PROXY=socks://...` 会让 httpx 报
> `Unknown scheme`，`NO_PROXY` 里的 `[::1]` 会让它报 `Invalid port: ':1]'`。
> 清掉这两个变量即可。

## 真机 / 模拟器怎么选

| 场景 | 建议 |
| --- | --- |
| 日常改 UI、调样式 | **模拟器**（秒级热重载，不占手机） |
| 触发真机专属行为 | **真机** |

已知的真机差异：

- **真我 Neo7（RMX5060 / Android 16 / 天玑9300+）**：厂商 Vulkan 驱动不完整，
  Impeller 会**启动即闪退**，因此 manifest 中关闭了 Impeller。
  详见 `android/app/src/main/AndroidManifest.xml` 的注释。
- 模拟器用软件渲染，不会遇到该问题，所以**模拟器通过不代表真机通过**。

### ⚠️ 已知技术债：Impeller opt-out 将被移除

`flutter run` 会输出：

```
[Action Required]: Impeller opt-out deprecated.
These options are going to go away in an upcoming Flutter release.
```

即 `EnableImpeller=false` 这个开关在未来 Flutter 版本中会失效。届时需要重新评估：
若该机型的 Vulkan 驱动已修复（系统更新后可能改善），可移除该开关；否则需寻找
其他渲染后端配置方式。**在升级 Flutter 前务必先在真机上验证。**

## 排查

```bash
adb kill-server && adb start-server && adb devices   # 设备识别异常
adb reverse --list                                    # 确认端口映射
adb reverse tcp:8080 tcp:8080                         # 重建映射
```

设备显示 `unauthorized` 时，在手机屏幕上点「允许 USB 调试」。

## 相关工具

| 脚本 | 用途 |
| --- | --- |
| `tool/dev-run.sh` | 本文件所述：开发运行 |
| `tool/check_release_manifest.sh` | 校验 release 包权限、且未携带明文放行配置 |
