#if os(macOS)
import AppKit
import OPLMacMenuBarKit
import SwiftUI

public struct FleetBridgeStripLabel: View {
    public let symbolName: String
    public let stripText: String
    public let hasUpdate: Bool
    public let hasWarning: Bool

    public init(
        symbolName: String,
        stripText: String,
        hasUpdate: Bool = false,
        hasWarning: Bool = false
    ) {
        self.symbolName = symbolName
        self.stripText = stripText
        self.hasUpdate = hasUpdate
        self.hasWarning = hasWarning
    }

    public var body: some View {
        OPLMenuBarBadgedLabel(hasUpdate: hasUpdate) {
            HStack(spacing: 4) {
                Image(systemName: hasWarning ? "exclamationmark.triangle.fill" : symbolName)
                if !stripText.isEmpty {
                    Text(stripText)
                        .font(.caption.monospacedDigit())
                }
            }
        }
    }
}

public struct FleetBridgeUnifiedPopover<ExtraDiagnostics: View>: View {
    public let state: FleetBridgeState
    @Binding public var selectedTab: FleetBridgeTab
    @ObservedObject public var updater: OPLAppUpdater
    public let appName: String
    public let versionLabel: String?
    public let onSendAction: (FleetBridgeActionCommand) -> Void
    public let onToggleCooperation: (Bool) -> Void
    public let onToggleNotifications: (Bool) -> Void
    public let notificationsEnabled: Bool
    public let onRefresh: () -> Void
    public let onQuit: () -> Void
    private let extraDiagnostics: ExtraDiagnostics

    public init(
        state: FleetBridgeState,
        selectedTab: Binding<FleetBridgeTab>,
        updater: OPLAppUpdater,
        appName: String,
        versionLabel: String? = nil,
        notificationsEnabled: Bool = true,
        onSendAction: @escaping (FleetBridgeActionCommand) -> Void,
        onToggleCooperation: @escaping (Bool) -> Void,
        onToggleNotifications: @escaping (Bool) -> Void,
        onRefresh: @escaping () -> Void,
        onQuit: @escaping () -> Void,
        @ViewBuilder extraDiagnostics: () -> ExtraDiagnostics
    ) {
        self.state = state
        self._selectedTab = selectedTab
        self.updater = updater
        self.appName = appName
        self.versionLabel = versionLabel
        self.notificationsEnabled = notificationsEnabled
        self.onSendAction = onSendAction
        self.onToggleCooperation = onToggleCooperation
        self.onToggleNotifications = onToggleNotifications
        self.onRefresh = onRefresh
        self.onQuit = onQuit
        self.extraDiagnostics = extraDiagnostics()
    }

