# NeverMiss Mobile 设计系统规范（M4 定稿基线）

> **状态**：M4-1 设计系统定稿、M4-2a 核心页与手势/窗口规范、M4-2b 其余页面与登录页视觉重做、M4-2c 正式应用图标已全部落地收官（六大主页面、登录页、全站抽屉/弹窗与 Android/iOS 正式图标均已统一纳入 Calm Signal Workbench 规范，零业务逻辑改动）。
>
> **适用范围**：`mobile/` Flutter 移动工作台全部 6 个核心页（首页、AI 洞察、历史、群聊、助理、设置）、登录页及共用抽屉/弹窗组件。

---

## 1. 设计理念：克制信号工作台（Calm Signal Workbench）

NeverMiss 的核心价值是把嘈杂的群聊提炼成清晰的待办、文件与洞察。界面本身应当**安静、锐利、低噪**，而不是用高饱和色块制造新的视觉干扰。

本设计系统正式告别早期从 H5（uni-app）逐页直译遗留的**「一页一彩虹实底大卡」**风格（首页蓝紫渐变、洞察纯紫、历史靛蓝、群聊纯绿、助理亮橙、设置黑底），统一转向 **Linear / Apple 风格的极简现代工作台**：

1. **85% 中性画布与墨阶**：统一冷白灰画布（`#F7F8FA`）、纯白抬升表面（`#FFFFFF`）、柔和内嵌槽（`#F1F5F9`）与极细发丝边框（`rgba(15, 23, 42, 0.08)`），用留白、字重与边界建立层级，而非厚重阴影和大色块。
2. **10% 单一品牌主色（NeverMiss 钴蓝）**：全站 6 页与底部导航栏统一采用钴蓝（`#2563EB`）作为唯一主交互与焦点色，让用户跨页切换时形成连贯的产品心智。
3. **5% 语义信号克制点缀**：红（紧急/逾期/错误）、琥珀（即将到期/警告）、绿（健康/已完成）仅出现在**承载真实数据语义**的状态标记、进度条与提示条上，禁止用于装饰性卡片轮换或整块铺底。
4. **Light-first，Dark-ready**：M4-1 先将浅色模式打磨到位；所有新增语义色均封装在 `ThemeExtension<NmColors>` 中并预留 `NmColors.dark` 槽位，后续接入暗黑模式无需重构页面结构。

---

## 2. 色彩规范（Color System）

所有语义色均定义于 [`lib/ui/nm_theme.dart`](./lib/ui/nm_theme.dart) 的 `NmColors`（通过 `context.nmColors` 读取）及 [`lib/ui/nm_tokens.dart`](./lib/ui/nm_tokens.dart) 的 `NmTokens`。

### 2.1 中性表面与边界（Surfaces & Borders）

| 语义 Token (`NmColors`) | Light 值 | Dark 预留值 | 用途与规则 |
|---|---|---|---|
| `surfaceCanvas` | `#F7F8FA` | `#0B0F17` | 页面底层画布（`Scaffold` / `NmPage` 背景） |
| `surfaceCard` | `#FFFFFF` | `#111827` | 一级内容卡片、底部抽屉、对话框表面 |
| `surfaceSubtle` | `#F1F5F9` | `#1E293B` | 输入框填充、分段控件轨道、图标柔和底槽、次级标签底 |
| `surfaceElevated` | `#FFFFFF` | `#1F2937` | 悬浮底栏、长按上下文菜单、气泡浮层 |
| `borderHairline` | `rgba(15, 23, 42, 0.08)` | `rgba(248, 250, 252, 0.10)` | 标准 1px 卡片边界、按钮细边、控件描边 |
| `borderStrong` | `rgba(15, 23, 42, 0.14)` | `rgba(248, 250, 252, 0.18)` | 聚焦/强调边框、交互态描边 |
| `divider` | `rgba(15, 23, 42, 0.06)` | `rgba(248, 250, 252, 0.08)` | 列表项分隔线、卡片内部分区线、底栏顶边 |

### 2.2 文本墨阶（Ink Hierarchy）

