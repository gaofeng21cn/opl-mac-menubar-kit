#if os(macOS)
import Foundation

public enum FleetBridgeSchema {
    public static let slotEnvelope = "opl.fleet.bridge.slot.v1"
    public static let actionCommand = "opl.fleet.bridge.action.v1"
}

public enum FleetBridgeSlotID: String, Codable, CaseIterable, Identifiable, Sendable {
    case host = "host"
    case agent = "agent"
    case link = "link"
    case gateway = "gateway"

    public var id: String { rawValue }

    public var defaultPriority: Int {
        switch self {
        case .host: return 100
        case .agent: return 80
        case .link: return 60
        case .gateway: return 40
        }
    }

    public var defaultCanLead: Bool {
        switch self {
        case .host, .agent, .link:
            return true
        case .gateway:
            return false
        }
    }

    public var displayTitle: String {
        switch self {
        case .host: return "舰队与投递"
        case .agent: return "燃料与脉搏"
        case .link: return "连接与工作台"
        case .gateway: return "模型网关"
        }
    }
}

public enum FleetBridgeTab: String, Codable, CaseIterable, Identifiable, Sendable {
    case fleet = "fleet"
    case fuel = "fuel"
    case link = "link"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fleet: return "舰队与投递"
        case .fuel: return "燃料与脉搏"
        case .link: return "连接与工作台"
        }
    }

    public var systemImage: String {
        switch self {
        case .fleet: return "point.3.connected.trianglepath.dotted"
        case .fuel: return "gauge.with.dots.needle.67percent"
        case .link: return "iphone.and.arrow.forward"
        }
    }
}

// MARK: - Host & Fleet Dispatch Models

public enum FleetNodeLiveState: String, Codable, Equatable, Sendable {
    case readyLan = "ready_lan"
    case readyTailscale = "ready_tailscale"
    case leased = "leased"
    case sleepingWakeable = "sleeping_wakeable"
    case drift = "drift"
    case offline = "offline"

    public var label: String {
        switch self {
        case .readyLan: return "在线 · LAN"
        case .readyTailscale: return "在线 · Tailscale"
        case .leased: return "执行占用中"
        case .sleepingWakeable: return "休眠 · 可唤醒"
        case .drift: return "基线待同步"
        case .offline: return "离线"
        }
    }

    public var isOnline: Bool {
        switch self {
        case .readyLan, .readyTailscale, .leased:
            return true
        case .sleepingWakeable, .drift, .offline:
            return false
        }
    }
}

public struct FleetBridgeNodeItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { nodeId }
    public var nodeId: String
    public var displayName: String
    public var site: String?
    public var networkTier: String?
    public var liveState: FleetNodeLiveState
    public var hardwareSummary: String?
    public var activeLeaseOwner: String?
    public var wakeCapable: Bool
    public var sleepCapable: Bool
    public var isLocal: Bool
    public var priority: Int

    public init(
        nodeId: String,
        displayName: String,
        site: String? = nil,
        networkTier: String? = nil,
        liveState: FleetNodeLiveState,
        hardwareSummary: String? = nil,
        activeLeaseOwner: String? = nil,
        wakeCapable: Bool = false,
        sleepCapable: Bool = false,
        isLocal: Bool = false,
        priority: Int = 500
    ) {
        self.nodeId = nodeId
        self.displayName = displayName
        self.site = site
        self.networkTier = networkTier
        self.liveState = liveState
        self.hardwareSummary = hardwareSummary
        self.activeLeaseOwner = activeLeaseOwner
        self.wakeCapable = wakeCapable
        self.sleepCapable = sleepCapable
        self.isLocal = isLocal
        self.priority = priority
    }
}

public enum FleetDispatchStatus: String, Codable, Equatable, Sendable {
    case started = "started"
    case completed = "completed"
    case failed = "failed"
    case timedOut = "timed_out"
    case unknown = "unknown"

    public var isRunning: Bool { self == .started }
}

