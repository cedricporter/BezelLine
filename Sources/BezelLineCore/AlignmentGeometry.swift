import CoreGraphics
import Foundation

/// Logical geometry and physical dimensions snapshot for a single display.
/// All coordinates use the CoreGraphics global coordinate space:
/// main display top-left is `(0, 0)` and `+Y` points downward.
public struct DisplaySnapshot: Equatable, Identifiable, Sendable {
    public let id: UInt32
    public let name: String
    public let isMain: Bool
    /// Display bounds in CoreGraphics global coordinates (logical points).
    public let cgBounds: CGRect
    /// Physical panel dimensions in millimeters from EDID (`CGDisplayScreenSize`).
    public let physicalSizeMm: CGSize
    public let backingScaleFactor: Double

    public init(
        id: UInt32,
        name: String,
        isMain: Bool,
        cgBounds: CGRect,
        physicalSizeMm: CGSize,
        backingScaleFactor: Double = 2.0
    ) {
        self.id = id
        self.name = name
        self.isMain = isMain
        self.cgBounds = cgBounds
        self.physicalSizeMm = physicalSizeMm
        self.backingScaleFactor = backingScaleFactor
    }

    public var mmPerPointX: Double {
        guard cgBounds.width > 0, physicalSizeMm.width > 0 else { return 0.236 }
        return physicalSizeMm.width / cgBounds.width
    }

    public var mmPerPointY: Double {
        guard cgBounds.height > 0, physicalSizeMm.height > 0 else { return 0.236 }
        return physicalSizeMm.height / cgBounds.height
    }

    public func withOrigin(_ origin: CGPoint) -> DisplaySnapshot {
        DisplaySnapshot(
            id: id,
            name: name,
            isMain: isMain,
            cgBounds: CGRect(origin: origin, size: cgBounds.size),
            physicalSizeMm: physicalSizeMm,
            backingScaleFactor: backingScaleFactor
        )
    }
}

/// One of the four edges of a display.
public enum ScreenEdge: String, CaseIterable, Equatable, Sendable {
    case left
    case right
    case top
    case bottom

    public var isVerticalEdge: Bool {
        self == .left || self == .right
    }
}

/// Orientation of a shared seam between two touching displays:
/// - `vertical`: displays are side-by-side (adjust `Y`, draw horizontal guide line).
/// - `horizontal`: displays are stacked top-to-bottom (adjust `X`, draw vertical guide line).
public enum SeamAxis: String, Equatable, Sendable {
    case vertical
    case horizontal
}

/// Shared edge connecting two adjacent displays.
public struct DisplaySeam: Equatable, Identifiable, Sendable {
    public let id: String
    /// Stationary reference display (main display is always anchored if part of the pair).
    public let anchorDisplayID: UInt32
    /// Movable secondary display whose origin is adjusted.
    public let targetDisplayID: UInt32
    public let anchorEdge: ScreenEdge
    public let targetEdge: ScreenEdge
    public let axis: SeamAxis
    /// Tangent-axis overlap span in global CG coordinates (`Y` for vertical seams, `X` for horizontal seams).
    public let overlapStart: Double
    public let overlapEnd: Double
    /// Normal-axis coordinate of the shared edge (`X` for vertical seams, `Y` for horizontal seams).
    public let seamCoordinate: Double

    public var overlapLength: Double {
        max(0, overlapEnd - overlapStart)
    }
}

/// A segment along one display edge: either crossable (shared seam) or blocked (overhang wall).
public struct EdgeSegment: Equatable, Sendable {
    /// Local span along the edge (top-to-bottom for vertical edges, left-to-right for horizontal edges).
    public let startLocal: Double
    public let endLocal: Double
    public let isCrossable: Bool
    public let seamID: String?

    public var length: Double {
        max(0, endLocal - startLocal)
    }
}

/// Rendering specification for a highlighted seam edge strip on one display.
public struct DisplayEdgeOverlaySpec: Equatable, Sendable {
    public let displayID: UInt32
    public let edge: ScreenEdge
    public let seamID: String
    public let isTargetSide: Bool
    public let segments: [EdgeSegment]
}

/// Projected guide line coordinates local to one display's top-left corner (in points).
public struct GuideLineProjection: Equatable, Sendable {
    public let displayID: UInt32
    /// Distance from top edge of this display (`CG` local `Y`), or `nil` if outside this display.
    public let horizontalLocalY: Double?
    /// Distance from left edge of this display (`CG` local `X`), or `nil` if outside this display.
    public let verticalLocalX: Double?
    /// Seam edges on this display where bezel alignment chevrons should be drawn.
    public let seamTickEdges: [ScreenEdge]
}