| 语义 Token (`NmColors`) | Light 值 | Dark 预留值 | 对比度基准与用途 |
|---|---|---|---|
| `inkPrimary` | `#0F172A` | `#F8FAFC` | 页标题、卡片标题、核心正文与指标数字（WCAG AAA on white） |
| `inkSecondary` | `#475569` | `#CBD5E1` | 副标题、长正文说明、次级标签（WCAG AA+） |
| `inkMuted` | `#64748B` | `#94A3B8` | 元信息、时间戳、辅助说明、未激活 Tab（WCAG AA） |
| `inkPlaceholder` | `#94A3B8` | `#64748B` | 输入占位符、禁用文案、右侧轻量箭头 |
| `inkInverse` | `#FFFFFF` | `#0F172A` | 品牌主色按钮、深色激活胶囊上的反白文字 |

### 2.3 品牌主色与语义色（Brand & Semantic）

| 角色 | 主色 Token | Light 主色 | 浅底 Token | Light 浅底 | 浅边 Light | 合法用途 |
|---|---|---|---|---|---|---|
| **Brand（主交互）** | `brand` / `brandStrong` | `#2563EB` / `#1D4ED8` | `brandSoft` | `#EFF6FF` | `#DBEAFE` | 底栏激活态、主按钮、今日日期标、AI 品牌标识、焦点边框 |
| **Danger（紧急/错误）** | `danger` | `#DC2626` | `dangerSoft` | `#FEF2F2` | `#FEE2E2` | 逾期/紧急任务、高危操作（删除/退出）、错误态提示 |
| **Warning（临期/预警）** | `warning` | `#D97706` | `warningSoft` | `#FFFBEB` | `#FDE68A` | 即将截止任务、中等优先级、降级告警 |
| **Success（健康/完成）** | `success` | `#16A34A` | `successSoft` | `#F0FDF4` | `#DCFCE7` | 已开启接收、任务完成滑动反馈、健康/低优先级状态 |

### 2.4 色彩使用红线

- **禁止**在六页中再次使用全铺高饱和实底大卡（如旧版纯紫 `#7E22CE` 信号板、纯绿 `#16A34A` 健康卡、蓝紫大渐变配装饰光斑的摘要卡）。
- **禁止**按列表下标轮换随机彩虹底色（如旧版首页文件卡红/蓝/紫/绿四色轮换）。
- **允许例外**：第三方群聊平台标识（[`PlatformConfigs`](./lib/models/platform_config.dart) 中的飞书蓝、Slack 紫、Telegram 蓝、GitHub 深灰）仅用于平台徽章与平台分布条，属于外部品牌识别色，不纳入产品主色系统。
- **过渡期兼容**：`NmTokens` 中旧 H5 色阶常量（如 `purple600`、`green600`、`orange600`）在六页完成全量迁移前保留，避免尚未迁移的 5 个页面与既有单测破坏；新代码与已迁移页面必须优先使用 `context.nmColors` 或 `NmTokens` 语义常量。

---

## 3. 字体与排版规范（Typography Scale）

收编旧版散落在六页中的 19 种离散字号（`9 / 10 / 10.5 / 11 / 11.5 / 12 ... 42`），统一收敛为 **9 级排版角色**（定义于 [`lib/ui/nm_tokens.dart`](./lib/ui/nm_tokens.dart) 的 `NmTextStyles`）：

| 角色 (`NmTextStyles`) | 字号 | 字重 | 行高 | 字距 | 适用场景 |
|---|---|---|---|---|---|
| `displayMetric` | `28px` | `w700` | `1.10` | `-0.6` | Hero 核心大数字（强制 `tabularFigures`） |
| `metric` | `20px` | `w700` | `1.15` | `-0.4` | 信号条/多列指标数字（强制 `tabularFigures`） |
| `pageTitle` | `22px` | `w700` | `1.25` | `-0.4` | 六页统一页头主标题（禁止调用方覆写字号） |
| `sectionTitle` | `16px` | `w600` | `1.35` | `-0.2` | 页面区块标题（`NmSectionHeader`） |
| `cardTitle` | `15px` | `w600` | `1.40` | `-0.1` | 卡片主标题、列表主条目名称 |
| `body` | `14px` | `w400` | `1.65` | `0` | AI 每日摘要正文、说明文、多行内容阅读 |
| `bodyStrong` | `14px` | `w600` | `1.45` | `0` | 按钮文字、强调字段、展开/收起操作 |
| `caption` | `12px` | `w400` | `1.45` | `0` | 时间、来源群聊、文件大小、次级说明 |
| `label` | `12px` | `w600` | `1.30` | `0` | 徽章（`NmBadge`）、分段筛选、星期表头 |
| `micro` | `10.5px` | `w600` | `1.25` | `0.4` | 英文 Kicker（如 `TODAY / WORKSPACE`）、底栏标签、微角标 |