public struct FleetBridgeDispatchItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { runId }
    public var runId: String
    public var originNode: String?
    public var originCarrier: String?
    public var originContext: String?
    public var executedOn: String
    public var routeChannel: String?
    public var commandSummary: String
    public var status: FleetDispatchStatus
    public var startedAt: String
    public var finishedAt: String?
    public var durationMs: Int?
    public var exitCode: Int?
    public var woken: Bool
    public var fallback: Bool

    public init(
        runId: String,
        originNode: String? = nil,
        originCarrier: String? = nil,
        originContext: String? = nil,
        executedOn: String,
        routeChannel: String? = nil,
        commandSummary: String,
        status: FleetDispatchStatus,
        startedAt: String,
        finishedAt: String? = nil,
        durationMs: Int? = nil,
        exitCode: Int? = nil,
        woken: Bool = false,
        fallback: Bool = false
    ) {
        self.runId = runId
        self.originNode = originNode
        self.originCarrier = originCarrier
        self.originContext = originContext
        self.executedOn = executedOn
        self.routeChannel = routeChannel
        self.commandSummary = commandSummary
        self.status = status
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.durationMs = durationMs
        self.exitCode = exitCode
        self.woken = woken
        self.fallback = fallback
    }

    public var originDisplayLabel: String {
        let carrier = (originCarrier?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "本机"
        if let ctx = originContext?.trimmingCharacters(in: .whitespacesAndNewlines), !ctx.isEmpty {
            return "\(carrier)(\(ctx))"
        }
        return carrier
    }

    public var routeLineText: String {
        if let ch = routeChannel?.trimmingCharacters(in: .whitespacesAndNewlines), !ch.isEmpty {
            let shortCh = ch == "tailscale_or_ssh" ? "Tailscale" : (ch == "lan" ? "LAN" : ch)
            return "\(originDisplayLabel) → \(executedOn) [\(shortCh)]"
        }
        return "\(originDisplayLabel) → \(executedOn)"
    }
}

public struct FleetHostSlotPayload: Codable, Equatable, Sendable {
    public var daemonAlive: Bool
    public var daemonVersion: String?
    public var fdaGranted: Bool
    public var localRunningJobs: Int
    public var remoteRunningJobs: Int
    public var nodes: [FleetBridgeNodeItem]
    public var recentDispatches: [FleetBridgeDispatchItem]
    public var flowNeedsActionCount: Int
    public var flowBlockedCount: Int
    public var lastError: String?

    public init(
        daemonAlive: Bool,
        daemonVersion: String? = nil,
        fdaGranted: Bool = true,
        localRunningJobs: Int = 0,
        remoteRunningJobs: Int = 0,
        nodes: [FleetBridgeNodeItem] = [],
        recentDispatches: [FleetBridgeDispatchItem] = [],
        flowNeedsActionCount: Int = 0,
        flowBlockedCount: Int = 0,
        lastError: String? = nil
    ) {
        self.daemonAlive = daemonAlive
        self.daemonVersion = daemonVersion
        self.fdaGranted = fdaGranted
        self.localRunningJobs = localRunningJobs
        self.remoteRunningJobs = remoteRunningJobs
        self.nodes = nodes
        self.recentDispatches = recentDispatches
        self.flowNeedsActionCount = flowNeedsActionCount
        self.flowBlockedCount = flowBlockedCount
        self.lastError = lastError
    }

    public var totalActiveTasks: Int {
        max(0, localRunningJobs) + max(0, remoteRunningJobs)
    }

    public var onlineNodeCount: Int {
        nodes.filter { $0.liveState.isOnline }.count
    }
}

// MARK: - Dual-Track Fuel & Telemetry Models (Subscription vs. API Key / OPL Gateway)

public enum FuelBillingMode: String, Codable, Equatable, Sendable {
    case oplGatewayAPIKey = "opl_gateway_apikey"
    case officialSubscription = "official_subscription"
    case customAPIKey = "custom_apikey"
    case unconfigured = "unconfigured"

    public var badgeTitle: String {
        switch self {
        case .oplGatewayAPIKey: return "OPL Gateway 密钥"
        case .officialSubscription: return "官方订阅窗口"
        case .customAPIKey: return "自定义 API Key"
        case .unconfigured: return "未配置"
        }
    }
}

public struct FuelWindowGauge: Codable, Equatable, Sendable {
    public var label: String
    public var usedPercent: Double
    public var resetsAtISO: String?
    public var resetHint: String?

