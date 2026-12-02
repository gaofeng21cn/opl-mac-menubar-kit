# OPL 家族 macOS 状态栏与自动更新统一规范

本文件定义 One Person Lab 全家族原生 macOS 应用在 **Sparkle 2 自动更新提示** 与 **状态栏面板 UI 语言** 上的统一设计标准；代码级实现归口于 `OPLMacMenuBarKit`。

## 一、统一「主动、温和」自动更新体验

所有通过 `Info.plist` (`SUFeedURL` + `SUPublicEDKey` + `SUEnableAutomaticChecks = true` + `SUAutomaticallyUpdate = false` + `SUScheduledCheckInterval = 21600`) 分发的 macOS 应用统一遵循以下行为：

1. **检查时机**：
   - **定时检查**：每 6 小时自动后台检查一次。
   - **启动静默探测**：应用启动约 `20s` 后，若开启了自动检查且距离上次检查超过 `15m`，自动调用 `checkForUpdatesInBackground()`；无更新完全静默，不弹出系统提示框或抢占焦点。
2. **禁止冷不丁抢焦点弹窗**：
   - `supportsGentleScheduledUpdateReminders = true`，且 `standardUserDriverShouldHandleShowingScheduledUpdate` 返回 `false`。
   - **不使用** macOS 系统通知中心（`UNUserNotificationCenter`）推送干扰横幅。
3. **两层统一感知通道（免打扰但一眼可见）**：
   - **状态栏微角标 + Tooltip**：发现新版本时，在状态栏图标旁渲染 `5.5–6pt` 系统强调色（`controlAccentColor`）小圆点；鼠标悬停 tooltip 与辅助标签自动追加 ` · 发现新版本 vX.Y.Z`。
   - **面板 / 菜单内固定提示**：
     - SwiftUI `.window` 面板：固定位于 **Footer 顶部（控制行上方）**，展示 `arrow.down.circle.fill` + `发现新版本 vX.Y.Z` + `.borderedProminent` 按钮 `立即更新`。
     - 经典 `NSMenu` 状态栏应用：在状态摘要区下方展示可用菜单项 `发现新版本 vX.Y.Z — 立即更新…`。
     - 主窗口应用（如 `CodexModelManager`）：在侧边栏底部版本区与「设置 → 应用更新」同时呈现 `OPLMenuBarUpdateBanner`。
   - 用户点击「立即更新」或「检查更新」响应后，清除待处理微角标与横幅状态。

## 二、统一状态栏 Popover UI 语言（SwiftUI `.window`）

以 `OPL Fleet Agent` 的克制原生态风格为全家族基线，让跨应用用户“类似的功能永远在类似的位置找到”：

- **画布与分段**：宽度 `380pt`，macOS 15+ 使用 `.containerBackground(.regularMaterial, for: .window)`，分段内边距 `16pt`，分段之间使用满宽 `Divider()`，不嵌套多层自定义底色圆角大卡片。
- **标准五段骨架**：
  1. **Header（顶栏）**：左侧 `32×32` 应用图标 + 主标题（`.headline`）+ `7pt` 状态圆点与单行摘要（`.caption`）；右侧放置总开关或高频图标按钮。
  2. **Notice Banner（按需错误条）**：位于顶栏下方，使用 `OPLMenuBarErrorBanner` 统一呈现可关闭告警。
  3. **Primary Hero & Status Sections（核心业务区）**：按各应用定位展示核心指标/账号/开关。
  4. **Collapsible Sections（次级折叠区）**：统一采用 `OPLMenuBarCollapsibleSection` —— 左侧图标标题（`.subheadline.weight(.semibold)`）+ 右侧状态点/单行摘要 + 旋转 `90°` 的 `chevron.right`。
  5. **Standard Two-Row Footer（标准双行底栏）**：
     - `[按需]` `发现新版本 vX.Y.Z` + `立即更新` 横幅（控制行上方）。
     - **控制行**：左起放高频开关（如 `登录时启动`，统一 `.switch` + `.small`）或主入口；右端统一收口 **`gearshape` 更多菜单**（如有次级设置）+ 显式 **`power` 退出按钮**。
     - **版本元信息行**：左对齐显式版本 `vX.Y.Z (N)`（等宽 `.tertiary`）；右对齐直出 `arrow.down.circle` + **`检查更新` / `查看更新`**（不藏进二级齿轮菜单）。