/// In-memory zero-flicker preview offset applied to a secondary display during dragging.
public struct AlignmentDraft: Equatable, Sendable {
    public let targetDisplayID: UInt32
    public let axis: SeamAxis
    /// Proposed CoreGraphics origin delta on the movable display.
    public var originDelta: Double

    public init(targetDisplayID: UInt32, axis: SeamAxis, originDelta: Double) {
        self.targetDisplayID = targetDisplayID
        self.axis = axis
        self.originDelta = originDelta
    }
}

/// Pure geometry and coordinate projection engine (AppKit-free and fully unit-tested).
public enum AlignmentGeometry {
    /// Maximum gap tolerance (in pt) when detecting touching display edges.
    public static let touchTolerancePt: Double = 4.0
    /// Minimum shared edge overlap kept when clamping so displays never detach.
    public static let minOverlapMarginPt: Double = 32.0

    public static func cgPointToCocoa(_ point: CGPoint, mainDisplayHeight: Double) -> CGPoint {
        CGPoint(x: point.x, y: mainDisplayHeight - point.y)
    }

    public static func cocoaPointToCG(_ point: CGPoint, mainDisplayHeight: Double) -> CGPoint {
        CGPoint(x: point.x, y: mainDisplayHeight - point.y)
    }

    public static func cgRectToCocoa(_ rect: CGRect, mainDisplayHeight: Double) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: mainDisplayHeight - (rect.origin.y + rect.size.height),
            width: rect.size.width,
            height: rect.size.height
        )
    }

    /// Detects all shared seams between adjacent displays.
    public static func detectSeams(displays: [DisplaySnapshot]) -> [DisplaySeam] {
        guard displays.count >= 2 else { return [] }
        var seams: [DisplaySeam] = []

        for i in 0..<displays.count {
            for j in (i + 1)..<displays.count {
                let d1 = displays[i]
                let d2 = displays[j]
                let anchor: DisplaySnapshot
                let target: DisplaySnapshot
                if d2.isMain && !d1.isMain {
                    anchor = d2
                    target = d1
                } else {
                    anchor = d1
                    target = d2
                }

                let a = anchor.cgBounds
                let t = target.cgBounds

                // 1) target on left of anchor
                if abs(t.maxX - a.minX) <= touchTolerancePt {
                    let s = max(a.minY, t.minY)
                    let e = min(a.maxY, t.maxY)
                    if e - s > 1 {
                        seams.append(DisplaySeam(
                            id: "\(anchor.id)-\(target.id)-v-left",
                            anchorDisplayID: anchor.id,
                            targetDisplayID: target.id,
                            anchorEdge: .left,
                            targetEdge: .right,
                            axis: .vertical,
                            overlapStart: s,
                            overlapEnd: e,
                            seamCoordinate: a.minX
                        ))
                        continue
                    }
                }

                // 2) target on right of anchor
                if abs(t.minX - a.maxX) <= touchTolerancePt {
                    let s = max(a.minY, t.minY)
                    let e = min(a.maxY, t.maxY)
                    if e - s > 1 {
                        seams.append(DisplaySeam(
                            id: "\(anchor.id)-\(target.id)-v-right",
                            anchorDisplayID: anchor.id,
                            targetDisplayID: target.id,
                            anchorEdge: .right,
                            targetEdge: .left,
                            axis: .vertical,
                            overlapStart: s,
                            overlapEnd: e,
                            seamCoordinate: a.maxX
                        ))
                        continue
                    }
                }

                // 3) target above anchor
                if abs(t.maxY - a.minY) <= touchTolerancePt {
                    let s = max(a.minX, t.minX)
                    let e = min(a.maxX, t.maxX)
                    if e - s > 1 {
                        seams.append(DisplaySeam(
                            id: "\(anchor.id)-\(target.id)-h-top",
                            anchorDisplayID: anchor.id,
                            targetDisplayID: target.id,
                            anchorEdge: .top,
                            targetEdge: .bottom,
                            axis: .horizontal,
                            overlapStart: s,
                            overlapEnd: e,
                            seamCoordinate: a.minY
                        ))
                        continue
                    }
                }

                // 4) target below anchor
                if abs(t.minY - a.maxY) <= touchTolerancePt {
                    let s = max(a.minX, t.minX)
                    let e = min(a.maxX, t.maxX)
                    if e - s > 1 {
                        seams.append(DisplaySeam(
                            id: "\(anchor.id)-\(target.id)-h-bottom",
                            anchorDisplayID: anchor.id,
                            targetDisplayID: target.id,
                            anchorEdge: .bottom,
                            targetEdge: .top,
                            axis: .horizontal,
                            overlapStart: s,
                            overlapEnd: e,
                            seamCoordinate: a.maxY
                        ))
                        continue
                    }
                }
            }
        }
        return seams
    }

    /// Applies an in-memory preview draft without calling CoreGraphics display reconfiguration.
    public static func applyingDraft(
        _ draft: AlignmentDraft?,
        to displays: [DisplaySnapshot]
    ) -> [DisplaySnapshot] {
        guard let draft, abs(draft.originDelta) > 0.001 else { return displays }
        return displays.map { display in
            guard display.id == draft.targetDisplayID, !display.isMain else { return display }
            var origin = display.cgBounds.origin
            switch draft.axis {
            case .vertical:
                origin.y += draft.originDelta
            case .horizontal:
                origin.x += draft.originDelta
            }
            return display.withOrigin(origin)
        }
    }

    /// Clamps a proposed origin delta so the displays always remain connected along the seam.
    public static func clampOriginDelta(
        _ proposedDelta: Double,
        seam: DisplaySeam,
        displays: [DisplaySnapshot]
    ) -> Double {
        guard
            let target = displays.first(where: { $0.id == seam.targetDisplayID }),
            let range = allowedTargetOriginRange(seam: seam, displays: displays)
        else {
            return proposedDelta
        }
        let base = (seam.axis == .vertical) ? target.cgBounds.origin.y : target.cgBounds.origin.x
        let clamped = min(max(base + proposedDelta, range.lowerBound), range.upperBound)
        return (clamped - base).rounded()
    }

    /// Computes the movable display's origin delta from a direct bezel drag gesture.
    /// - Dragging on the secondary (target) side: `originDelta = -dragDeltaCG`
    /// - Dragging on the anchored (main) side: `originDelta = +dragDeltaCG`
    public static func originDeltaForSeamDrag(
        dragDeltaCG: Double,
        draggedIsTargetSide: Bool
    ) -> Double {
        let raw = draggedIsTargetSide ? -dragDeltaCG : dragDeltaCG
        return raw.rounded()
    }

    /// Computes the cursor warp destination after committing a display origin change
    /// so the physical cursor stays pinned on the exact pixel where the user released.
    public static func compensatedCursorCGPoint(
        cursorBeforeCG: CGPoint,
        oldTargetBounds: CGRect,
        newTargetOrigin: CGPoint
    ) -> CGPoint? {
        let expanded = oldTargetBounds.insetBy(dx: -2, dy: -2)
        guard expanded.contains(cursorBeforeCG) else { return nil }
        let dx = newTargetOrigin.x - oldTargetBounds.origin.x
        let dy = newTargetOrigin.y - oldTargetBounds.origin.y
        guard abs(dx) > 0.5 || abs(dy) > 0.5 else { return nil }
        let newBounds = CGRect(origin: newTargetOrigin, size: oldTargetBounds.size)
        let nx = min(max(cursorBeforeCG.x + dx, newBounds.minX + 1), newBounds.maxX - 1)
        let ny = min(max(cursorBeforeCG.y + dy, newBounds.minY + 1), newBounds.maxY - 1)
        return CGPoint(x: nx, y: ny)
    }

    /// Builds crossable and blocked edge segments for every detected seam.
    public static func buildEdgeOverlays(
        displays: [DisplaySnapshot],
        draft: AlignmentDraft?
    ) -> [DisplayEdgeOverlaySpec] {
        let previewDisplays = applyingDraft(draft, to: displays)
        let seams = detectSeams(displays: previewDisplays)
        var specs: [DisplayEdgeOverlaySpec] = []

        for seam in seams {
            if let anchor = previewDisplays.first(where: { $0.id == seam.anchorDisplayID }) {
                specs.append(makeEdgeSpec(
                    display: anchor,
                    edge: seam.anchorEdge,
                    seam: seam,
                    isTargetSide: false
                ))
            }
            if let target = previewDisplays.first(where: { $0.id == seam.targetDisplayID }) {
                specs.append(makeEdgeSpec(
                    display: target,
                    edge: seam.targetEdge,
                    seam: seam,
                    isTargetSide: true
                ))
            }
        }
        return specs
    }

    private static func makeEdgeSpec(
        display: DisplaySnapshot,
        edge: ScreenEdge,
        seam: DisplaySeam,
        isTargetSide: Bool
    ) -> DisplayEdgeOverlaySpec {
        let b = display.cgBounds
        let totalLength = edge.isVerticalEdge ? b.height : b.width
        let originAlong = edge.isVerticalEdge ? b.minY : b.minX

        let localStart = max(0, min(totalLength, seam.overlapStart - originAlong))
        let localEnd = max(localStart, min(totalLength, seam.overlapEnd - originAlong))

        var segments: [EdgeSegment] = []
        if localStart > 1 {
            segments.append(EdgeSegment(startLocal: 0, endLocal: localStart, isCrossable: false, seamID: nil))
        }
        if localEnd - localStart > 1 {
            segments.append(EdgeSegment(startLocal: localStart, endLocal: localEnd, isCrossable: true, seamID: seam.id))
        }
        if totalLength - localEnd > 1 {
            segments.append(EdgeSegment(startLocal: localEnd, endLocal: totalLength, isCrossable: false, seamID: nil))
        }

        return DisplayEdgeOverlaySpec(
            displayID: display.id,
            edge: edge,
            seamID: seam.id,
            isTargetSide: isTargetSide,
            segments: segments
        )
    }

    /// Projects cross-screen guide lines onto each display in local coordinates.
    public static func projectGuides(
        referencePointCG: CGPoint,
        displays: [DisplaySnapshot],
        draft: AlignmentDraft?,
        showHorizontal: Bool,
        showVertical: Bool
    ) -> [GuideLineProjection] {
        let previewDisplays = applyingDraft(draft, to: displays)
        let seams = detectSeams(displays: previewDisplays)

        return previewDisplays.map { disp in
            let b = disp.cgBounds
            var hLocalY: Double? = nil
            var vLocalX: Double? = nil

            if showHorizontal {
                let localY = referencePointCG.y - b.minY
                if localY >= 0 && localY <= b.height {
                    hLocalY = localY
                }
            }
            if showVertical {
                let localX = referencePointCG.x - b.minX
                if localX >= 0 && localX <= b.width {
                    vLocalX = localX
                }
            }

            var tickEdges: [ScreenEdge] = []
            for seam in seams {
                if seam.anchorDisplayID == disp.id {
                    tickEdges.append(seam.anchorEdge)
                } else if seam.targetDisplayID == disp.id {
                    tickEdges.append(seam.targetEdge)
                }
            }

            return GuideLineProjection(
                displayID: disp.id,
                horizontalLocalY: hLocalY,
                verticalLocalX: vLocalX,
                seamTickEdges: tickEdges
            )
        }
    }

    /// Returns the global reference coordinate used during a direct seam drag so that
    /// the opposite display's line stays pinned while the dragged side moves 1:1 with the pointer.
    public static func dragGuideReferencePointCG(
        dragStartCG: CGPoint,
        currentCursorCG: CGPoint,
        axis: SeamAxis,
        draggedIsTargetSide: Bool
    ) -> CGPoint {
        if draggedIsTargetSide {
            return dragStartCG
        }
        switch axis {
        case .vertical:
            return CGPoint(x: dragStartCG.x, y: currentCursorCG.y)
        case .horizontal:
            return CGPoint(x: currentCursorCG.x, y: dragStartCG.y)
        }
    }

    /// Midpoint of a shared seam in global CG coordinates (used when operating the top HUD).
    public static func seamMidpointCG(_ seam: DisplaySeam) -> CGPoint {
        let mid = (seam.overlapStart + seam.overlapEnd) * 0.5
        switch seam.axis {
        case .vertical:
            return CGPoint(x: seam.seamCoordinate, y: mid)
        case .horizontal:
            return CGPoint(x: mid, y: seam.seamCoordinate)
        }
    }

    /// Valid safe origin range for the secondary display along a seam.
    public static func allowedTargetOriginRange(
        seam: DisplaySeam,
        displays: [DisplaySnapshot]
    ) -> ClosedRange<Double>? {
        guard
            let anchor = displays.first(where: { $0.id == seam.anchorDisplayID }),
            let target = displays.first(where: { $0.id == seam.targetDisplayID })
        else {
            return nil
        }
        let a = anchor.cgBounds
        let t = target.cgBounds
        switch seam.axis {
        case .vertical:
            let margin = min(minOverlapMarginPt, t.height * 0.5, a.height * 0.5)
            let lo = (a.minY - t.height + margin).rounded()
            let hi = (a.maxY - margin).rounded()
            return lo <= hi ? lo...hi : hi...lo
        case .horizontal:
            let margin = min(minOverlapMarginPt, t.width * 0.5, a.width * 0.5)
            let lo = (a.minX - t.width + margin).rounded()
            let hi = (a.maxX - margin).rounded()
            return lo <= hi ? lo...hi : hi...lo
        }
    }
}