### 排版规则

- **等宽数字（Tabular Figures）**：所有计数、KPI、百分比、日期网格、时间戳、账号 ID 必须带 `FontFeature.tabularFigures()`，确保数字跳动（`NmAnimatedNumber`）与纵向列对齐时不发生水平抖动。
- **无多余装饰字距**：中文标题保持轻负字距（`-0.2` ~ `-0.4`）增强紧凑现代感；仅大写英文 Kicker 使用正字距（`0.4` ~ `0.6`）。

---

## 4. 间距、圆角、阴影与动效（Layout, Radius, Elevation & Motion）

### 4.1 间距刻度（4pt 网格，`NmSpace`）

| Token | 数值 | 典型用途 |
|---|---|---|
| `NmSpace.xxs` | `4px` | 图标与紧凑文字间距、标题与副标题间距 |
| `NmSpace.xs` | `8px` | 同组标签间距、卡片内元信息行距 |
| `NmSpace.sm` | `12px` | 卡片列表项间距（`cardGap`）、图标与正文水平间距、区块标题与内容间距 |
| `NmSpace.md` | `16px` | 页面左右安全边距（`pageX`）、标准卡片内边距（`cardPadding`）、主要块间距离 |
| `NmSpace.lg` | `20px` | 重点卡片内边距、中型区块留白 |
| `NmSpace.xl` | `24px` | 一级区块垂直间距（`sectionGap`） |
| `NmSpace.xxl` | `32px` | 页面空态上下呼吸留白 |

- **内容列最大宽度**：`NmTokens.pageMaxWidth = 480px`（大屏/平板自动居中）。
- **最小触控热区**：`NmTokens.touchTarget = 44px`（按钮、底栏项、可点击行、弹窗操作项）。

### 4.2 圆角刻度（5 档收敛）

| Token | 数值 | 用途 |
|---|---|---|
| `NmTokens.radiusSm` | `8px` | 微徽章、图标内槽（28–36px）、月历单元格、紧凑内嵌按钮 |
| `NmTokens.radiusMd` | `12px` | 列表型卡片（任务卡、文件卡）、输入框、主按钮、内嵌提示条 |
| `NmTokens.radiusLg` | `16px` | 一级容器卡（`NmCard`、AI 摘要卡、月历卡、说明卡 `NmInfoCard`、长按菜单） |
| `NmTokens.radiusXl` | `22px` | 特色大卡片 / 弹层容器 |
| `NmTokens.radiusPill` | `999px` | 胶囊标签（`NmBadge`）、分段控件、底栏激活指示条、抽屉拖拽条 |

### 4.3 阴影与层级（3 级）

| 层级 | Token | 视觉定义 | 用途 |
|---|---|---|---|
| **Level 0（扁平）** | 无阴影 | 仅背景色或 1px `borderHairline` | 列表行、内嵌槽、状态提示条、`NmInfoCard` |
| **Level 1（轻抬升）** | `NmTokens.shadowSubtle` | `0 1px 2px rgba(15,23,42,.04)` + `0 4px 12px rgba(15,23,42,.03)` | 标准白卡（`NmCard`、信号条、任务卡、文件卡） |
| **Level 2（浮层）** | `NmTokens.shadowFloating` | `0 8px 28px rgba(15,23,42,.10)` | 悬浮底栏输入胶囊、长按上下文菜单、底部抽屉 |

### 4.4 动效原则

- **继续禁用页面块级入场动画**（淡入/上浮）：由系统页面切换承担过渡，避免约束塌陷与视觉拖沓。
- **保留有信息含义的动效**：`NmAnimatedNumber`（数字统计跳动）、`NmPulseBreath`（骨架加载呼吸脉冲）。
- **保留即时交互反馈**：`NmPressable`（按压微缩）、`NmSwipeAction`（左滑操作）、`AnimatedContainer`（Tab / 分段切换 `200ms`）。

---

## 5. 六页共用组件规范（Component Catalog）

