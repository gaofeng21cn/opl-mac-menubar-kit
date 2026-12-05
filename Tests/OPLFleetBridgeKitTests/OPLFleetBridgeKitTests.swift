import Foundation
import XCTest
@testable import OPLFleetBridgeKit

final class OPLFleetBridgeKitTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("OPLFleetBridgeKitTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testSingleSlotStandaloneSelfBootstraps() throws {
        let bus = FleetBridgeBus(
            baseDirectoryURL: tempDir.appendingPathComponent("bridge", isDirectory: true),
            gatewayFallbackStateURL: tempDir.appendingPathComponent("missing-gateway.json")
        )
        let agentPayload = FleetAgentSlotPayload(
            tokensPerSecond: 42.5,
            activeSessions: 2,
            providers: [
                ProviderFuelItem(
                    providerId: "codex",
                    displayName: "Codex CLI",
                    billingMode: .officialSubscription,
                    primaryWindow: FuelWindowGauge(label: "5h 窗口", usedPercent: 26, resetHint: "2h 10m 后重置")
                )
            ]
        )
        try bus.publishSlot(
            FleetBridgeSlotEnvelope(
                slotId: .agent,
                pid: ProcessInfo.processInfo.processIdentifier,
                appName: "OPL Fleet Agent",
                agent: agentPayload
            )
        )

        let slots = bus.readActiveSlots()
        let election = FleetBridgeElection.evaluate(selfSlot: .agent, cooperationEnabled: true, slots: slots)

        XCTAssertTrue(election.shouldShowStatusItem)
        XCTAssertFalse(election.isUnifiedBridgeMode)
        XCTAssertEqual(election.leaderSlot, .agent)
        XCTAssertEqual(election.stripText, "42 t/s")
    }

    func testMultiAppElectionSelectsHostWithLocalFirstTabPriority() throws {
        let bus = FleetBridgeBus(
            baseDirectoryURL: tempDir.appendingPathComponent("bridge", isDirectory: true),
            gatewayFallbackStateURL: tempDir.appendingPathComponent("gateway-state.json")
        )

        let gatewayJSON: [String: Any] = [
            "schema": "opl_gateway.state.v1",
            "account": [
                "profile": [
                    "email": "gaofeng@medopl.com",
                    "balanceAmount": 38.5,
                    "balanceCurrency": "USD"
                ],
                "usage": [
                    "todayCost": 1.25,
                    "currency": "USD"
                ]
            ],
            "managedGroupKeys": [
                "codex": [
                    "status": "active",
                    "maskedKey": "sk-opl***9a",
                    "name": "Codex Key"
                ]
            ],
            "agentPreferences": [
                "codex": [
                    "enabled": true,
                    "lastAppliedAt": "2026-12-05T00:00:00Z"
                ]
            ]
        ]
        let gwData = try JSONSerialization.data(withJSONObject: gatewayJSON)
        try gwData.write(to: tempDir.appendingPathComponent("gateway-state.json"))

        let myPid = ProcessInfo.processInfo.processIdentifier
        try bus.publishSlot(
            FleetBridgeSlotEnvelope(
                slotId: .host,
                pid: myPid,
                appName: "OPL Fleet Host",
                host: FleetHostSlotPayload(
                    daemonAlive: true,
                    localRunningJobs: 1,
                    remoteRunningJobs: 1,
                    nodes: [
                        FleetBridgeNodeItem(nodeId: "mac-mini", displayName: "Mac mini", liveState: .readyLan, isLocal: true, priority: 400),
                        FleetBridgeNodeItem(nodeId: "workstation", displayName: "Workstation", liveState: .leased, priority: 850),
                        FleetBridgeNodeItem(nodeId: "mbp-i9", displayName: "MBP i9", liveState: .sleepingWakeable, wakeCapable: true, priority: 700)
                    ]
                )
            )
        )
        try bus.publishSlot(
            FleetBridgeSlotEnvelope(
                slotId: .agent,
                pid: myPid,
                appName: "OPL Fleet Agent",
                agent: FleetAgentSlotPayload(
                    tokensPerSecond: 88.0,
                    providers: [
                        ProviderFuelItem(
                            providerId: "codex",
                            displayName: "Codex CLI",
                            billingMode: .oplGatewayAPIKey,
                            gatewayGroupSlug: "codex"
                        )
                    ]
                )
            )
        )
        try bus.publishSlot(
            FleetBridgeSlotEnvelope(
                slotId: .link,
                pid: myPid,
                appName: "OPL Fleet Link",
                link: FleetLinkSlotPayload(remoteEnabled: true, connectedDevices: 1, pairedDevices: 2, oplAppConnected: true)
            )
        )

        let slots = bus.readActiveSlots()
        let hostView = FleetBridgeElection.evaluate(selfSlot: .host, cooperationEnabled: true, slots: slots)
        let agentView = FleetBridgeElection.evaluate(selfSlot: .agent, cooperationEnabled: true, slots: slots)
        let linkView = FleetBridgeElection.evaluate(selfSlot: .link, cooperationEnabled: true, slots: slots)
        let gatewayView = FleetBridgeElection.evaluate(selfSlot: .gateway, cooperationEnabled: true, slots: slots)

        XCTAssertTrue(hostView.shouldShowStatusItem)
        XCTAssertTrue(hostView.isUnifiedBridgeMode)
        XCTAssertEqual(hostView.availableTabs, [.fuel, .link, .fleet])
        XCTAssertEqual(hostView.stripText, "88 t/s · ↻2")
        let fuelView = FleetBridgeElection.evaluate(selfSlot: .host, cooperationEnabled: true, stripMode: .fuelAndThroughput, slots: slots)
        XCTAssertEqual(fuelView.stripText, "$38.50 · 88 t/s")

        XCTAssertFalse(agentView.shouldShowStatusItem)
        XCTAssertFalse(linkView.shouldShowStatusItem)
        XCTAssertFalse(gatewayView.shouldShowStatusItem)
        XCTAssertEqual(hostView.gatewayPayload?.accountEmailMasked, "ga***@medopl.com")
    }

    func testNodeSortingAndUnifiedInactiveFoldingPreservesAllEightNodes() {
        let payload = FleetHostSlotPayload(
            daemonAlive: true,
            nodes: [
                FleetBridgeNodeItem(nodeId: "ws", displayName: "Windows 工作站", liveState: .sleepingWakeable, wakeCapable: true, isLocal: false, priority: 850),
                FleetBridgeNodeItem(nodeId: "mbp-i9", displayName: "2019 Intel MacBook Pro", liveState: .readyLan, isLocal: false, priority: 700),
                FleetBridgeNodeItem(nodeId: "nuc", displayName: "Windows NUC", liveState: .sleepingWakeable, wakeCapable: true, isLocal: false, priority: 550),
                FleetBridgeNodeItem(nodeId: "mini", displayName: "主控 M5 Pro Mac mini", liveState: .readyLan, isLocal: true, priority: 400),
                FleetBridgeNodeItem(nodeId: "m4max", displayName: "M4 Max MacBook Pro", liveState: .readyTailscale, isLocal: false, priority: 350),
                FleetBridgeNodeItem(nodeId: "imac", displayName: "iMac", liveState: .offline, isLocal: false, priority: 200),
                FleetBridgeNodeItem(nodeId: "m1max", displayName: "M1 Max MacBook Pro", liveState: .readyTailscale, isLocal: false, priority: 180),
                FleetBridgeNodeItem(nodeId: "mba-m2", displayName: "M2 MacBook Air", liveState: .offline, isLocal: false, priority: 100)
            ]
        )

        XCTAssertEqual(payload.sortedOnlineNodes.map(\.nodeId), ["mini", "mbp-i9", "m4max", "m1max"])
        XCTAssertEqual(payload.sortedInactiveNodes.map(\.nodeId), ["ws", "nuc", "imac", "mba-m2"])
    }

    func testDispatchVisualAnchorsAndProbeClassification() {
        let nodes = [
            FleetBridgeNodeItem(nodeId: "gaofeng-mini-m5pro", displayName: "主控 M5 Pro Mac mini", liveState: .readyLan, isLocal: true, priority: 400),
            FleetBridgeNodeItem(nodeId: "gaofeng-workstation", displayName: "Windows 工作站", liveState: .readyLan, isLocal: false, priority: 850)
        ]

        let probe = FleetBridgeDispatchItem(
            runId: "rc-exec-1",
            originCarrier: "gemini",
            originContext: "opl-remote-oS7OV1",
            executedOn: "self-node",
            routeChannel: "local",
            commandSummary: "printf %s auto-host-ok",
            status: .completed,
            startedAt: "2026-12-05T03:56:18.717Z",
            durationMs: 51
        )
        XCTAssertTrue(probe.isRoutineConnectivityProbe)
        XCTAssertNil(probe.cleanProjectContext)
        XCTAssertEqual(probe.targetDisplayName(using: nodes), "本机 · 主控 M5 Pro Mac mini")

        let job = FleetBridgeDispatchItem(
            runId: "rc-job-2",
            originCarrier: "codex",
            originContext: "med-autocast",
            executedOn: "workstation",
            routeChannel: "tailscale_or_ssh",
            commandSummary: "/bin/zsh -lc 'pytest -q tests/'",
            status: .started,
            startedAt: "2026-12-05T07:00:00Z",
            woken: true
        )
        XCTAssertFalse(job.isRoutineConnectivityProbe)
        XCTAssertEqual(job.carrierBadgeTitle, "Codex")
        XCTAssertEqual(job.cleanProjectContext, "med-autocast")
        XCTAssertEqual(job.humanIntentTitle, "运行测试验证")
        XCTAssertEqual(job.targetDisplayName(using: nodes), "Windows 工作站")
        XCTAssertEqual(job.humanRouteChannelLabel, "异地组网")
    }

    func testActionOutboxRoundTripAndDrain() throws {
        let bus = FleetBridgeBus(
            baseDirectoryURL: tempDir.appendingPathComponent("bridge", isDirectory: true),
            gatewayFallbackStateURL: tempDir.appendingPathComponent("missing.json")
        )
        try bus.enqueueAction(
            FleetBridgeActionCommand(
                targetSlot: .host,
                action: "wake_node",
                arguments: ["node_id": "gaofeng-workstation"]
            )
        )
        try bus.enqueueAction(
            FleetBridgeActionCommand(
                targetSlot: .link,
                action: "open_opl_app"
            )
        )

        let hostActions = bus.drainActions(for: .host)
        XCTAssertEqual(hostActions.count, 1)
        XCTAssertEqual(hostActions.first?.action, "wake_node")
        XCTAssertEqual(hostActions.first?.arguments["node_id"], "gaofeng-workstation")
        XCTAssertTrue(bus.drainActions(for: .host).isEmpty)

        let linkActions = bus.drainActions(for: .link)
        XCTAssertEqual(linkActions.count, 1)
        XCTAssertEqual(linkActions.first?.action, "open_opl_app")
    }
}
