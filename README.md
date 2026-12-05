<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/branding/opl-mac-menubar-kit-logo-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="assets/branding/opl-mac-menubar-kit-logo.png" />
    <img src="assets/branding/opl-mac-menubar-kit-logo.png" alt="OPLMacMenuBarKit logo" width="132" />
  </picture>
</p>

# OPLMacMenuBarKit

Shared macOS Sparkle 2 auto-update controller, subtle menu bar update badge renderer, unified Apple-native MenuBar & Window chrome primitives, and adaptive `OPLFleetBridgeKit` cooperative menu bar bus for One Person Lab native macOS apps.

## Products

- `OPLMacMenuBarKit` (`macOS 13+`):
  - `OPLUpdateConfiguration` & `OPLAppUpdater`: Unified Sparkle 2 lifecycle, gentle scheduled update detection, optional post-launch silent background checks, and App/UI state binding.
  - `OPLMenuBarUpdateBadge` & `OPLMenuBarBadgedLabel`: Subtle accent dot badge for SwiftUI `MenuBarExtra` labels and template-aware AppKit `NSStatusItem` buttons.
  - `OPLMenuBarSurface`, `OPLMenuBarHeader`, `OPLMenuBarErrorBanner`, `OPLMenuBarCollapsibleSection`, `OPLMenuBarUpdateBanner`, `OPLMenuBarFooter`: Unified 5-section macOS MenuBar popover layout components.
  - `OPLWindowStyle`, `OPLStatusIndicator`, `OPLWindowNoticeBanner`: Shared Apple HIG layout metrics, `7pt` semantic status dot indicator, and subtle `.bar` window notice banner for native macOS main windows.
  - `OPLStatusMenuUpdateHelper`: Unified `NSMenu` update banner & versioned check item builder for classic AppKit status bar apps.
- `OPLFleetBridgeKit` (`macOS 13+`):
  - `FleetBridgeSlotEnvelope` & `FleetBridgeBus`: Local `0600` slot bus (`~/.local/state/opl-fleet/bridge/slots/*.json`), cross-slot action outbox, and zero-process `gateway-state.json` fallback reader.
  - `FleetBridgeElection`: Deterministic single-icon cooperative election (`OPL Fleet Host [100] -> OPL Fleet Agent [80] -> OPL Link [60]`) allowing standalone self-bootstrapping or automatic multi-app unification.
  - `FleetBridgeStripLabel` & `FleetBridgeUnifiedPopover`: Configurable compact status bar metrics strip and single-window Liquid Glass 3-tab popover (`舰队与投递` · `燃料与脉搏` · `连接与工作台`) with explicit Subscription Window vs. OPL Gateway API-Key fuel gauges.
  - `FleetBridgeNotificationRouter`: Three-tier gentle `UNUserNotificationCenter` router (`L0` silent short commands, `L1` wake/long-job/terminal notifications, `L2` Flow attention banners).

## Usage

Add the SwiftPM dependency in `Package.swift`:

```swift
.package(url: "https://github.com/gaofeng21cn/opl-mac-menubar-kit", from: "0.4.0")
```

Keep `.product(name: "Sparkle", package: "Sparkle")` and `-rpath @executable_path/../Frameworks` in your app target as required by `OPL` Sparkle packaging contracts.

See [`DESIGN.md`](./DESIGN.md) for the OPL family auto-update, MenuBar popover, and native macOS main-window HIG specification.