| 组件 | 所在文件 | 规范职责 | Do / Don't |
|---|---|---|---|
| `NmTheme.light()` / `NmColors` | `ui/nm_theme.dart` | 全局 Material 3 `ThemeData` 与语义色 `ThemeExtension` | **Do**：`MaterialApp` 统一挂载，避免 M3 默认色泄漏到 Switch/Button/Dialog |
| `NmPage` | `ui/nm_page_chrome.dart` | 统一页面画布（`surfaceCanvas`）、`Material` 祖先、`SafeArea`、480px 居中与底栏避让 | **Don't**：不要在业务页裸套重复背景色或自行计算底部留白 |
| `NmPageHeader` | `ui/nm_page_chrome.dart` | 六页统一页头：左侧 `pageTitle`（22px/700）+ 可选副标题 + 右侧轻量 `trailing` / `actions` | **Do**：六页一律复用；**Don't**：禁止各页手写不同字号/左缩进页头或 48×48 装饰渐变方块 |
| `NmSectionHeader` | `ui/nm_page_chrome.dart` | 统一区块标题行：`sectionTitle`（16px/600）+ 可选前缀小图标 + 右侧 `NmBadge` 或紧凑控制组 | **Do**：区块标题与内容固定间隔 `12px` |
| `NmTabBar` | `main.dart` | 底部 6 页导航栏：毛玻璃质感纯白表面 + 1px 顶边 + 统一品牌钴蓝激活态 + 实心/线框图标切换 | **Do**：保留 `ValueKey('nm-tabbar')` 与贴底几何契约 |
| `NmCard` | `ui/nm_controls.dart` | 标准抬升白卡（`surfaceCard` + `borderHairline` + `shadowSubtle` + `radiusLg`） | **Do**：支持 `padding` / `radius` / `bordered` 定制；**Don't**：禁止再造不同圆角/边框的匿名白卡 |
| `NmBadge` | `ui/nm_feedback.dart` | 统一语义胶囊标签（`neutral` / `brand` / `danger` / `warning` / `success`，支持前导圆点或小图标） | **Do**：替换各页零散的计数徽章、状态标签与时间标签 |
| `NmButton` / `NmField` | `ui/nm_controls.dart` | 44px 最小触控高度的主按钮与统一圆角输入框 | **Do**：统一走主题主色与聚焦描边 |
| `NmStateView` | `ui/nm_state.dart` | 统一加载态 / 空态 / 错误态（含居中几何保证与重试入口） | **Do**：所有列表与数据区共用；**Don't**：群聊/助理页不再手写 `_stateCard` 或裸文字错误行 |
| `NmInfoCard` | `ui/nm_feedback.dart` | 轻量说明横幅组件（淡钴蓝渐白底 + 细边框 + 无阴影） | **Do**：仅用于需要显著强调的功能提示；**Don't**：禁止作为页面底部无信息增量的装饰性填充卡（首页/洞察底部说明卡已移除，群聊与设置的事实性数据边界声明收敛为极简底部轻脚注） |
| `NmBottomSheet` / `NmContextMenu` / `NmSwipeAction` | `ui/nm_*.dart` | 底部抽屉（安全区+键盘避让）、触点自适应长按菜单、左滑操作 | 保持既有经过真机验证的交互与几何契约 |

---

## 6. 六页共用落地蓝图（M4 分阶段路线）

> **落地总览**：M4-1（设计系统 + 首页样板）、M4-2a（AI 洞察 + 专属助理 + 手势/窗口规范）、M4-2b（历史 + 群聊 + 设置 + 登录页 + 全局弹窗与底部精简）与 **M4-2c（正式应用图标）** 已全量收官。

