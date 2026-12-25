# NeverMiss Mobile 设计系统规范（M4 定稿基线）

> **状态**：M4-1 方向已获池鱼确认（六页共用规范；M4-1 仅以「首页 · 每日简报」作为样板页落地并完成真机前后截图对比，其余五页将在后续 M4 任务逐页迁移，不改动任何业务逻辑）。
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
| `NmInfoCard` | `ui/nm_feedback.dart` | 页面底部轻说明横幅（淡钴蓝渐白底 + 细边框 + 无阴影） | **Do**：保持全站底部说明区位置与轻质感一致 |
| `NmBottomSheet` / `NmContextMenu` / `NmSwipeAction` | `ui/nm_*.dart` | 底部抽屉（安全区+键盘避让）、触点自适应长按菜单、左滑操作 | 保持既有经过真机验证的交互与几何契约 |

---

## 6. 六页共用落地蓝图（M4 分阶段路线）

> **M4-1 范围红线**：本阶段仅定稿设计系统文档 + 落地共用 Token/Theme/组件基础设施 + **仅改造首页（每日简报）一页作为样板**完成真机前后截图对比；其余 5 页保持原样，待池鱼过目确认方向并在 M4-1 合并后，于后续任务逐页迁移。

| 页面 | 现有核心问题（旧 H5 遗留） | 新设计系统统一方案 | 落地阶段 |
|---|---|---|---|
| **1. 首页（每日简报）** | 48×48 无交互渐变装饰方块；厚重蓝紫渐变+光斑 AI 总结卡（白字难读）；4px 粗边框任务卡；四色随机彩虹文件卡；无框浮动月历 | 统一 `NmPageHeader` + 右侧紧凑日期徽章；三列等宽数字 `TODAY / WORKSPACE` 信号白卡；白底顶细强调条高可读 AI 每日总结卡；内嵌 3px 语义竖条精致任务卡；`NmCard` 包裹的居中圆形「今日」月历；去彩虹统一白底文件卡 | **M4-1 样板页（已落地）** |
| **2. AI 洞察** | 纯紫实底（`#7E22CE`）信号板视觉过重；4 色渐变图标块；分段筛选与说明卡蓝紫割裂 | 信号板改纯白抬升卡 + 钴蓝/轻强调指标；统一 `NmPageHeader`、`NmSectionHeader` 与 `NmBadge`；分段筛选采用品牌主色；保留展开推理与底部操作条结构 | M4 后续逐页落地 |
| **3. 历史记录** | 硬编码 `#C7D2FE` 边框浅靛 Hero 卡；手写页头与筛选下划线色相独立 | Memory Index 改用统一信号卡 + `NmPageHeader`；模式切换、搜索基线与筛选态统一走品牌主色；保留扁平列表行与时间轴回顾结构 | M4 后续逐页落地 |
| **4. 群聊来源** | 纯绿实底健康卡 + 圆形深绿环；卡片 `8px` 圆角与全站 `16px` 割裂；手写 `_stateCard`（`14px` 圆角）；独立绿色 `0.8x` 开关 | 健康卡改统一信号卡（保留 900ms 数字跳动与接收率语义绿点）；群组卡统一 `NmCard` 规范；平台徽章保留 `PlatformConfigs` 品牌色；开关与空/错态复用全局主题与 `NmStateView` | M4 后续逐页落地 |
| **5. 专属助理** | 橙色页头与主按钮；加载/错误态使用裸文本；悬浮输入栏阴影独立定义 | 统一 `NmPageHeader` 与品牌主色 CTA；空态/错误态接入 `NmStateView`；保留 Notion 风格悬浮胶囊输入栏并改用 `surfaceElevated` + `shadowFloating` | M4 后续逐页落地 |
| **6. 设置** | 深黑账号卡 + 橙色 Owner 徽章 + 蓝色底部说明卡三重色系打架；独立手写黑色 Switch；无 `NmPageHeader` | 统一 `NmPageHeader`；账号卡收敛为高质感中性卡片；面板改用 `NmSectionHeader` + 分组白卡或统一发丝分隔线；开关统一走 `SwitchTheme`；退出账号保持克制危险红 | M4 后续逐页落地 |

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

