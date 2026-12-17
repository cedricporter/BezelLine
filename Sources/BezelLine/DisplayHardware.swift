import AppKit
import BezelLineCore
import CoreGraphics
import Foundation

/// Lightweight macOS CoreGraphics / NSScreen adapter for querying displays and persisting origins.
enum DisplayHardware {
    @MainActor
    static func snapshotDisplays() -> [DisplaySnapshot] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return []
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else {
            return []
        }

        let screensByID: [CGDirectDisplayID: NSScreen] = Dictionary(
            uniqueKeysWithValues: NSScreen.screens.compactMap { screen in
                guard let id = displayID(for: screen) else { return nil }
                return (id, screen)
            }
        )

        var results: [DisplaySnapshot] = []
        for id in ids.prefix(Int(count)) {
            let bounds = CGDisplayBounds(id)
            let physical = CGDisplayScreenSize(id)
            let isMain = CGDisplayIsMain(id) != 0
            let screen = screensByID[id]
            let name = screen?.localizedName ?? "Display \(id)"
            let scale = Double(screen?.backingScaleFactor ?? 2.0)

            results.append(DisplaySnapshot(
                id: id,
                name: name,
                isMain: isMain,
                cgBounds: bounds,
                physicalSizeMm: physical,
                backingScaleFactor: scale
            ))
        }

        results.sort { lhs, rhs in
            if lhs.isMain != rhs.isMain { return lhs.isMain }
            if lhs.cgBounds.minX != rhs.cgBounds.minX { return lhs.cgBounds.minX < rhs.cgBounds.minX }
            return lhs.id < rhs.id
        }
        return results
    }

    @MainActor
    static func mainDisplayHeight() -> Double {
        let mainID = CGMainDisplayID()
        let h = CGDisplayBounds(mainID).height
        if h > 0 { return h }
        return Double(NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height ?? 1440)
    }

    @MainActor
    static func currentCursorCGPoint() -> CGPoint {
        let cocoa = NSEvent.mouseLocation
        return AlignmentGeometry.cocoaPointToCG(cocoa, mainDisplayHeight: mainDisplayHeight())
    }

    /// Permanently writes a secondary display's logical origin via CoreGraphics (requires zero special permissions).
    @discardableResult
    static func applyOrigin(displayID: CGDirectDisplayID, newOrigin: CGPoint) -> Bool {
        guard CGDisplayIsMain(displayID) == 0 else { return false }

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            return false
        }
        let x = Int32(newOrigin.x.rounded())
        let y = Int32(newOrigin.y.rounded())
        let err = CGConfigureDisplayOrigin(config, displayID, x, y)
        guard err == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .permanently) == .success
    }

    /// Restores multiple secondary displays to their previously captured origins in one atomic transaction.
    @discardableResult
    static func restoreOrigins(_ snapshots: [DisplaySnapshot]) -> Bool {
        let nonMain = snapshots.filter { !$0.isMain && CGDisplayIsMain($0.id) == 0 }
        guard !nonMain.isEmpty else { return true }

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            return false
        }
        for snap in nonMain {
            let err = CGConfigureDisplayOrigin(
                config,
                snap.id,
                Int32(snap.cgBounds.origin.x.rounded()),
                Int32(snap.cgBounds.origin.y.rounded())
            )
            if err != .success {
                CGCancelDisplayConfiguration(config)
                return false
            }
        }
        return CGCompleteDisplayConfiguration(config, .permanently) == .success
    }

    /// Warps the cursor after committing a display origin change so it stays pinned on the same physical pixel.
    static func warpCursor(toCGPoint point: CGPoint) {
        CGWarpMouseCursorPosition(point)
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return CGDirectDisplayID(num.uint32Value)
    }
}