| 页面 | 现有核心问题（旧 H5 遗留） | 新设计系统统一方案 | 落地阶段 |
|---|---|---|---|
| **1. 首页（每日简报）** | 48×48 无交互渐变装饰方块；厚重蓝紫渐变+光斑 AI 总结卡（白字难读）；4px 粗边框任务卡；四色随机彩虹文件卡；无框浮动月历；底部装饰性说明卡 | 统一 `NmPageHeader` + 右侧紧凑日期徽章；三列等宽数字 `TODAY / WORKSPACE` 信号白卡；白底顶细强调条高可读 AI 每日总结卡；内嵌 3px 语义竖条精致任务卡；`NmCard` 包裹的居中圆形「今日」月历；去彩虹统一白底文件卡；接入下拉刷新、左滑互斥与 `TimelineSheet` 窗口规范；移除底部无意义说明卡 | **M4-1 + M4-2a + M4-2b（已落地）** |
| **2. AI 洞察** | 纯紫实底（`#7E22CE`）信号板视觉过重；4 色渐变图标块；分段筛选与说明卡蓝紫割裂；卡片底部与左滑「标记处理」重复；底部装饰性说明卡 | 信号板改纯白抬升卡 + 顶部 3px 钴蓝细强调条（保留三项 `NmAnimatedNumber` 动画）；统一 `NmPageHeader`、`NmSectionHeader` 与 `NmBadge`；分段筛选采用品牌主色；**左滑 `NmSwipeAction` 承接「标记处理」并在 `InsightDetailSheet` 头部提供兜底按钮，卡片底部精简为单行「分析依据 \| 查看原文」**；移除底部说明卡 | **M4-2a + M4-2b（已落地）** |
| **3. 历史记录** | 硬编码 `#C7D2FE` 边框浅靛 Hero 卡；手写页头与筛选下划线色相独立；裸 `showModalBottomSheet` 详情抽屉 | 统一 `NmPageHeader` + 下拉刷新；Memory Index 改用统一白底抬升信号卡；筛选面板收敛为分段胶囊 + 内嵌搜索槽 + 品牌态筛选项；保留扁平列表行（`HistoryRecordCard`）与时间轴回顾；`HistoryDetailSheet` 纳入 `NmBottomSheet.showDraggable` 统一窗口规范 | **M4-2b（已落地）** |
| **4. 群聊来源** | 纯绿实底健康卡 + 圆形深绿环；卡片 `8px` 圆角与全站 `16px` 割裂；手写 `_stateCard`（`14px` 圆角）；独立绿色 `0.8x` 开关；底部厚重说明卡 | 统一 `NmPageHeader` + 下拉刷新；健康卡改白底抬升信号卡 + 语义绿柔环（保留 `SOURCE HEALTH` 与 900ms 动画）；群组卡统一 `NmCard` 与全局钴蓝 `Switch`；平台徽章保留 `PlatformConfigs` 品牌色；空/错态复用 `NmStateView`；底部收敛为极简轻脚注 | **M4-2b（已落地）** |
| **5. 专属助理** | 橙色页头与主按钮；加载/错误态使用裸文本；悬浮输入栏阴影独立定义；子抽屉与弹窗未走统一规范 | 统一 `NmPageHeader` 与品牌钴蓝 CTA；列表支持下拉刷新与 `NmStateView`；保留长按上下文菜单（重命名改走 `NmDialog.prompt`）；聊天全屏抽屉 / 会话列表 / 参考文件选择器 / 工具与来源详情抽屉全部统一至 `NmBottomSheet` + 品牌钴蓝 + 侧滑返回 | **M4-2a（已落地）** |
| **6. 设置** | 深黑账号卡 + 橙色 Owner 徽章 + 蓝色底部说明卡三重色系打架；独立手写黑色 Switch；无 `NmPageHeader`；裸 `showDialog` / `showModalBottomSheet` | 统一 `NmPageHeader` + 下拉刷新；账号卡收敛为白底抬升卡 + 钴蓝 `Owner` 徽章；面板改用 `NmSectionHeader` + 分组 `NmCard`；开关统一走 `SwitchTheme`；退出/下载目录弹窗改 `NmDialog.show`，数据使用说明改 `NmBottomSheet.showCompact`；底部说明收敛为轻脚注 | **M4-2b（已落地）** |
| **7. 登录页** | 含块级入场滑入动效与硬编码过渡色阶 | 纳入 `NmColors` / `NmSpace` / `NmTextStyles`，移除块级入场动效，保持 `NmCard` + 钴蓝品牌标与极简登录表单 | **M4-2b（已落地）** |

---

## 7. 工程与质量守门约束

1. **单文件体量**：`mobile/lib/` 下所有 Dart 文件持续遵守 `< 15KB` 约束（延续 M3-#12）。
2. **零业务逻辑变更**：设计系统迁移仅作用于样式、布局与展示组件，不改动 API 契约、缓存键、派生规则与交互语义。
3. **单测守门**：[`test/design_system_test.dart`](./test/design_system_test.dart) 固定 `NmTheme.light()`、`NmColors.light/dark`、关键字阶/间距/圆角常量及 `NmPageHeader` / `NmSectionHeader` / `NmBadge` / 首页样板渲染契约，防止后续迭代退化。
4. **验证标准**：`flutter analyze` 0 issues、`flutter test` 全绿、三端 CI 全绿，并附样板页真机改造前后截图对比。

---

## 8. M4-1 首页样板真机前后对比（RMX5060）

