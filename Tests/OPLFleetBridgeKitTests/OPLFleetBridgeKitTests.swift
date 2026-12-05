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
        XCTAssertEqual(election.stripText, "74% · 42 t/s")
    }

    func testMultiAppElectionSelectsHostAndYieldsLowerPriorityIcons() throws {
        let bus = FleetBridgeBus(
            baseDirectoryURL: tempDir.appendingPathComponent("bridge", isDirectory: true),
            gatewayFallbackStateURL: tempDir.appendingPathComponent("gateway-state.json")
        )

        // Write a disk gateway-state.json to verify zero-process fallback reading + API-key fuel strip!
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
                        FleetBridgeNodeItem(nodeId: "mac-mini", displayName: "Mac mini", liveState: .readyLan, isLocal: true),
                        FleetBridgeNodeItem(nodeId: "workstation", displayName: "Workstation", liveState: .leased),
                        FleetBridgeNodeItem(nodeId: "mbp-i9", displayName: "MBP i9", liveState: .sleepingWakeable, wakeCapable: true)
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
                appName: "OPL Link",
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
        XCTAssertEqual(hostView.availableTabs, [.fleet, .fuel, .link])
        XCTAssertEqual(hostView.stripText, "$38.50 · 2/3 · ↻2")

        // Lower-priority apps yield their duplicate status bar icons cleanly!
        XCTAssertFalse(agentView.shouldShowStatusItem)
        XCTAssertFalse(linkView.shouldShowStatusItem)
        XCTAssertFalse(gatewayView.shouldShowStatusItem)
        XCTAssertEqual(hostView.gatewayPayload?.accountEmailMasked, "ga***@medopl.com")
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
