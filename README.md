<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/branding/opl-mac-menubar-kit-logo-dark.png" />
    <source media="(prefers-color-scheme: light)" srcset="assets/branding/opl-mac-menubar-kit-logo.png" />
    <img src="assets/branding/opl-mac-menubar-kit-logo.png" alt="OPLMacMenuBarKit logo" width="132" />
  </picture>
</p>

# OPLMacMenuBarKit

Shared macOS Sparkle 2 auto-update controller, subtle menu bar update badge renderer, and unified Apple-native MenuBar & Window chrome primitives for One Person Lab native macOS apps.

## Products

- `OPLMacMenuBarKit` (`macOS 13+`):
  - `OPLUpdateConfiguration` & `OPLAppUpdater`: Unified Sparkle 2 lifecycle, gentle scheduled update detection, optional post-launch silent background checks, and App/UI state binding.
  - `OPLMenuBarUpdateBadge` & `OPLMenuBarBadgedLabel`: Subtle accent dot badge for SwiftUI `MenuBarExtra` labels and template-aware AppKit `NSStatusItem` buttons.
  - `OPLMenuBarSurface`, `OPLMenuBarHeader`, `OPLMenuBarErrorBanner`, `OPLMenuBarCollapsibleSection`, `OPLMenuBarUpdateBanner`, `OPLMenuBarFooter`: Unified 5-section macOS MenuBar popover layout components.
  - `OPLWindowStyle`, `OPLStatusIndicator`, `OPLWindowNoticeBanner`: Shared Apple HIG layout metrics, `7pt` semantic status dot indicator, and subtle `.bar` window notice banner for native macOS main windows.
  - `OPLStatusMenuUpdateHelper`: Unified `NSMenu` update banner & versioned check item builder for classic AppKit status bar apps.

## Usage

Add the SwiftPM dependency in `Package.swift`:

```swift
.package(url: "https://github.com/gaofeng21cn/opl-mac-menubar-kit", from: "0.1.0")
```

Keep `.product(name: "Sparkle", package: "Sparkle")` and `-rpath @executable_path/../Frameworks` in your app target as required by `OPL` Sparkle packaging contracts.

See [`DESIGN.md`](./DESIGN.md) for the OPL family auto-update, MenuBar popover, and native macOS main-window HIG specification.