以下对比图在同一台真机（`RMX5060`，1264×2780）与同一后端数据状态下实拍（左：`main@d87e8c5` 改造前；右：`feat/m4-design-system` 改造后；预览图独立存放于 `mobile/design-system-preview/`，未配置在 `pubspec.yaml` 的 `assets:` 中，不增加安装包体积）：

### 首屏（页头 · Today 信号卡 · AI 每日总结 · 今日关键任务 · 月历切换）

![M4-1 首页首屏真机前后对比](./design-system-preview/home_before_after_top.png)

### 滚动区（工作日程表月历 · 今日收集的文件 · AI 智能驱动说明卡 · 底部导航栏）

![M4-1 首页滚动区真机前后对比](./design-system-preview/home_before_after_bottom.png)

---

## 9. 滑动手势体验规范（M4-2a 落地）

定义于 [`lib/ui/nm_gestures.dart`](./lib/ui/nm_gestures.dart) 与 [`lib/ui/nm_swipe_action.dart`](./lib/ui/nm_swipe_action.dart)：

| 手势能力 | 实现组件 / 常量 | 规范标准 |
|---|---|---|
| **滚动惯性与回弹** | `NmScrollPhysics.bouncing` / `bouncingAlwaysScrollable` | 全站列表与抽屉统一采用快速减速弹性回弹（`BouncingScrollPhysics(decelerationRate: fast)`），消除硬边缘光晕；支持下拉刷新的页面配 `AlwaysScrollableScrollPhysics`，内容不足一屏亦可自然弹性下拉 |
| **下拉刷新** | `NmPage(onRefresh: ...)` / `NmRefreshIndicator` | 首页、AI 洞察、助理会话列表统一接入，品牌钴蓝指示器 + 纯白底 + 触发时 `HapticFeedback.selectionClick()` |
| **滑动快捷操作** | `NmSwipeAction` + `NmSwipeGroupController` | 适用于非破坏性快捷处理（首页任务完成、洞察归档）：支持速度甩动吸附（`vx <= -280` 展开、`vx >= 280` 关闭）、同组互斥收起、展开态轻点卡片优先收起、轻触觉反馈；**破坏性操作（助理会话删除）仍坚持长按 `NmContextMenu` 防误触** |
| **侧滑返回** | `NmEdgeSwipeBack` | 统一挂载于二级全屏/详情抽屉，仅响应左边缘 `0..28px` 起始向右拖；跟手位移 + 轻微降透明，拖过 `28%` 屏宽或右甩 `>= 360px/s` 关闭弹层，否则 `200ms` 标准曲线弹性回弹，并完整兼容系统返回键 |

### 手势冲突裁决规则

1. **垂直滚动 vs 下拉刷新**：仅当滚动位置处于顶部（`scrollOffset <= 0`）且向下拉时触发刷新。
2. **垂直滚动 vs 列表左滑操作**：由 Flutter Gesture Arena 按水平/垂直主轴分离；关闭态向右拖动直接归零不抢手势。
3. **卡片左滑 / 横向画廊 vs 左边缘侧滑返回**：`NmEdgeSwipeBack` 严格限制在屏幕最左 `28px` 热区且仅响应右滑位移，不与内容区左滑或横向滚动冲突。
4. **流式聊天滚动 vs 自动跟随**：`ChatSheet` 保留用户向上触摸即立刻暂停自动跟随（`_following = false`），向下滑回底部或点击「最新内容」恢复跟随。

---

## 10. 窗口与弹层规范（M4-2a 落地）

定义于 [`lib/ui/nm_bottom_sheet.dart`](./lib/ui/nm_bottom_sheet.dart)、[`lib/ui/nm_dialog.dart`](./lib/ui/nm_dialog.dart) 与 [`lib/ui/nm_context_menu.dart`](./lib/ui/nm_context_menu.dart)：

