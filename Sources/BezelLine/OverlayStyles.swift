import AppKit
import Foundation

/// Active overlay mode: full interactive alignment vs pure click-through guide line.
enum AlignmentMode: String, CaseIterable {
    case fullAlign
    case guideOnly

    var title: String {
        switch self {
        case .fullAlign: return L10n.modeAlign
        case .guideOnly: return L10n.modeGuideOnly
        }
    }
}

/// Visual guide line presets.
enum GuideStyle: String, CaseIterable {
    case opticalCyan
    case neonCyan
    case crimson
    case crosshair

    var title: String {
        switch self {
        case .opticalCyan: return L10n.styleOpticalCyan
        case .neonCyan: return L10n.styleNeonCyan
        case .crimson: return L10n.styleCrimson
        case .crosshair: return L10n.styleCrosshair
        }
    }

    var next: GuideStyle {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .opticalCyan }
        return all[(idx + 1) % all.count]
    }

    var coreColor: NSColor {
        switch self {
        case .opticalCyan:
            return NSColor(srgbRed: 0.94, green: 0.99, blue: 1.0, alpha: 0.98)
        case .neonCyan:
            return NSColor(srgbRed: 0.22, green: 0.93, blue: 1.0, alpha: 1.0)
        case .crimson:
            return NSColor(srgbRed: 1.0, green: 0.28, blue: 0.34, alpha: 0.98)
        case .crosshair:
            return NSColor(srgbRed: 0.94, green: 0.99, blue: 1.0, alpha: 0.96)
        }
    }

    var activeDragCoreColor: NSColor {
        switch self {
        case .crimson:
            return NSColor(srgbRed: 1.0, green: 0.45, blue: 0.24, alpha: 1.0)
        default:
            return NSColor(srgbRed: 0.24, green: 0.94, blue: 1.0, alpha: 1.0)
        }
    }

    var glowColor: NSColor {
        switch self {
        case .crimson:
            return NSColor(srgbRed: 1.0, green: 0.22, blue: 0.30, alpha: 0.34)
        default:
            return NSColor(srgbRed: 0.20, green: 0.88, blue: 1.0, alpha: 0.30)
        }
    }

    var casingColor: NSColor {
        NSColor(srgbRed: 0.03, green: 0.05, blue: 0.09, alpha: 0.78)
    }

    var forcesCrosshair: Bool {
        self == .crosshair
    }
}

/// Base click-through overlay panel spanning all Spaces and full-screen apps.
final class ClickThroughOverlayPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
