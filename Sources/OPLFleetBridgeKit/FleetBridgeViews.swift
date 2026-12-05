#if os(macOS)
import AppKit
import CoreImage.CIFilterBuiltins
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
        return state.availableTabs.first ?? .fuel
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
                Picker(
                    "舰桥模块",
                    selection: Binding(
                        get: { effectiveTab },
                        set: { selectedTab = $0 }
                    )
                ) {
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

            ViewThatFits(in: .vertical) {
                activeTabBody
                ScrollView(.vertical, showsIndicators: true) {
                    activeTabBody
                }
                .frame(maxHeight: 540)
            }

            Divider()

            footerSection
        }
        .oplMenuBarSurface(width: 420)
    }

    @ViewBuilder
    private var activeTabBody: some View {
        switch effectiveTab {
        case .fuel:
            FleetFuelPulseTabView(
                agent: state.agentPayload,
                gateway: state.gatewayPayload,
                onSendAction: onSendAction
            )
        case .link:
            FleetLinkWorkbenchTabView(
                link: state.linkPayload,
                onSendAction: onSendAction
            )
        case .fleet:
            FleetDispatchTabView(
                host: state.hostPayload,
                onSendAction: onSendAction
            )
        }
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
                .help("刷新本机脉搏、远程连接与舰队状态")
            }
        }
    }

    private func buildHeaderSubtitle() -> String {
        var parts: [String] = []
        if let agent = state.agentPayload {
            parts.append(String(format: "本机 %.1f tok/s", agent.tokensPerSecond))
        }
        if let link = state.linkPayload, link.remoteEnabled {
            if link.connectedDevices > 0 {
                parts.append("手机在线 \(link.connectedDevices) 台")
            } else if link.relayStatus == "ready" {
                parts.append("远控待命")
            }
        }
        if let host = state.hostPayload {
            if !host.daemonAlive {
                return "宿主守护服务未运行"
            }
            if !host.nodes.isEmpty {
                parts.append("\(host.onlineNodeCount)/\(host.nodes.count) 机在线")
            }
            if host.totalActiveTasks > 0 {
                parts.append("\(host.totalActiveTasks) 个在途任务")
            }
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

                Button("网关配置") {
                    onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "open_gateway_window"))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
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

// MARK: - Tab 1: Local Machine Pulse, OPL Gateway Account/Login & Dual-Track Fuel

public struct FleetFuelPulseTabView: View {
    public let agent: FleetAgentSlotPayload?
    public let gateway: FleetGatewaySlotPayload?
    public let onSendAction: (FleetBridgeActionCommand) -> Void

    @MainActor
    private final class ViewState: ObservableObject {
        @Published var showGatewayLoginForm = false
        @Published var gatewayEmail = ""
        @Published var gatewayPassword = ""
        @Published var gatewayCustomBaseURL = ""
        @Published var showGatewayAdvancedURL = false
        @Published var isGatewayRoutingExpanded = false
        @Published var isSourcesExpanded = false
        @Published var isCockpitExpanded = false
        @Published var manualCockpitURLDraft = ""
    }
    @StateObject private var ui = ViewState()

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
            localPulseSection

            Divider()

            gatewayAccountSection

            if let providers = agent?.providers, !providers.isEmpty {
                Divider()
                dualTrackProvidersSection(providers)
            }

            if let agent, !agent.sources.isEmpty {
                Divider()
                sourcesControlSection(agent)
            }

            if let cockpit = agent?.cockpit {
                Divider()
                cockpitControlSection(cockpit)
            }
        }
        .padding(OPLMenuBarStyle.sectionPadding)
    }

    // 1. Local Machine Throughput, Window & Cadence
    @ViewBuilder
    private var localPulseSection: some View {
        if let agent {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    let windows = agent.availableWindows.isEmpty ? ["1m", "5m", "30m", "1h"] : agent.availableWindows
                    Picker(
                        "统计窗口",
                        selection: Binding(
                            get: { agent.windowLabel },
                            set: { newWindow in
                                onSendAction(
                                    FleetBridgeActionCommand(
                                        targetSlot: .agent,
                                        action: "set_metric_window",
                                        arguments: ["window": newWindow]
                                    )
                                )
                            }
                        )
                    ) {
                        ForEach(windows, id: \.self) { win in
                            Text(win).tag(win)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Menu {
                        ForEach([5, 15, 30, 60], id: \.self) { sec in
                            Button {
                                onSendAction(
                                    FleetBridgeActionCommand(
                                        targetSlot: .agent,
                                        action: "set_refresh_cadence",
                                        arguments: ["seconds": "\(sec)"]
                                    )
                                )
                            } label: {
                                HStack {
                                    Text(sec == 60 ? "每 1 分钟刷新" : "每 \(sec) 秒刷新")
                                    if agent.refreshCadenceSeconds == sec {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                        Divider()
                        Button("打开 Codex 会话目录") {
                            onSendAction(FleetBridgeActionCommand(targetSlot: .agent, action: "open_codex_sessions"))
                        }
                        Button("打开 Antigravity 会话目录") {
                            onSendAction(FleetBridgeActionCommand(targetSlot: .agent, action: "open_agy_sessions"))
                        }
                        Divider()
                        Button(agent.launchAtLoginEnabled ? "✓ 登录时自动启动 Agent" : "登录时自动启动 Agent") {
                            onSendAction(
                                FleetBridgeActionCommand(
                                    targetSlot: .agent,
                                    action: "set_launch_at_login",
                                    arguments: ["enabled": agent.launchAtLoginEnabled ? "false" : "true"]
                                )
                            )
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("\(agent.refreshCadenceSeconds)s")
                                .monospacedDigit()
                        }
                        .font(.caption)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("采样刷新间隔与本地会话目录")
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(formatRate(agent.tokensPerSecond))
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text("token/s")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer(minLength: 12)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(String(format: "%.1f", agent.requestsPerMinute))
                            .font(.headline.weight(.semibold).monospacedDigit())
                        Text("请求/分钟")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 0) {
                    metricMiniColumn(title: "输入", value: agent.inputTokensPerSecond, tint: .accentColor)
                    metricMiniColumn(title: "缓存", value: agent.cachedInputTokensPerSecond, tint: .accentColor.opacity(0.7))
                    metricMiniColumn(title: "输出", value: agent.outputTokensPerSecond, tint: .primary.opacity(0.75))
                    metricMiniColumn(title: "推理", value: agent.reasoningTokensPerSecond, tint: .secondary)
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                HStack(spacing: 12) {
                    Label("\(agent.activeSessions) 个活跃会话", systemImage: "rectangle.stack")
                    Spacer()
                    Text(String(format: "缓存占比 %.0f%%", agent.cacheRatio * 100))
                        .monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        } else {
            HStack(spacing: 10) {
                Image(systemName: "waveform.path.ecg")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 30, height: 30)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("OPL Fleet Agent 未在后台运行")
                        .font(.subheadline.weight(.semibold))
                    Text("启动后实时采集本机 Token 吞吐、5h/7d 订阅余量与座舱指标。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("启动采集") {
                    onSendAction(FleetBridgeActionCommand(targetSlot: .agent, action: "launch_agent_app"))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(10)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func metricMiniColumn(title: String, value: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(formatRate(value))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // 2. OPL Gateway Account, Inline Sign-In, Balance & CLI Routing
    private var gatewayAccountSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let gateway, gateway.signedIn {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)
                        Text("OPL Gateway 模型网关")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if let bal = gateway.formattedBalance {
                            Text("余额 \(bal)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(Color.accentColor)
                        }
                        Menu {
                            Button("刷新账户余额与分组密钥") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "refresh_gateway"))
                            }
                            Button("探测并刷新模型白名单") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "probe_models"))
                            }
                            Button("一键同步已安装 CLI 配置") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "sync_all_agents"))
                            }
                            Divider()
                            Button("打开完整网关面板…") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "open_gateway_window"))
                            }
                            Button("退出 OPL Gateway 账号", role: .destructive) {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "sign_out"))
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .foregroundStyle(.secondary)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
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
                        Text("\(gateway.groupQuotas.count) 组密钥就绪")
                            .monospacedDigit()
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                    if let err = gateway.lastError, !err.isEmpty {
                        Text(err)
                            .font(.caption2)
                            .foregroundStyle(.red)
                            .lineLimit(2)
                    } else if gateway.pendingModelDiffCount > 0 {
                        HStack {
                            Text("检测到 \(gateway.pendingModelDiffCount) 项模型白名单变更")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("立即同步") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "sync_model_changes"))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.mini)
                        }
                    }

                    if !gateway.agentTargets.isEmpty {
                        DisclosureGroup(isExpanded: $ui.isGatewayRoutingExpanded) {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(gateway.agentTargets) { target in
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(target.installed ? (target.gatewayActive ? Color.green : Color.orange) : Color.secondary.opacity(0.4))
                                            .frame(width: 6, height: 6)
                                        Text(target.displayName)
                                            .font(.caption)
                                        Spacer()
                                        Text(target.installed ? target.routingTitle : "未安装")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        if target.installed {
                                            Toggle(
                                                target.displayName,
                                                isOn: Binding(
                                                    get: { target.gatewayActive },
                                                    set: { enableGateway in
                                                        onSendAction(
                                                            FleetBridgeActionCommand(
                                                                targetSlot: .gateway,
                                                                action: "set_agent_routing",
                                                                arguments: [
                                                                    "target": target.targetId,
                                                                    "enabled": enableGateway ? "true" : "false",
                                                                ]
                                                            )
                                                        )
                                                    }
                                                )
                                            )
                                            .labelsHidden()
                                            .toggleStyle(.switch)
                                            .controlSize(.mini)
                                            .disabled(gateway.isBusy)
                                        }
                                    }
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            let activeCount = gateway.agentTargets.filter { $0.installed && $0.gatewayActive }.count
                            let installedCount = gateway.agentTargets.filter(\.installed).count
                            HStack {
                                Text("CLI 网关路由分发")
                                    .font(.caption.weight(.medium))
                                Spacer()
                                Text("\(activeCount)/\(installedCount) 已托管")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.orange)
                            .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)
                        Text("OPL Gateway 模型网关")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("未登录")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text("登录 OPL Gateway 后可自动认领分组 API Key、联动账户余额并一键分发至本机 CLI。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if let err = gateway?.lastError, !err.isEmpty {
                        Text(err)
                            .font(.caption2)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if ui.showGatewayLoginForm {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("OPL Gateway 邮箱", text: $ui.gatewayEmail)
                                .textFieldStyle(.roundedBorder)
                                .controlSize(.small)
                            SecureField("密码", text: $ui.gatewayPassword)
                                .textFieldStyle(.roundedBorder)
                                .controlSize(.small)
                                .onSubmit { submitGatewaySignIn() }

                            if ui.showGatewayAdvancedURL {
                                TextField("可选自定义网关地址（留空使用默认）", text: $ui.gatewayCustomBaseURL)
                                    .textFieldStyle(.roundedBorder)
                                    .controlSize(.small)
                                    .font(.caption.monospaced())
                            }

                            HStack(spacing: 6) {
                                Button(gateway?.isBusy == true ? "登录中…" : "登录并同步密钥") {
                                    submitGatewaySignIn()
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(
                                    ui.gatewayEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        || ui.gatewayPassword.isEmpty
                                        || gateway?.isBusy == true
                                )

                                Button(ui.showGatewayAdvancedURL ? "收起地址" : "自定义地址") {
                                    ui.showGatewayAdvancedURL.toggle()
                                }
                                .buttonStyle(.borderless)
                                .controlSize(.small)

                                Spacer()

                                Button("取消") {
                                    ui.showGatewayLoginForm = false
                                    ui.gatewayPassword = ""
                                }
                                .buttonStyle(.borderless)
                                .controlSize(.small)
                            }
                        }
                        .padding(.top, 2)
                    } else {
                        HStack(spacing: 8) {
                            Button("账号密码登录") {
                                ui.showGatewayLoginForm = true
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)

                            Button("打开网关配置器…") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "open_gateway_window"))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private func submitGatewaySignIn() {
        let trimmedEmail = ui.gatewayEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !ui.gatewayPassword.isEmpty else { return }
        var args: [String: String] = [
            "email": trimmedEmail,
            "password": ui.gatewayPassword,
        ]
        let trimmedBase = ui.gatewayCustomBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedBase.isEmpty {
            args["base_url"] = trimmedBase
        }
        onSendAction(FleetBridgeActionCommand(targetSlot: .gateway, action: "sign_in", arguments: args))
        ui.gatewayPassword = ""
        ui.showGatewayLoginForm = false
    }

    // 3. Per-Tool Dual-Track Fuel Cards
    private func dualTrackProvidersSection(_ providers: [ProviderFuelItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("各工具计费轨道与配额余量")
                .font(.subheadline.weight(.semibold))

            ForEach(providers) { provider in
                providerCard(provider)
            }
        }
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
                } else if provider.tokensPerSecond == nil, provider.activeSessions > 0 {
                    Text("\(provider.activeSessions) 活跃任务")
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
                        Text(grp.maskedKey)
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

    // 4. Local Telemetry Sources (Codex / Antigravity)
    private func sourcesControlSection(_ agent: FleetAgentSlotPayload) -> some View {
        DisclosureGroup(isExpanded: $ui.isSourcesExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(agent.sources) { source in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(!source.enabled ? Color.secondary.opacity(0.45) : (source.ready ? Color.green : Color.orange))
                            .frame(width: 6, height: 6)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(source.displayName)
                                .font(.caption.weight(.medium))
                            Text(source.statusLabel)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(source.enabled ? "\(formatRate(source.tokensPerSecond)) t/s" : "已关闭")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(source.enabled ? .primary : .secondary)
                        Toggle(
                            source.displayName,
                            isOn: Binding(
                                get: { source.enabled },
                                set: { isOn in
                                    onSendAction(
                                        FleetBridgeActionCommand(
                                            targetSlot: .agent,
                                            action: "set_source_enabled",
                                            arguments: [
                                                "source": source.sourceId,
                                                "enabled": isOn ? "true" : "false",
                                            ]
                                        )
                                    )
                                }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            let enabledCount = agent.sources.filter(\.enabled).count
            HStack {
                Label("本机数据源开关", systemImage: "square.stack.3d.up")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("已启用 \(enabledCount)/\(agent.sources.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // 5. OPL Fleet Cockpit Ambient Settings
    private func cockpitControlSection(_ cockpit: AgentCockpitSettingsItem) -> some View {
        DisclosureGroup(isExpanded: $ui.isCockpitExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Toggle(
                        "发送座舱指标",
                        isOn: Binding(
                            get: { cockpit.enabled },
                            set: { isOn in
                                onSendAction(
                                    FleetBridgeActionCommand(
                                        targetSlot: .agent,
                                        action: "set_ambient_enabled",
                                        arguments: ["enabled": isOn ? "true" : "false"]
                                    )
                                )
                            }
                        )
                    )
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.caption)

                    Spacer()

                    Toggle(
                        "自动发现",
                        isOn: Binding(
                            get: { cockpit.autoDiscover },
                            set: { isOn in
                                onSendAction(
                                    FleetBridgeActionCommand(
                                        targetSlot: .agent,
                                        action: "set_ambient_autodiscover",
                                        arguments: ["enabled": isOn ? "true" : "false"]
                                    )
                                )
                            }
                        )
                    )
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.caption)
                    .disabled(!cockpit.enabled)

                    Button {
                        onSendAction(FleetBridgeActionCommand(targetSlot: .agent, action: "rediscover_ambient"))
                    } label: {
                        Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .disabled(!cockpit.enabled || !cockpit.autoDiscover)
                    .help("重新发现局域网 OPL Fleet Cockpit")
                }

                if cockpit.enabled && !cockpit.autoDiscover {
                    HStack(spacing: 6) {
                        TextField("座舱地址（如 192.168.1.20）", text: $ui.manualCockpitURLDraft)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                            .font(.caption.monospaced())
                            .onAppear {
                                if ui.manualCockpitURLDraft.isEmpty {
                                    ui.manualCockpitURLDraft = cockpit.manualURL
                                }
                            }
                        Button("应用") {
                            onSendAction(
                                FleetBridgeActionCommand(
                                    targetSlot: .agent,
                                    action: "set_ambient_manual_url",
                                    arguments: ["url": ui.manualCockpitURLDraft]
                                )
                            )
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                } else if let ep = cockpit.endpointDisplay, !ep.isEmpty {
                    Text(ep)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if cockpit.needsPairingApproval {
                    Button {
                        onSendAction(FleetBridgeActionCommand(targetSlot: .agent, action: "open_ambient_pairing"))
                    } label: {
                        Label("打开座舱配对批准页", systemImage: "checkmark.shield")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                if !cockpit.petOptions.isEmpty {
                    HStack {
                        Label("桌面宠物", systemImage: "bird")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker(
                            "宠物",
                            selection: Binding(
                                get: { cockpit.petValue },
                                set: { petVal in
                                    onSendAction(
                                        FleetBridgeActionCommand(
                                            targetSlot: .agent,
                                            action: "set_ambient_pet",
                                            arguments: ["pet": petVal]
                                        )
                                    )
                                }
                            )
                        ) {
                            ForEach(cockpit.petOptions) { opt in
                                Text(opt.label).tag(opt.value)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                    }
                    .disabled(!cockpit.enabled)
                }

                if !cockpit.machineId.isEmpty {
                    HStack(spacing: 6) {
                        Text("节点 ID：\(cockpit.machineId)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        if cockpit.canResetMachineId {
                            Button("同步本机名") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .agent, action: "reset_ambient_machine_id"))
                            }
                            .buttonStyle(.borderless)
                            .controlSize(.mini)
                        }
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            HStack(spacing: 6) {
                Label("OPL Fleet Cockpit 视觉座舱", systemImage: "display.2")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Circle()
                    .fill(cockpit.isLive ? Color.green : (cockpit.hasError ? Color.red : Color.secondary))
                    .frame(width: 6, height: 6)
                Text(cockpit.statusLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func formatRate(_ v: Double) -> String {
        if v >= 100 { return String(format: "%.0f", v) }
        return String(format: "%.1f", v)
    }
}

// MARK: - Tab 2: OPL Fleet Link Full Remote Controls, QR Pairing & OPL App Workbench

public struct FleetLinkWorkbenchTabView: View {
    public let link: FleetLinkSlotPayload?
    public let onSendAction: (FleetBridgeActionCommand) -> Void

    @MainActor
    private final class ViewState: ObservableObject {
        @Published var showAccountSignInForm = false
        @Published var emailInput = ""
        @Published var passwordInput = ""
        @Published var totpInput = ""
        @Published var copiedPairing = false
        @Published var showRecentThreads = false
    }
    @StateObject private var ui = ViewState()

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
                remoteMasterCard(link)

                if let err = link.lastError, !err.isEmpty {
                    OPLMenuBarErrorBanner(message: err, tint: .orange)
                }

                Divider()

                accountDiscoverySection(link)

                Divider()

                pairingAndDevicesSection(link)

                Divider()

                harnessesSection(link)

                Divider()

                oplWorkbenchSection(link)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "iphone.and.arrow.forward")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 32, height: 32)
                        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("OPL Fleet Link 尚未运行")
                            .font(.subheadline.weight(.semibold))
                        Text("启动电脑端远控宿主后，手机 OPL Link 即可端到端加密直连本机。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("启动远控") {
                        onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "launch_link_app"))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(10)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(OPLMenuBarStyle.sectionPadding)
    }

    private func remoteMasterCard(_ link: FleetLinkSlotPayload) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(link.computerName ?? "当前电脑")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("OPL Fleet Link")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.quaternary, in: Capsule())
                }
                HStack(spacing: 6) {
                    Circle()
                        .fill(relayDotColor(link))
                        .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)
                    Text(relayHumanText(link))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if link.remoteEnabled && link.relayStatus != "ready" {
                Button {
                    onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "reconnect_remote"))
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("立即重连远控中继")
            }
            Toggle(
                "开启手机远程访问",
                isOn: Binding(
                    get: { link.remoteEnabled },
                    set: { enabled in
                        onSendAction(
                            FleetBridgeActionCommand(
                                targetSlot: .link,
                                action: "set_remote_enabled",
                                arguments: ["enabled": enabled ? "true" : "false"]
                            )
                        )
                    }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .disabled(link.isMutating)
            .help("开启或暂停手机远程访问这台电脑")
        }
        .padding(10)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func accountDiscoverySection(_ link: FleetLinkSlotPayload) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if link.accountSignedIn && !ui.showAccountSignInForm {
                HStack(spacing: 8) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(link.accountEmail ?? "OPL 账号已授权")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Text("登录同一账号的手机打开 OPL Link 即可自动发现此电脑")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Menu {
                        Button("在浏览器打开 OPL 账号中心") {
                            onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "open_gateway_portal"))
                        }
                        Button("更换账号（退出当前授权）", role: .destructive) {
                            onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "sign_out_account"))
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            } else if link.pending2FA {
                VStack(alignment: .leading, spacing: 6) {
                    Label("输入双重认证（2FA）6 位验证码", systemImage: "lock.shield")
                        .font(.caption.weight(.semibold))
                    TextField("6 位动态验证码", text: $ui.totpInput)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                    HStack(spacing: 8) {
                        Button("验证并完成绑定") {
                            onSendAction(
                                FleetBridgeActionCommand(
                                    targetSlot: .link,
                                    action: "verify_2fa",
                                    arguments: ["code": ui.totpInput.trimmingCharacters(in: .whitespacesAndNewlines)]
                                )
                            )
                            ui.totpInput = ""
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(ui.totpInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || link.isMutating)

                        Button("取消") {
                            onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "cancel_sign_in"))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(10)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                HStack {
                    Label("OPL 账号自动发现", systemImage: "person.crop.circle")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("未绑定账号")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text("绑定同一 OPL 账号后，手机端无需每次扫码即可自动发现这台电脑。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                if ui.showAccountSignInForm {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("OPL 账号邮箱", text: $ui.emailInput)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                        SecureField("密码", text: $ui.passwordInput)
                            .textFieldStyle(.roundedBorder)
                            .controlSize(.small)
                            .onSubmit { submitLinkSignIn() }
                        HStack(spacing: 6) {
                            Button("登录并绑定") {
                                submitLinkSignIn()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(
                                ui.emailInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    || ui.passwordInput.isEmpty
                                    || link.isMutating
                            )

                            Button("账号中心") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "open_gateway_portal"))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Spacer()
                            Button("取消") {
                                ui.showAccountSignInForm = false
                                ui.passwordInput = ""
                            }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                        }
                    }
                    .padding(8)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    HStack(spacing: 6) {
                        if link.oplCliAvailable {
                            Button("复用本机 OPL 账号") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "reuse_opl_account"))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(link.isMutating)
                        }
                        Button("账号密码登录") {
                            ui.showAccountSignInForm = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button("注册/管理") {
                            onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "open_gateway_portal"))
                        }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func submitLinkSignIn() {
        let email = ui.emailInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !ui.passwordInput.isEmpty else { return }
        onSendAction(
            FleetBridgeActionCommand(
                targetSlot: .link,
                action: "sign_in_account",
                arguments: ["email": email, "password": ui.passwordInput]
            )
        )
        ui.passwordInput = ""
        ui.showAccountSignInForm = false
    }

    private func pairingAndDevicesSection(_ link: FleetLinkSlotPayload) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("手机配对与已授权设备", systemImage: "qrcode.viewfinder")
                        .font(.subheadline.weight(.semibold))
                    Text(
                        link.pairedDevices > 0
                            ? "在线 \(link.connectedDevices) 台 · 共 \(link.pairedDevices) 台已授权移动设备"
                            : "当前暂无已配对手机 · 支持同账号自动发现或免登录扫码"
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    if link.activePairing != nil {
                        onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "clear_pairing"))
                    } else {
                        ui.copiedPairing = false
                        onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "create_pairing"))
                    }
                } label: {
                    Label(link.activePairing == nil ? "配对二维码" : "收起二维码", systemImage: "qrcode")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!link.remoteEnabled || link.relayStatus != "ready" || link.isMutating)
            }

            if let pairing = link.activePairing {
                inlineQRCodeCard(pairing)
            }

            if !link.devices.isEmpty {
                VStack(spacing: 6) {
                    ForEach(link.devices) { dev in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(dev.isConnected ? Color.green : Color.secondary.opacity(0.5))
                                .frame(width: 6, height: 6)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(dev.deviceName)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Text(dev.isConnected ? "当前在线" : "离线")
                                    if let plat = dev.platform, !plat.isEmpty {
                                        Text("· \(plat)")
                                    }
                                    if let seen = dev.lastSeenLabel, !seen.isEmpty {
                                        Text("· \(seen)")
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("移除") {
                                onSendAction(
                                    FleetBridgeActionCommand(
                                        targetSlot: .link,
                                        action: "revoke_device",
                                        arguments: ["device_id": dev.deviceId]
                                    )
                                )
                            }
                            .buttonStyle(.borderless)
                            .controlSize(.mini)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
        }
    }

    private func inlineQRCodeCard(_ pairing: LinkPairingSnapshot) -> some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let remaining = pairing.secondsRemaining(now: context.date)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("打开手机 OPL Link 扫码直连", systemImage: "qrcode")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(remaining > 0 ? "\(remaining)s" : "已过期")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(remaining > 15 ? Color.secondary : Color.orange)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }

                HStack(alignment: .center, spacing: 12) {
                    if let qrImage = Self.makeQRCodeImage(for: pairing.pairingURL) {
                        Image(nsImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 104, height: 104)
                            .padding(6)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        if let fp = pairing.hostFingerprint, !fp.isEmpty {
                            Text("核对本机公钥指纹")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(fp)
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .textSelection(.enabled)
                        }
                        Text("单次有效，扫码后自动建立 Noise 端到端加密通道。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            Button(ui.copiedPairing ? "已复制" : "复制链接") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(pairing.pairingURL, forType: .string)
                                ui.copiedPairing = true
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.mini)

                            Button("刷新") {
                                ui.copiedPairing = false
                                onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "create_pairing"))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)

                            Button("收起") {
                                onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "clear_pairing"))
                            }
                            .buttonStyle(.borderless)
                            .controlSize(.mini)
                        }
                        .padding(.top, 2)
                    }
                }
            }
            .padding(10)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }

    private func harnessesSection(_ link: FleetLinkSlotPayload) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("可远程访问的本机工具", systemImage: "cpu")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(link.onlineHarnesses) 个在线")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if !link.harnesses.isEmpty {
                VStack(spacing: 6) {
                    ForEach(link.harnesses) { item in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(item.online ? Color.green : (item.isEnabled ? Color.orange : Color.secondary))
                                .frame(width: 6, height: 6)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(item.name)
                                        .font(.caption.weight(.medium))
                                    if item.isReadOnly {
                                        Text("只读")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 0.5)
                                            .background(.quaternary, in: Capsule())
                                    }
                                }
                                Text(item.statusLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Toggle(
                                item.name,
                                isOn: Binding(
                                    get: { item.isEnabled },
                                    set: { enabled in
                                        onSendAction(
                                            FleetBridgeActionCommand(
                                                targetSlot: .link,
                                                action: "set_harnesses_enabled",
                                                arguments: [
                                                    "ids": item.harnessIds.joined(separator: ","),
                                                    "enabled": enabled ? "true" : "false",
                                                ]
                                            )
                                        )
                                    }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .disabled(link.isMutating)
                        }
                    }
                }
            } else {
                Text("已启用 \(link.onlineHarnesses) 个本地 Harness · 支持 Codex、Claude Code 与 Antigravity。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func oplWorkbenchSection(_ link: FleetLinkSlotPayload) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("One Person Lab 工作台", systemImage: "macwindow")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Circle()
                    .fill(link.oplAppConnected ? Color.green : Color.secondary)
                    .frame(width: OPLMenuBarStyle.statusDotSize, height: OPLMenuBarStyle.statusDotSize)
                Text(
                    link.oplAppConnected
                        ? (link.oplAppRunningCount > 0 ? "运行中 (\(link.oplAppRunningCount))" : "在线")
                        : "未启动"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Button(link.oplAppConnected ? (link.oplAppWindowVisible ? "隐藏窗口" : "显示窗口") : "启动 OPL App") {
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
                    onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "new_opl_task"))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                if link.oplAppConnected {
                    Button("运行状态") {
                        onSendAction(FleetBridgeActionCommand(targetSlot: .link, action: "open_opl_runtime"))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if !link.recentThreads.isEmpty {
                DisclosureGroup(isExpanded: $ui.showRecentThreads) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(link.recentThreads.prefix(5)) { thread in
                            Button {
                                onSendAction(
                                    FleetBridgeActionCommand(
                                        targetSlot: .link,
                                        action: "open_opl_thread",
                                        arguments: ["thread_id": thread.id]
                                    )
                                )
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: thread.isRunning ? "circle.dotted" : "bubble.left")
                                        .font(.caption2)
                                        .foregroundStyle(thread.isRunning ? Color.accentColor : .secondary)
                                    Text(thread.title)
                                        .font(.caption)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: "arrow.up.forward")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 4)
                } label: {
                    Text("最近工作台对话（\(link.recentThreads.count)）")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func relayDotColor(_ link: FleetLinkSlotPayload) -> Color {
        guard link.remoteEnabled else { return .secondary }
        switch link.relayStatus {
        case "ready": return .green
        case "connecting", "reconnecting": return .orange
        case "account_required", "error": return .orange
        default: return .secondary
        }
    }

    private func relayHumanText(_ link: FleetLinkSlotPayload) -> String {
        guard link.remoteEnabled else { return "手机远程访问已暂停" }
        switch link.relayStatus {
        case "ready":
            return link.connectedDevices > 0
                ? "已连接 \(link.connectedDevices) 台手机 · Noise 端到端加密"
                : "中继就绪 · 端到端加密直连优先"
        case "connecting", "reconnecting":
            return "正在连接远控中继…"
        case "account_required":
            return "请绑定 OPL 账号或生成配对码连接手机"
        default:
            return "远控状态：\(link.relayStatus)"
        }
    }

    private static func makeQRCodeImage(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let rep = NSCIImageRep(ciImage: outputImage.transformed(by: CGAffineTransform(scaleX: 6, y: 6)))
        let nsImage = NSImage(size: rep.size)
        nsImage.addRepresentation(rep)
        return nsImage
    }
}

// MARK: - Tab 3: Multi-Machine Fleet (Priority Order + Unified Sleeping/Offline Folding + Visual Dispatch Anchors)

public struct FleetDispatchTabView: View {
    public let host: FleetHostSlotPayload?
    public let onSendAction: (FleetBridgeActionCommand) -> Void

    @MainActor
    private final class ViewState: ObservableObject {
        @Published var isInactiveNodesExpanded = false
        @Published var showProbeDispatches = false
    }
    @StateObject private var ui = ViewState()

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
                fleetNodesSection(host)

                Divider()

                taskDispatchSection(host)
            } else {
                Text("正在连接 OPL Fleet Host 宿主守护服务…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(OPLMenuBarStyle.sectionPadding)
    }

    // 1. Priority-Sorted Online Machines + Unified Sleeping & Offline Collapsible Drawer
    private func fleetNodesSection(_ host: FleetHostSlotPayload) -> some View {
        let onlineNodes = host.sortedOnlineNodes
        let inactiveNodes = host.sortedInactiveNodes

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("算力舰队机器", systemImage: "server.rack")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("在线 \(onlineNodes.count) · 共 \(host.nodes.count) 台")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if host.nodes.isEmpty {
                Text("尚未在当前实例检测到已批准的 Fleet 算力节点。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                if !onlineNodes.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(onlineNodes) { node in
                            nodeRow(node)
                        }
                    }
                } else {
                    Text("当前暂无在线机器，可从下方展开唤醒休眠节点。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !inactiveNodes.isEmpty {
                    let wakeCount = inactiveNodes.filter { $0.liveState == .sleepingWakeable || $0.wakeCapable }.count
                    let offlineCount = max(0, inactiveNodes.count - wakeCount)
                    let summaryText = buildInactiveSummary(wakeCount: wakeCount, offlineCount: offlineCount)

                    DisclosureGroup(isExpanded: $ui.isInactiveNodesExpanded) {
                        VStack(spacing: 6) {
                            ForEach(inactiveNodes) { node in
                                nodeRow(node)
                            }
                        }
                        .padding(.top, 6)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "moon.zzz")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Text("休眠与离线机器（\(inactiveNodes.count) 台）")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(summaryText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                    .padding(8)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }

    private func buildInactiveSummary(wakeCount: Int, offlineCount: Int) -> String {
        if wakeCount > 0 && offlineCount > 0 {
            return "\(wakeCount) 可唤醒 · \(offlineCount) 离线"
        } else if wakeCount > 0 {
            return "\(wakeCount) 台支持远程唤醒"
        }
        return "\(offlineCount) 台当前离线"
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

                    if node.isLocal {
                        Text("本机")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                    } else if let site = node.humanSiteLabel {
                        Text(site)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(.quaternary, in: Capsule())
                    }

                    Text("P\(node.priority)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }

                HStack(spacing: 4) {
                    Text(node.liveState.label)
                    if let leaseOwner = node.activeLeaseOwner, !leaseOwner.isEmpty {
                        Text("· 租约 \(leaseOwner)")
                            .foregroundStyle(Color.accentColor)
                    } else if let hw = node.humanHardwareSummary {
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

    // 2. Visually Anchored Task Dispatch Stream
    private func taskDispatchSection(_ host: FleetHostSlotPayload) -> some View {
        let primaryItems = host.recentDispatches.filter { !$0.isRoutineConnectivityProbe }
        let probeItems = host.recentDispatches.filter(\.isRoutineConnectivityProbe)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("任务投递动态", systemImage: "paperplane")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if host.remoteRunningJobs > 0 {
                    Text("\(host.remoteRunningJobs) 个运行中")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                }
            }

            if primaryItems.isEmpty && probeItems.isEmpty {
                Text("近期暂无跨机器或后台投递任务记录。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                if !primaryItems.isEmpty {
                    VStack(spacing: 7) {
                        ForEach(primaryItems.prefix(6)) { item in
                            dispatchAnchorCard(item, nodes: host.nodes)
                        }
                    }
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                        Text("当前无业务投递任务（已完成 \(probeItems.count) 次节点连通自检）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }

                if !probeItems.isEmpty {
                    DisclosureGroup(isExpanded: $ui.showProbeDispatches) {
                        VStack(spacing: 6) {
                            ForEach(probeItems.prefix(4)) { item in
                                dispatchAnchorCard(item, nodes: host.nodes)
                            }
                        }
                        .padding(.top, 4)
                    } label: {
                        Text(primaryItems.isEmpty ? "查看连通自检明细（\(probeItems.count) 条）" : "已折叠 \(probeItems.count) 条底层连通性自检")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private func dispatchAnchorCard(_ item: FleetBridgeDispatchItem, nodes: [FleetBridgeNodeItem]) -> some View {
        let statusColor = dispatchAccentColor(item.status)
        let targetName = item.targetDisplayName(using: nodes)

        return HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(statusColor)
                .frame(width: 3)
                .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 5) {
                // Anchor 1: Route ([Who] -> [Where]) + Status/Duration Pill
                HStack(spacing: 5) {
                    HStack(spacing: 3) {
                        Image(systemName: item.carrierSymbolName)
                            .font(.system(size: 9, weight: .semibold))
                        Text(item.carrierBadgeTitle)
                            .font(.caption2.weight(.semibold))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary.opacity(0.8), in: Capsule())

                    Image(systemName: "arrow.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)

                    Text(targetName)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)

                    if item.woken {
                        Text("⚡唤醒")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    } else if let ch = item.humanRouteChannelLabel, ch != "本机直跑" {
                        Text(ch)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)

                    Text(dispatchStatusPillText(item))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(statusColor.opacity(0.12), in: Capsule())
                }

                // Anchor 2: Project Folder Chip + Human-Readable Task Intent
                HStack(spacing: 6) {
                    if let project = item.cleanProjectContext {
                        HStack(spacing: 3) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 9))
                            Text(project)
                                .font(.caption2.weight(.medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }

                    Text(item.humanIntentTitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if let rel = relativeTimestampText(item.startedAt) {
                        Text(rel)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                // Anchor 3: Clean Secondary Command Preview (only when meaningful)
                let preview = item.cleanedCommandPreview
                if !preview.isEmpty && !item.isRoutineConnectivityProbe {
                    Text(preview)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, 8)
            .padding(.vertical, 6)
        }
        .background(.quaternary.opacity(0.38), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func nodeDotColor(_ state: FleetNodeLiveState) -> Color {
        switch state {
        case .readyLan, .readyTailscale: return .green
        case .leased: return .accentColor
        case .sleepingWakeable, .drift: return .orange
        case .offline: return .secondary
        }
    }

    private func dispatchAccentColor(_ status: FleetDispatchStatus) -> Color {
        switch status {
        case .started: return .accentColor
        case .completed: return .green
        case .failed: return .red
        case .timedOut: return .orange
        case .unknown: return .secondary
        }
    }

    private func dispatchStatusPillText(_ item: FleetBridgeDispatchItem) -> String {
        switch item.status {
        case .started:
            return "运行中"
        case .completed:
            return formatDuration(item.durationMs, prefix: "完成")
        case .failed:
            if let code = item.exitCode {
                return "失败 (\(code))"
            }
            return "失败"
        case .timedOut:
            return "超时"
        case .unknown:
            return "未知"
        }
    }

    private func formatDuration(_ ms: Int?, prefix: String) -> String {
        guard let ms, ms > 0 else { return prefix }
        if ms < 1000 { return "\(prefix) · \(ms)ms" }
        let sec = Double(ms) / 1000.0
        if sec < 60 { return String(format: "%@ · %.1fs", prefix, sec) }
        return String(format: "%@ · %.1fm", prefix, sec / 60.0)
    }

    private func relativeTimestampText(_ iso: String) -> String? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = f1.date(from: iso) ?? ISO8601DateFormatter().date(from: iso)
        guard let date else { return nil }
        let delta = Date().timeIntervalSince(date)
        if delta < 45 { return "刚刚" }
        if delta < 3600 { return "\(max(1, Int(delta / 60))) 分钟前" }
        if delta < 86400 { return "\(Int(delta / 3600)) 小时前" }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
#endif