| 窗口层级 | 组件 | 圆角 | 遮罩 (`barrierColor`) | 进出动画 | 安全区与键盘避让 |
|---|---|---|---|---|---|
| **Layer 1：固定/全屏抽屉** | `NmBottomSheet.show` | 顶部 `24px` (`sheetTopRadius`) | `NmTokens.scrim` (`rgba(15,23,42,0.45)`) | `280ms` `easeStandard` 进 / `220ms` `easeInCubic` 出 | 打开前读取 `topInset` 严守状态栏下沿；无补间 `Padding(bottom: viewInsets.bottom)` 即时避让键盘；底部由 `SafeArea(top: false)` 避让手势条；支持左边缘侧滑返回 |
| **Layer 1：紧凑自适应抽屉** | `NmBottomSheet.showCompact` | 顶部 `24px` | `NmTokens.scrim` | 同上 | 自适应内容高度并自动钳制在状态栏与键盘之间，替代所有裸 `showModalBottomSheet` |
| **Layer 1：两段吸附抽屉** | `NmBottomSheet.showDraggable` | 顶部 `24px` | `NmTokens.scrim` | 同上 | 半屏/全屏两段吸附（如日程时间线 `0.65 ↔ 0.92`），顶部严守 `topInset`，支持左边缘侧滑返回 |
| **Layer 2：居中模态弹窗** | `NmDialog.show` / `NmDialog.prompt` | `20px` (`dialogRadius`) | `NmTokens.scrim` | `220ms` 淡入 + `0.94→1.0` 缩放 (`easeStandard`) | 外层 `SafeArea` + `viewInsets.bottom` 自动避让键盘，超长内容可滚动，最大宽 `360px` |
| **Layer 3：触点菜单** | `NmContextMenu.show` | `16px` (`radiusLg`) | 透明遮罩 | `120ms` 触点淡入微缩放 | 贴合手指触点并自动翻转防止贴边溢出 |

- 所有底部抽屉统一使用 `NmSheetDragHandle`（36×4 居中胶囊）与 `NmSheetHeader`（左标题/副标题 + 右 44×44 关闭热区），禁止在子内容重复绘制第二条拖拽条。

---

## 11. M4-2a 核心页、手势与窗口实机验收序列（RMX5060）

### AI 洞察改造前后对比

![M4-2a AI 洞察真机前后对比](./design-system-preview/m4_2a_insights_before_after.png)

### 手势与底部抽屉体系（时间线吸附抽屉 · 洞察左滑操作 · 场景还原 78% · 紧凑工具抽屉）

![M4-2a 手势与抽屉序列](./design-system-preview/m4_2a_gestures_and_sheets.png)

### 专属助理与窗口/键盘避让序列（会话分组卡 · 长按菜单 · 重命名弹窗 · 全屏聊天与键盘避让）

![M4-2a 专属助理与窗口序列](./design-system-preview/m4_2a_assistant_and_windows.png)

---

## 12. M4-2b 其余页面、登录页与全局精简验收序列（RMX5060 & Android）

### 历史记录 & 已连接群组改造前后对比

![M4-2b 历史与群组真机前后对比](./design-system-preview/m4_2b_history_groups_before_after.png)

### 设置页改造前后对比、底部轻脚注与登录页

![M4-2b 设置与登录页实机对比](./design-system-preview/m4_2b_settings_login_before_after.png)

### 全站统一窗口与弹窗（记录详情两段吸附 · 数据使用说明紧凑抽屉 · 退出账号居中弹窗）

![M4-2b 全站统一窗口与弹窗](./design-system-preview/m4_2b_windows_unified.png)

### 交互去重与底部精简（AI 洞察单行操作条 · 场景还原头部兜底「标记处理」 · 移除冗余底部说明卡）

![M4-2b 交互去重与底部精简](./design-system-preview/m4_2b_polish_cleanup.png)

---

## 13. M4-2c 正式应用图标与真机桌面验收（RMX5060）

- **设计规范**：NeverMiss 品牌钴蓝对角渐变底（`#3B82F6` → `#2563EB` → `#1A3594`）+ 白色立体折带 `N` + 右上角 4 点 AI 信号星芒（`✦`），全部图形收束于 Android `66dp` 自适应安全圈内；同步提供 Android API 26+ 三层自适应矢量（`background` / `foreground` / `monochrome`）、Android 12+ 钴蓝启动过渡、5 档传统方/圆位图及 iOS 全 15 尺寸不透明 RGB 图标（无 Alpha 通道），矢量母版见 [`nevermiss_app_icon_master.svg`](./design-system-preview/nevermiss_app_icon_master.svg)。

### 改造前后对比与 RMX5060 真机桌面 / 系统应用详情

![M4-2c 正式图标真机桌面验收](./design-system-preview/m4_2c_rmx5060_real_device.png)

### 多蒙版、Android 13+ 单色主题与微尺寸（72–20px）校样

![M4-2c 图标多蒙版与微尺寸校样](./design-system-preview/m4_2c_icon_spec_sheet.png)





