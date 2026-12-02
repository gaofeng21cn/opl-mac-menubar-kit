#if os(macOS)
import Foundation

public enum OPLUpdateConfiguration {
    public static let feedURLKey = "SUFeedURL"
    public static let publicEDKey = "SUPublicEDKey"
    public static let automaticChecksKey = "SUEnableAutomaticChecks"
    public static let scheduledCheckIntervalKey = "SUScheduledCheckInterval"
    public static let scheduledCheckIntervalSeconds = 6 * 60 * 60
    public static let defaultLaunchCheckDelaySeconds: TimeInterval = 20
    public static let defaultLaunchCheckMinimumInterval: TimeInterval = 15 * 60

    public static func canStartSparkle(
        bundle: Bundle = .main,
        processArguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        guard environment["XCTestConfigurationFilePath"] == nil,
              !processArguments.contains("--preview-window")
        else {
            return false
        }

        guard bundle.bundleURL.pathExtension == "app" else {
            return false
        }

        guard let feedURLString = bundle.object(forInfoDictionaryKey: feedURLKey) as? String,
              let feedURL = URL(string: feedURLString),
              feedURL.scheme == "https",
              let host = feedURL.host,
              !host.isEmpty
        else {
            return false
        }

        guard let publicKey = bundle.object(forInfoDictionaryKey: publicEDKey) as? String,
              !publicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return false
        }

        return true
    }

    public static func formatVersionLabel(_ rawVersion: String?) -> String? {
        guard let trimmed = rawVersion?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else {
            return nil
        }
        return trimmed.hasPrefix("v") ? trimmed : "v\(trimmed)"
    }

    public static func currentVersionLabel(bundle: Bundle = .main, includeBuild: Bool = false) -> String {
        let shortVersion = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let shortVersion, !shortVersion.isEmpty else {
            return "dev"
        }
        let versionText = shortVersion.hasPrefix("v") ? shortVersion : "v\(shortVersion)"
        guard includeBuild,
              let build = (bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !build.isEmpty
        else {
            return versionText
        }
        return "\(versionText) (\(build))"
    }

    public static func shouldPerformLaunchBackgroundCheck(
        automaticallyChecks: Bool,
        lastCheckDate: Date?,
        now: Date = Date(),
        minimumInterval: TimeInterval = defaultLaunchCheckMinimumInterval
    ) -> Bool {
        guard automaticallyChecks else {
            return false
        }
        guard let lastCheckDate else {
            return true
        }
        return now.timeIntervalSince(lastCheckDate) >= minimumInterval
    }
}
#endif