    public init(
        label: String,
        usedPercent: Double,
        resetsAtISO: String? = nil,
        resetHint: String? = nil
    ) {
        self.label = label
        self.usedPercent = min(100, max(0, usedPercent))
        self.resetsAtISO = resetsAtISO
        self.resetHint = resetHint
    }

    public var remainingPercent: Double {
        max(0, 100 - usedPercent)
    }
}

public struct GatewayGroupQuotaItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { groupSlug }
    public var groupSlug: String
    public var displayName: String
    public var status: String
    public var maskedKey: String
    public var remainingQuotaUSD: Double?
    public var usedQuotaUSD: Double?
    public var unlimited: Bool

    public init(
        groupSlug: String,
        displayName: String,
        status: String = "active",
        maskedKey: String,
        remainingQuotaUSD: Double? = nil,
        usedQuotaUSD: Double? = nil,
        unlimited: Bool = true
    ) {
        self.groupSlug = groupSlug
        self.displayName = displayName
        self.status = status
        self.maskedKey = maskedKey
        self.remainingQuotaUSD = remainingQuotaUSD
        self.usedQuotaUSD = usedQuotaUSD
        self.unlimited = unlimited
    }
}

public struct ProviderFuelItem: Codable, Equatable, Identifiable, Sendable {
    public var id: String { providerId }
    public var providerId: String
    public var displayName: String
    public var billingMode: FuelBillingMode
    public var accountOrEndpointLabel: String?
    public var primaryWindow: FuelWindowGauge?
    public var secondaryWindow: FuelWindowGauge?
    public var gatewayGroupSlug: String?
    public var tokensPerSecond: Double?
    public var activeSessions: Int
    public var backupSubscriptionAvailable: Bool

    public init(
        providerId: String,
        displayName: String,
        billingMode: FuelBillingMode,
        accountOrEndpointLabel: String? = nil,
        primaryWindow: FuelWindowGauge? = nil,
        secondaryWindow: FuelWindowGauge? = nil,
        gatewayGroupSlug: String? = nil,
        tokensPerSecond: Double? = nil,
        activeSessions: Int = 0,
        backupSubscriptionAvailable: Bool = false
    ) {
        self.providerId = providerId
        self.displayName = displayName
        self.billingMode = billingMode
        self.accountOrEndpointLabel = accountOrEndpointLabel
        self.primaryWindow = primaryWindow
        self.secondaryWindow = secondaryWindow
        self.gatewayGroupSlug = gatewayGroupSlug
        self.tokensPerSecond = tokensPerSecond
        self.activeSessions = activeSessions
        self.backupSubscriptionAvailable = backupSubscriptionAvailable
    }
}

public struct FleetGatewaySlotPayload: Codable, Equatable, Sendable {
    public var signedIn: Bool
    public var accountEmailMasked: String?
    public var balanceAmount: Double?
    public var balanceCurrency: String
    public var todayCost: Double?
    public var todayTokens: Int64?
    public var groupQuotas: [GatewayGroupQuotaItem]
    public var agentRoutingModes: [String: String]
    public var pendingModelDiffCount: Int
    public var snapshotUpdatedAt: Date?

    public init(
        signedIn: Bool,
        accountEmailMasked: String? = nil,
        balanceAmount: Double? = nil,
        balanceCurrency: String = "USD",
        todayCost: Double? = nil,
        todayTokens: Int64? = nil,
        groupQuotas: [GatewayGroupQuotaItem] = [],
        agentRoutingModes: [String: String] = [:],
        pendingModelDiffCount: Int = 0,
        snapshotUpdatedAt: Date? = nil
    ) {
        self.signedIn = signedIn
        self.accountEmailMasked = accountEmailMasked
        self.balanceAmount = balanceAmount
        self.balanceCurrency = balanceCurrency
        self.todayCost = todayCost
        self.todayTokens = todayTokens
        self.groupQuotas = groupQuotas
        self.agentRoutingModes = agentRoutingModes
        self.pendingModelDiffCount = pendingModelDiffCount
        self.snapshotUpdatedAt = snapshotUpdatedAt
    }

    public var formattedBalance: String? {
        guard let balanceAmount else { return nil }
        let sym = balanceCurrency.uppercased() == "CNY" ? "¥" : "$"
        return String(format: "%@%.2f", sym, balanceAmount)
    }
}

