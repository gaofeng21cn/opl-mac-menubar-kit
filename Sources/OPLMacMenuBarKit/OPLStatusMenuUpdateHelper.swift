#if os(macOS)
import AppKit
import Foundation

public enum OPLStatusMenuUpdateHelper {
    @MainActor
    public static func addUpdateItems(
        to menu: NSMenu,
        updater: OPLAppUpdater,
        target: AnyObject,
        action: Selector,
        includeBannerItem: Bool = true
    ) {
        if includeBannerItem, let label = updater.availableUpdateDisplayLabel {
            let bannerItem = NSMenuItem(
                title: "发现新版本 \(label) — 立即更新…",
                action: action,
                keyEquivalent: ""
            )
            bannerItem.target = target
            bannerItem.image = OPLMenuBarUpdateBadge.dotImage(diameter: 6)
            menu.addItem(bannerItem)
        }

        let title = updater.isConfigured
            ? "检查更新…（\(updater.currentVersionLabel)）"
            : "检查更新…（未启用应用内更新）"
        let checkItem = NSMenuItem(
            title: title,
            action: action,
            keyEquivalent: ""
        )
        checkItem.target = target
        checkItem.isEnabled = updater.isConfigured && updater.canCheckForUpdates
        menu.addItem(checkItem)
    }
}
#endif