    private var effectiveTab: FleetBridgeTab {
        if state.availableTabs.contains(selectedTab) {
            return selectedTab
        }
        return state.availableTabs.first ?? .fleet
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection

            if let err = state.hostPayload?.lastError, !err.isEmpty {
                Divider()
                OPLMenuBarErrorBanner(message: err, tint: .red)
            } else if let host = state.hostPayload, (host.flowNeedsActionCount > 0 || host.flowBlockedCount > 0) {
                Divider()
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)
                    Text("Flow 待拍板 \(host.flowNeedsActionCount) 项 · 阻塞 \(host.flowBlockedCount) 项")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Button("打开看板") {
                        onSendAction(FleetBridgeActionCommand(targetSlot: .host, action: "open_flow_dashboard"))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                }
                .padding(.horizontal, OPLMenuBarStyle.sectionPadding)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.1))
            }

            if state.availableTabs.count >= 2 {
                Divider()
                Picker("舰桥模块", selection: $selectedTab) {
                    ForEach(state.availableTabs) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, OPLMenuBarStyle.sectionPadding)
                .padding(.vertical, 10)
            }

            Divider()

            switch effectiveTab {
            case .fleet:
                FleetDispatchTabView(host: state.hostPayload, onSendAction: onSendAction)
            case .fuel:
                FleetFuelPulseTabView(
                    agent: state.agentPayload,
                    gateway: state.gatewayPayload,
                    onSendAction: onSendAction
                )
            case .link:
                FleetLinkWorkbenchTabView(link: state.linkPayload, onSendAction: onSendAction)
            }

            Divider()

            footerSection
        }
        .oplMenuBarSurface(width: 400)
    }

    private var headerSection: some View {
        let title = state.isUnifiedBridgeMode ? "OPL Fleet Bridge" : appName
        let subtitle = buildHeaderSubtitle()
        let dotColor: Color = state.hasAttentionWarning ? .orange : .green

        return OPLMenuBarHeader(
            title: title,
            subtitle: subtitle,
            systemImage: state.statusSymbolName,
            statusColor: dotColor
        ) {
            HStack(spacing: 6) {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(.borderless)
                .help("刷新舰队与配额状态")
            }
        }
    }

    private func buildHeaderSubtitle() -> String {
        var parts: [String] = []
        if let host = state.hostPayload {
            if !host.daemonAlive {
                return "宿主守护服务未运行"
            }
            if !host.nodes.isEmpty {
                parts.append("\(host.onlineNodeCount)/\(host.nodes.count) 舰在线")
            }
            if host.totalActiveTasks > 0 {
                parts.append("\(host.totalActiveTasks) 个执行中任务")
            }
        }
        if let agent = state.agentPayload, agent.tokensPerSecond >= 0.5 {
            parts.append(String(format: "%.1f tok/s", agent.tokensPerSecond))
        }
        if let link = state.linkPayload, link.connectedDevices > 0 {
            parts.append("\(link.connectedDevices) 台移动设备已连")
        }
        return parts.isEmpty ? "舰队就绪 · 实时感知已开启" : parts.joined(separator: " · ")
    }

    private var footerSection: some View {
        OPLMenuBarFooter(
            updater: updater,
            appName: appName,
            versionLabel: versionLabel,
            onQuit: onQuit
        ) {
            HStack(spacing: 8) {
                Button("Flow 看板") {
                    onSendAction(FleetBridgeActionCommand(targetSlot: .host, action: "open_flow_dashboard"))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if state.gatewayPayload != nil {
                    Button("网关配置") {
                        onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "open_gateway_window"))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        } moreMenu: {
            Toggle(
                "合并舰队组件为单状态栏图标",
                isOn: Binding(
                    get: { state.cooperationEnabled },
                    set: { onToggleCooperation($0) }
                )
            )
            Toggle(
                "任务投递与唤醒消息通知",
                isOn: Binding(
                    get: { notificationsEnabled },
                    set: { onToggleNotifications($0) }
                )
            )
            Divider()
            extraDiagnostics
        }
    }
}

// MARK: - Tab 1: Fleet Nodes & Task Dispatches

public struct FleetDispatchTabView: View {
    public let host: FleetHostSlotPayload?
    public let onSendAction: (FleetBridgeActionCommand) -> Void

    public init(
        host: FleetHostSlotPayload?,
        onSendAction: @escaping (FleetBridgeActionCommand) -> Void
    ) {
        self.host = host
        self.onSendAction = onSendAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let host {
                // 1. Fleet Nodes Section
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("算力舰队节点", systemImage: "server.rack")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(host.onlineNodeCount)/\(host.nodes.count) 在线")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    if host.nodes.isEmpty {
                        Text("尚未在当前实例检测到已批准的 Fleet 算力节点。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(host.nodes.prefix(6)) { node in
                                nodeRow(node)
                            }
                        }
                    }
                }

                Divider()

                // 2. Recent Dispatches ("Who dispatched what to whom")
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("任务投递流", systemImage: "paperplane")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if host.remoteRunningJobs > 0 {
                            Text("\(host.remoteRunningJobs) 个在途")
                                .font(.caption)
                                .foregroundStyle(Color.accentColor)
                                .monospacedDigit()
                        }
                    }

                    if host.recentDispatches.isEmpty {
                        Text("近期暂无跨节点任务投递记录。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(host.recentDispatches.prefix(5)) { item in
                                dispatchRow(item)
                            }
                        }
                    }
                }
            } else {
                Text("正在连接 OPL Fleet Host 守护进程…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(OPLMenuBarStyle.sectionPadding)
    }

    private func nodeRow(_ node: FleetBridgeNodeItem) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(nodeDotColor(node.liveState))
                .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(node.displayName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    if let site = node.site, !site.isEmpty {
                        Text(site)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }
                }
                HStack(spacing: 4) {
                    Text(node.liveState.label)
                    if let leaseOwner = node.activeLeaseOwner, !leaseOwner.isEmpty {
                        Text("· 租约 \(leaseOwner)")
                    } else if let hw = node.hardwareSummary, !hw.isEmpty {
                        Text("· \(hw)")
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 4)

            if !node.isLocal {
                if node.liveState == .sleepingWakeable || (!node.liveState.isOnline && node.wakeCapable) {
                    Button("唤醒") {
                        onSendAction(
                            FleetBridgeActionCommand(
                                targetSlot: .host,
                                action: "wake_node",
                                arguments: ["node_id": node.nodeId]
                            )
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                } else if node.liveState.isOnline && node.liveState != .leased && node.sleepCapable {
                    Button("休眠") {
                        onSendAction(
                            FleetBridgeActionCommand(
                                targetSlot: .host,
                                action: "sleep_node",
                                arguments: ["node_id": node.nodeId]
                            )
                        )
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func dispatchRow(_ item: FleetBridgeDispatchItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(dispatchDotColor(item.status))
                .frame(width: 6, height: 6)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(item.routeLineText)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    Text(dispatchBadgeText(item))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(item.status == .failed || item.status == .timedOut ? .red : .secondary)
                }
                Text(item.commandSummary.isEmpty ? "(无命令摘要)" : item.commandSummary)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func nodeDotColor(_ state: FleetNodeLiveState) -> Color {
        switch state {
        case .readyLan, .readyTailscale: return .green
        case .leased: return .accentColor
        case .sleepingWakeable, .drift: return .orange
        case .offline: return .secondary
        }
    }

    private func dispatchDotColor(_ status: FleetDispatchStatus) -> Color {
        switch status {
        case .started: return .accentColor
        case .completed: return .green
        case .failed, .timedOut: return .red
        case .unknown: return .orange
        }
    }

    private func dispatchBadgeText(_ item: FleetBridgeDispatchItem) -> String {
        switch item.status {
        case .started:
            return item.woken ? "唤醒执行中…" : "执行中…"
        case .completed:
            return formatDuration(item.durationMs, suffix: "✓")
        case .failed:
            return "失败(\(item.exitCode ?? 1))"
        case .timedOut:
            return "超时"
        case .unknown:
            return "未知"
        }
    }

    private func formatDuration(_ ms: Int?, suffix: String) -> String {
        guard let ms, ms > 0 else { return suffix }
        if ms < 1000 { return "\(ms)ms \(suffix)" }
        let sec = Double(ms) / 1000.0
        if sec < 60 { return String(format: "%.1fs %@", sec, suffix) }
        return String(format: "%.1fm %@", sec / 60.0, suffix)
    }
}

// MARK: - Tab 2: Dual-Track Fuel (Subscription vs. OPL Gateway API Key) & Token Pulse

public struct FleetFuelPulseTabView: View {
    public let agent: FleetAgentSlotPayload?
    public let gateway: FleetGatewaySlotPayload?
    public let onSendAction: (FleetBridgeActionCommand) -> Void

    public init(
        agent: FleetAgentSlotPayload?,
        gateway: FleetGatewaySlotPayload?,
        onSendAction: @escaping (FleetBridgeActionCommand) -> Void
    ) {
        self.agent = agent
        self.gateway = gateway
        self.onSendAction = onSendAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 1. OPL Gateway Shared API-Key Pool Card (when configured)
            if let gateway, gateway.signedIn {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("OPL Gateway 密钥池", systemImage: "key.radiowaves.forward")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if let bal = gateway.formattedBalance {
                            Text("余额 \(bal)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.accentColor)
                        }
                    }

                    HStack(spacing: 10) {
                        if let email = gateway.accountEmailMasked {
                            Text(email)
                        }
                        if let todayCost = gateway.todayCost {
                            let sym = gateway.balanceCurrency.uppercased() == "CNY" ? "¥" : "$"
                            Text(String(format: "今日 %@%.2f", sym, todayCost))
                                .monospacedDigit()
                        }
                        Spacer()
                        Text("\(gateway.groupQuotas.count) 组密钥")
                            .monospacedDigit()
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                .padding(10)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // 2. Per-Agent Dual-Track Fuel Cards (Subscription Window vs. API Key)
            if let providers = agent?.providers, !providers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("各工具当前计费源与余量")
                        .font(.subheadline.weight(.semibold))

                    ForEach(providers) { provider in
                        providerCard(provider)
                    }
                }
            }

            // 3. Real-Time Local Token/s Throughput
            if let agent {
                if !(agent.providers.isEmpty && gateway == nil) {
                    Divider()
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Label("本机实时吞吐（\(agent.windowLabel)）", systemImage: "waveform.path.ecg")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(String(format: "%.1f tok/s", agent.tokensPerSecond))
                            .font(.headline.monospacedDigit())
                    }
                    HStack(spacing: 12) {
                        Text(String(format: "%.1f 请求/分", agent.requestsPerMinute))
                        Text("\(agent.activeSessions) 个活跃会话")
                        Text(String(format: "缓存 %.0f%%", agent.cacheRatio * 100))
                        Spacer()
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            } else if gateway == nil {
                Text("暂未读取到 OPL Fleet Agent 或 OPL Gateway 配额快照。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(OPLMenuBarStyle.sectionPadding)
    }

    private func providerCard(_ provider: ProviderFuelItem) -> some View {
        let matchedGroup = provider.gatewayGroupSlug.flatMap { slug in
            gateway?.groupQuotas.first { $0.groupSlug.lowercased() == slug.lowercased() }
        }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(provider.displayName)
                    .font(.caption.weight(.semibold))
                Text(provider.billingMode.badgeTitle)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(provider.billingMode == .oplGatewayAPIKey ? Color.accentColor : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(.quaternary, in: Capsule())
                Spacer()
                if let tps = provider.tokensPerSecond, tps > 0 {
                    Text(String(format: "%.1f t/s", tps))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            switch provider.billingMode {
            case .oplGatewayAPIKey:
                HStack(spacing: 6) {
                    if let grp = matchedGroup {
                        Circle()
                            .fill(grp.status == "active" ? Color.green : Color.orange)
                            .frame(width: 6, height: 6)
                        Text("\(grp.maskedKey)")
                            .font(.caption2.monospaced())
                        if let rem = grp.remainingQuotaUSD, !grp.unlimited {
                            Text(String(format: "· 密钥余量 $%.2f", rem))
                                .font(.caption2.monospacedDigit())
                        } else {
                            Text("· 共享网关账户余额")
                                .font(.caption2)
                        }
                    } else {
                        Text(provider.accountOrEndpointLabel ?? "已路由至 OPL Gateway")
                            .font(.caption2)
                    }
                    Spacer()
                    if provider.backupSubscriptionAvailable {
                        Text("含本地订阅备份")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .foregroundStyle(.secondary)

            case .officialSubscription:
                if let win1 = provider.primaryWindow {
                    windowGaugeRow(win1)
                }
                if let win2 = provider.secondaryWindow {
                    windowGaugeRow(win2)
                }
                if provider.primaryWindow == nil && provider.secondaryWindow == nil {
                    Text(provider.accountOrEndpointLabel ?? "官方订阅登录就绪（等待首个请求回传窗口限额）")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

            case .customAPIKey:
                Text(provider.accountOrEndpointLabel ?? "自定义第三方 API Key 计费")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

            case .unconfigured:
                Text("尚未检测到有效订阅或 API Key")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func windowGaugeRow(_ gauge: FuelWindowGauge) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(gauge.label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("剩余 \(Int(round(gauge.remainingPercent)))%")
                    .font(.caption2.weight(.medium).monospacedDigit())
                if let hint = gauge.resetHint, !hint.isEmpty {
                    Text("· \(hint)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            ProgressView(value: gauge.remainingPercent, total: 100)
                .controlSize(.small)
                .tint(gauge.remainingPercent < 15 ? .red : (gauge.remainingPercent < 35 ? .orange : .accentColor))
        }
    }
}

// MARK: - Tab 3: OPL Link & One Person Lab App Workbench

public struct FleetLinkWorkbenchTabView: View {
    public let link: FleetLinkSlotPayload?
    public let onSendAction: (FleetBridgeActionCommand) -> Void

    public init(
        link: FleetLinkSlotPayload?,
        onSendAction: @escaping (FleetBridgeActionCommand) -> Void
    ) {
        self.link = link
        self.onSendAction = onSendAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let link {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("One Person Lab 工作台", systemImage: "macwindow")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Circle()
                            .fill(link.oplAppConnected ? Color.green : Color.secondary)
                            .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)
                        Text(link.oplAppConnected ? (link.oplAppRunningCount > 0 ? "运行中 (\(link.oplAppRunningCount))" : "在线") : "未启动")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 8) {
                        Button(link.oplAppConnected ? (link.oplAppWindowVisible ? "隐藏主窗口" : "显示主窗口") : "启动 OPL App") {
                            onSendAction(
                                FleetBridgeActionCommand(
                                    targetSlot: .link,
                                    action: link.oplAppConnected ? "toggle_opl_app_window" : "open_opl_app"
                                )
                            )
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("新建工作台任务") {
                            onSendAction(
                                FleetBridgeActionCommand(
                                    targetSlot: .link,
                                    action: "new_opl_task"
                                )
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("OPL Link 移动远控", systemImage: "iphone.and.arrow.forward")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Circle()
                            .fill(link.remoteEnabled && link.relayStatus == "ready" ? Color.green : Color.secondary)
                            .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)
                        Text(link.remoteEnabled ? "在线设备 \(link.connectedDevices)/\(link.pairedDevices)" : "已暂停")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Text("已启用 \(link.onlineHarnesses) 个本地可远控 Harness · 端到端 Noise 加密直连优先")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        Button(link.remoteEnabled ? "暂停手机访问" : "开启手机访问") {
                            onSendAction(
                                FleetBridgeActionCommand(
                                    targetSlot: .link,
                                    action: "set_remote_enabled",
                                    arguments: ["enabled": link.remoteEnabled ? "false" : "true"]
                                )
                            )
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("配对二维码与设备管理…") {
                            onSendAction(
                                FleetBridgeActionCommand(
                                    targetSlot: .link,
                                    action: "open_link_pairing"
                                )
                            )
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            } else {
                Text("当前未检测到 OPL Link 后台服务。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(OPLMenuBarStyle.sectionPadding)
    }
}
#endif