public struct FleetAgentSlotPayload: Codable, Equatable, Sendable {
    public var tokensPerSecond: Double
    public var requestsPerMinute: Double
    public var activeSessions: Int
    public var cacheRatio: Double
    public var windowLabel: String
    public var providers: [ProviderFuelItem]
    public var cockpitStatusLabel: String?

    public init(
        tokensPerSecond: Double,
        requestsPerMinute: Double = 0,
        activeSessions: Int = 0,
        cacheRatio: Double = 0,
        windowLabel: String = "5m",
        providers: [ProviderFuelItem] = [],
        cockpitStatusLabel: String? = nil
    ) {
        self.tokensPerSecond = tokensPerSecond
        self.requestsPerMinute = requestsPerMinute
        self.activeSessions = activeSessions
        self.cacheRatio = cacheRatio
        self.windowLabel = windowLabel
        self.providers = providers
        self.cockpitStatusLabel = cockpitStatusLabel
    }
}

// MARK: - Link & Workbench Slot Models

public struct FleetLinkSlotPayload: Codable, Equatable, Sendable {
    public var remoteEnabled: Bool
    public var relayStatus: String
    public var connectedDevices: Int
    public var pairedDevices: Int
    public var oplAppConnected: Bool
    public var oplAppWindowVisible: Bool
    public var oplAppRunningCount: Int
    public var onlineHarnesses: Int

    public init(
        remoteEnabled: Bool,
        relayStatus: String = "ready",
        connectedDevices: Int = 0,
        pairedDevices: Int = 0,
        oplAppConnected: Bool = false,
        oplAppWindowVisible: Bool = false,
        oplAppRunningCount: Int = 0,
        onlineHarnesses: Int = 0
    ) {
        self.remoteEnabled = remoteEnabled
        self.relayStatus = relayStatus
        self.connectedDevices = connectedDevices
        self.pairedDevices = pairedDevices
        self.oplAppConnected = oplAppConnected
        self.oplAppWindowVisible = oplAppWindowVisible
        self.oplAppRunningCount = oplAppRunningCount
        self.onlineHarnesses = onlineHarnesses
    }
}

// MARK: - Slot Envelope & Action Outbox

public struct FleetBridgeSlotEnvelope: Codable, Equatable, Sendable {
    public var schema: String
    public var slotId: FleetBridgeSlotID
    public var pid: Int32
    public var priority: Int
    public var canLead: Bool
    public var appName: String
    public var bundlePath: String?
    public var updatedAt: Date
    public var host: FleetHostSlotPayload?
    public var agent: FleetAgentSlotPayload?
    public var link: FleetLinkSlotPayload?
    public var gateway: FleetGatewaySlotPayload?

    public init(
        schema: String = FleetBridgeSchema.slotEnvelope,
        slotId: FleetBridgeSlotID,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier,
        priority: Int? = nil,
        canLead: Bool? = nil,
        appName: String,
        bundlePath: String? = Bundle.main.bundlePath,
        updatedAt: Date = Date(),
        host: FleetHostSlotPayload? = nil,
        agent: FleetAgentSlotPayload? = nil,
        link: FleetLinkSlotPayload? = nil,
        gateway: FleetGatewaySlotPayload? = nil
    ) {
        self.schema = schema
        self.slotId = slotId
        self.pid = pid
        self.priority = priority ?? slotId.defaultPriority
        self.canLead = canLead ?? slotId.defaultCanLead
        self.appName = appName
        self.bundlePath = bundlePath
        self.updatedAt = updatedAt
        self.host = host
        self.agent = agent
        self.link = link
        self.gateway = gateway
    }
}

public struct FleetBridgeActionCommand: Codable, Equatable, Identifiable, Sendable {
    public var schema: String
    public var id: String
    public var targetSlot: FleetBridgeSlotID
    public var action: String
    public var arguments: [String: String]
    public var createdAt: Date

    public init(
        schema: String = FleetBridgeSchema.actionCommand,
        id: String = UUID().uuidString,
        targetSlot: FleetBridgeSlotID,
        action: String,
        arguments: [String: String] = [:],
        createdAt: Date = Date()
    ) {
        self.schema = schema
        self.id = id
        self.targetSlot = targetSlot
        self.action = action
        self.arguments = arguments
        self.createdAt = createdAt
    }
}
#endif
