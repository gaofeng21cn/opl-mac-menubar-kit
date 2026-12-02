#if os(macOS)
import AppKit
import SwiftUI

public enum OPLMenuBarUpdateBadge {
    public static func dotImage(
        diameter: CGFloat = 6,
        color: NSColor = .controlAccentColor
    ) -> NSImage {
        let padding: CGFloat = 2
        let size = NSSize(width: diameter + padding, height: diameter + padding)
        let image = NSImage(size: size, flipped: false) { bounds in
            color.setFill()
            let rect = NSRect(
                x: (bounds.width - diameter) / 2,
                y: (bounds.height - diameter) / 2,
                width: diameter,
                height: diameter
            )
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    public static func badgedImage(
        base: NSImage,
        hasUpdate: Bool,
        badgeDiameter: CGFloat = 5.5,
        badgeColor: NSColor = .controlAccentColor
    ) -> NSImage {
        guard hasUpdate else {
            return base
        }

        let baseSize = base.size.width > 0 && base.size.height > 0
            ? base.size
            : NSSize(width: 18, height: 18)
        let isTemplate = base.isTemplate
        let canvasSize = NSSize(width: baseSize.width + 3, height: baseSize.height + 2)

        let badged = NSImage(size: canvasSize, flipped: false) { bounds in
            let iconRect = NSRect(x: 0, y: 0, width: baseSize.width, height: baseSize.height)
            if isTemplate {
                base.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1)
                NSColor.labelColor.setFill()
                iconRect.fill(using: .sourceIn)
            } else {
                base.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1)
            }

            let dotRect = NSRect(
                x: bounds.width - badgeDiameter - 0.5,
                y: bounds.height - badgeDiameter - 0.5,
                width: badgeDiameter,
                height: badgeDiameter
            )
            NSGraphicsContext.saveGraphicsState()
            NSColor.clear.setFill()
            NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.2, dy: -1.2)).fill()
            NSGraphicsContext.restoreGraphicsState()

            badgeColor.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        badged.isTemplate = false
        return badged
    }
}

public struct OPLMenuBarBadgedLabel<Content: View>: View {
    public let hasUpdate: Bool
    private let content: Content

    public init(hasUpdate: Bool, @ViewBuilder content: () -> Content) {
        self.hasUpdate = hasUpdate
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: 3) {
            content
            if hasUpdate {
                Image(nsImage: OPLMenuBarUpdateBadge.dotImage())
                    .accessibilityHidden(true)
            }
        }
    }
}
#endif
