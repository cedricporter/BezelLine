import AppKit
import BezelLineCore
import Foundation

/// Click-through edge strip rendering cyan crossable seams, center grab handles, and crimson blocked overhang edges.
private final class SeamVisualStripView: NSView {
    var spec: DisplayEdgeOverlaySpec? {
        didSet { if oldValue != spec { needsDisplay = true } }
    }
    var isHovered: Bool = false {
        didSet { if oldValue != isHovered { needsDisplay = true } }
    }
    var isDragging: Bool = false {
        didSet { if oldValue != isDragging { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let spec else { return }
        ctx.clear(bounds)

        let edge = spec.edge
        let cyanCore = NSColor(srgbRed: 0.22, green: 0.92, blue: 1.0, alpha: isDragging ? 1.0 : (isHovered ? 0.95 : 0.80))
        let cyanGlow = NSColor(srgbRed: 0.16, green: 0.84, blue: 1.0, alpha: isDragging ? 0.42 : (isHovered ? 0.30 : 0.16))
        let wallCore = NSColor(srgbRed: 1.0, green: 0.34, blue: 0.38, alpha: 0.45)
        let wallGlow = NSColor(srgbRed: 1.0, green: 0.26, blue: 0.30, alpha: 0.12)

        for seg in spec.segments where seg.length > 0.5 {
            let coreColor = seg.isCrossable ? cyanCore : wallCore
            let glowColor = seg.isCrossable ? cyanGlow : wallGlow
            let coreThick: CGFloat = seg.isCrossable ? (isDragging ? 4.5 : (isHovered ? 4.0 : 3.0)) : 2.0
            let glowThick: CGFloat = seg.isCrossable ? (isDragging ? 20.0 : (isHovered ? 16.0 : 12.0)) : 6.0

            switch edge {
            case .left:
                drawVerticalSegment(ctx: ctx, xCore: 0, xGlow: 0, coreW: coreThick, glowW: glowThick, yStart: seg.startLocal, yEnd: seg.endLocal, core: coreColor, glow: glowColor, flushRight: false, drawGrip: seg.isCrossable)
            case .right:
                drawVerticalSegment(ctx: ctx, xCore: bounds.width - coreThick, xGlow: bounds.width - glowThick, coreW: coreThick, glowW: glowThick, yStart: seg.startLocal, yEnd: seg.endLocal, core: coreColor, glow: glowColor, flushRight: true, drawGrip: seg.isCrossable)
            case .top:
                drawHorizontalSegment(ctx: ctx, yCore: 0, yGlow: 0, coreH: coreThick, glowH: glowThick, xStart: seg.startLocal, xEnd: seg.endLocal, core: coreColor, glow: glowColor, flushBottom: false, drawGrip: seg.isCrossable)
            case .bottom:
                drawHorizontalSegment(ctx: ctx, yCore: bounds.height - coreThick, yGlow: bounds.height - glowThick, coreH: coreThick, glowH: glowThick, xStart: seg.startLocal, xEnd: seg.endLocal, core: coreColor, glow: glowColor, flushBottom: true, drawGrip: seg.isCrossable)
            }
        }
    }

    private func drawVerticalSegment(
        ctx: CGContext,
        xCore: CGFloat,
        xGlow: CGFloat,
        coreW: CGFloat,
        glowW: CGFloat,
        yStart: Double,
        yEnd: Double,
        core: NSColor,
        glow: NSColor,
        flushRight: Bool,
        drawGrip: Bool
    ) {
        let rectGlow = CGRect(x: xGlow, y: yStart, width: glowW, height: yEnd - yStart)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [glow.cgColor, glow.withAlphaComponent(0).cgColor] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
            ctx.saveGState()
            ctx.clip(to: rectGlow)
            let startPt = CGPoint(x: flushRight ? rectGlow.maxX : rectGlow.minX, y: rectGlow.midY)
            let endPt = CGPoint(x: flushRight ? rectGlow.minX : rectGlow.maxX, y: rectGlow.midY)
            ctx.drawLinearGradient(grad, start: startPt, end: endPt, options: [])
            ctx.restoreGState()
        }

        ctx.setFillColor(core.cgColor)
        ctx.fill(CGRect(x: xCore, y: yStart, width: coreW, height: yEnd - yStart))

        if drawGrip && (yEnd - yStart) > 70 {
            let stopW: CGFloat = 10.0
            let stopX: CGFloat = flushRight ? bounds.width - stopW : 0
            ctx.fill(CGRect(x: stopX, y: yStart, width: stopW, height: 2.0))
            ctx.fill(CGRect(x: stopX, y: yEnd - 2.0, width: stopW, height: 2.0))

            let midY = (yStart + yEnd) * 0.5
            let pillH: CGFloat = isHovered || isDragging ? 78 : 66
            let pillW: CGFloat = isHovered || isDragging ? 24 : 20
            let pillX: CGFloat = flushRight ? bounds.width - pillW - 3 : 3
            let pillRect = CGRect(x: pillX, y: midY - pillH * 0.5, width: pillW, height: pillH)
            let path = CGPath(roundedRect: pillRect, cornerWidth: 8, cornerHeight: 8, transform: nil)

            ctx.setFillColor(NSColor(srgbRed: 0.04, green: 0.08, blue: 0.13, alpha: isDragging ? 0.96 : 0.86).cgColor)
            ctx.addPath(path)
            ctx.fillPath()

            ctx.setStrokeColor(core.cgColor)
            ctx.setLineWidth(isDragging ? 1.8 : 1.2)
            ctx.addPath(path)
            ctx.strokePath()

            let symAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .bold),
                .foregroundColor: NSColor(srgbRed: 0.92, green: 0.99, blue: 1.0, alpha: 0.96)
            ]
            let sym = "↕" as NSString
            let symSize = sym.size(withAttributes: symAttrs)
            sym.draw(
                at: NSPoint(x: pillRect.midX - symSize.width * 0.5, y: pillRect.midY - symSize.height * 0.5),
                withAttributes: symAttrs
            )
        }
    }

    private func drawHorizontalSegment(
        ctx: CGContext,
        yCore: CGFloat,
        yGlow: CGFloat,
        coreH: CGFloat,
        glowH: CGFloat,
        xStart: Double,
        xEnd: Double,
        core: NSColor,
        glow: NSColor,
        flushBottom: Bool,
        drawGrip: Bool
    ) {
        let rectGlow = CGRect(x: xStart, y: yGlow, width: xEnd - xStart, height: glowH)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [glow.cgColor, glow.withAlphaComponent(0).cgColor] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
            ctx.saveGState()
            ctx.clip(to: rectGlow)
            let startPt = CGPoint(x: rectGlow.midX, y: flushBottom ? rectGlow.maxY : rectGlow.minY)
            let endPt = CGPoint(x: rectGlow.midX, y: flushBottom ? rectGlow.minY : rectGlow.maxY)
            ctx.drawLinearGradient(grad, start: startPt, end: endPt, options: [])
            ctx.restoreGState()
        }

        ctx.setFillColor(core.cgColor)
        ctx.fill(CGRect(x: xStart, y: yCore, width: xEnd - xStart, height: coreH))

        if drawGrip && (xEnd - xStart) > 70 {
            let stopH: CGFloat = 10.0
            let stopY: CGFloat = flushBottom ? bounds.height - stopH : 0
            ctx.fill(CGRect(x: xStart, y: stopY, width: 2.0, height: stopH))
            ctx.fill(CGRect(x: xEnd - 2.0, y: stopY, width: 2.0, height: stopH))

            let midX = (xStart + xEnd) * 0.5
            let pillW: CGFloat = isHovered || isDragging ? 78 : 66
            let pillH: CGFloat = isHovered || isDragging ? 24 : 20
            let pillY: CGFloat = flushBottom ? bounds.height - pillH - 3 : 3
            let pillRect = CGRect(x: midX - pillW * 0.5, y: pillY, width: pillW, height: pillH)
            let path = CGPath(roundedRect: pillRect, cornerWidth: 8, cornerHeight: 8, transform: nil)

            ctx.setFillColor(NSColor(srgbRed: 0.04, green: 0.08, blue: 0.13, alpha: isDragging ? 0.96 : 0.86).cgColor)
            ctx.addPath(path)
            ctx.fillPath()

            ctx.setStrokeColor(core.cgColor)
            ctx.setLineWidth(isDragging ? 1.8 : 1.2)
            ctx.addPath(path)
            ctx.strokePath()

            let symAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 13, weight: .bold),
                .foregroundColor: NSColor(srgbRed: 0.92, green: 0.99, blue: 1.0, alpha: 0.96)
            ]
            let sym = "↔" as NSString
            let symSize = sym.size(withAttributes: symAttrs)
            sym.draw(
                at: NSPoint(x: pillRect.midX - symSize.width * 0.5, y: pillRect.midY - symSize.height * 0.5),
                withAttributes: symAttrs
            )
        }
    }
}

/// Interactive transparent grab zone overlaying only the crossable seam segment.
private final class SeamGrabHandlePanel: NSPanel {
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
        ignoresMouseEvents = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class SeamGrabHandleView: NSView {
    var seamID: String = ""
    var isTargetSide: Bool = true
    var axis: SeamAxis = .vertical

    var onHoverChanged: ((String, Bool) -> Void)?
    var onDragBegan: ((String, Bool, CGPoint) -> Void)?
    var onDragChanged: ((String, Bool, CGPoint) -> Void)?
    var onDragEnded: ((String, Bool, CGPoint) -> Void)?

    private var trackingArea: NSTrackingArea?
    private var isDraggingNow = false

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        let cursor: NSCursor = (axis == .vertical) ? .resizeUpDown : .resizeLeftRight
        addCursorRect(bounds, cursor: cursor)
    }

    override func cursorUpdate(with event: NSEvent) {
        let cursor: NSCursor = (axis == .vertical) ? .resizeUpDown : .resizeLeftRight
        cursor.set()
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(seamID, true)
        let cursor: NSCursor = (axis == .vertical) ? .resizeUpDown : .resizeLeftRight
        cursor.set()
    }

    override func mouseExited(with event: NSEvent) {
        if !isDraggingNow {
            onHoverChanged?(seamID, false)
            NSCursor.arrow.set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        isDraggingNow = true
        let cursor: NSCursor = (axis == .vertical) ? .resizeUpDown : .resizeLeftRight
        cursor.push()
        onDragBegan?(seamID, isTargetSide, DisplayHardware.currentCursorCGPoint())
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDraggingNow else { return }
        onDragChanged?(seamID, isTargetSide, DisplayHardware.currentCursorCGPoint())
    }

    override func mouseUp(with event: NSEvent) {
        guard isDraggingNow else { return }
        isDraggingNow = false
        NSCursor.pop()
        onDragEnded?(seamID, isTargetSide, DisplayHardware.currentCursorCGPoint())
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 1.0, alpha: 0.002).setFill()
        dirtyRect.fill()
    }
}

/// Floating delta readout pill displayed beside the pointer during a direct seam drag.
private final class DragReadoutView: NSView {
    var text: String = "" {
        didSet { if oldValue != text { needsDisplay = true } }
    }

    override var isOpaque: Bool { false }

    func preferredSize() -> NSSize {
        let attrs = textAttributes()
        let size = (text as NSString).size(withAttributes: attrs)
        return NSSize(width: ceil(size.width) + 34, height: 30)
    }

    private func textAttributes() -> [NSAttributedString.Key: Any] {
        [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold),
            .foregroundColor: NSColor(srgbRed: 0.94, green: 0.98, blue: 1.0, alpha: 0.96)
        ]
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)

        let pillRect = bounds.insetBy(dx: 1, dy: 1)
        let radius = pillRect.height * 0.5
        let path = CGPath(roundedRect: pillRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        ctx.setFillColor(NSColor(srgbRed: 0.05, green: 0.07, blue: 0.11, alpha: 0.92).cgColor)
        ctx.addPath(path)
        ctx.fillPath()

        ctx.setStrokeColor(NSColor(srgbRed: 0.24, green: 0.90, blue: 1.0, alpha: 0.65).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(path)
        ctx.strokePath()

        let dotRect = CGRect(x: 12, y: bounds.midY - 3.5, width: 7, height: 7)
        ctx.setFillColor(NSColor(srgbRed: 0.24, green: 0.94, blue: 1.0, alpha: 1.0).cgColor)
        ctx.fillEllipse(in: dotRect)

        let attrs = textAttributes()
        let nsStr = text as NSString
        let strSize = nsStr.size(withAttributes: attrs)
        let origin = NSPoint(x: 24, y: (bounds.height - strSize.height) * 0.5 - 0.5)
        nsStr.draw(at: origin, withAttributes: attrs)
    }
}

/// Coordinates visual seam strips, interactive grab zones, and the drag readout pill.
@MainActor
final class SeamOverlayController {
    private static let visualStripThickness: CGFloat = 32.0
    private static let grabHandleThickness: CGFloat = 28.0

    struct DragCallbacks {
        var onDragBegan: (String, Bool, CGPoint) -> Void
        var onDragChanged: (String, Bool, CGPoint) -> Void
        var onDragEnded: (String, Bool, CGPoint) -> Void
    }

    private struct EdgeKey: Hashable {
        let displayID: UInt32
        let edge: ScreenEdge
    }

    @MainActor
    private final class VisualEntry {
        let panel: ClickThroughOverlayPanel
        let view: SeamVisualStripView
        init() {
            panel = ClickThroughOverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 32, height: 32))
            view = SeamVisualStripView(frame: NSRect(x: 0, y: 0, width: 32, height: 32))
            panel.contentView = view
        }
    }

    @MainActor
    private final class GrabEntry {
        let panel: SeamGrabHandlePanel
        let view: SeamGrabHandleView
        init() {
            panel = SeamGrabHandlePanel(contentRect: NSRect(x: 0, y: 0, width: 28, height: 28))
            view = SeamGrabHandleView(frame: NSRect(x: 0, y: 0, width: 28, height: 28))
            panel.contentView = view
        }
    }

    var callbacks: DragCallbacks?

    private var visualEntries: [EdgeKey: VisualEntry] = [:]
    private var grabEntries: [EdgeKey: GrabEntry] = [:]
    private var hoveredSeamID: String?
    private var draggingSeamID: String?

    private let readoutPanel: ClickThroughOverlayPanel
    private let readoutView: DragReadoutView

    init() {
        readoutPanel = ClickThroughOverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 180, height: 30))
        readoutPanel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 2)
        readoutView = DragReadoutView(frame: NSRect(x: 0, y: 0, width: 180, height: 30))
        readoutPanel.contentView = readoutView
    }

    func update(
        specs: [DisplayEdgeOverlaySpec],
        actualDisplays: [DisplaySnapshot],
        mainDisplayHeight: Double,
        interactive: Bool,
        draggingSeamID: String?
    ) {
        self.draggingSeamID = draggingSeamID

        let displayByID = Dictionary(uniqueKeysWithValues: actualDisplays.map { ($0.id, $0) })
        var activeKeys = Set<EdgeKey>()

        for spec in specs {
            guard let actualDisp = displayByID[spec.displayID] else { continue }
            let key = EdgeKey(displayID: spec.displayID, edge: spec.edge)
            activeKeys.insert(key)

            let visual = visualEntries[key] ?? {
                let created = VisualEntry()
                visualEntries[key] = created
                return created
            }()

            let visualRect = edgeStripCocoaRect(
                displayBoundsCG: actualDisp.cgBounds,
                edge: spec.edge,
                thickness: Double(Self.visualStripThickness),
                mainDisplayHeight: mainDisplayHeight
            )
            visual.view.spec = spec
            visual.view.isHovered = (hoveredSeamID == spec.seamID)
            visual.view.isDragging = (draggingSeamID == spec.seamID)
            applyFrame(visualRect, to: visual.panel, view: visual.view)
            if !visual.panel.isVisible {
                visual.panel.orderFrontRegardless()
            }

            if interactive, let crossable = spec.segments.first(where: { $0.isCrossable && $0.length > 4 }) {
                let grab = grabEntries[key] ?? {
                    let created = GrabEntry()
                    created.view.onHoverChanged = { [weak self] seamID, isHovering in
                        guard let self else { return }
                        self.hoveredSeamID = isHovering ? seamID : (self.hoveredSeamID == seamID ? nil : self.hoveredSeamID)
                        self.refreshHighlightStates()
                    }
                    created.view.onDragBegan = { [weak self] seamID, isTarget, pt in
                        self?.callbacks?.onDragBegan(seamID, isTarget, pt)
                    }
                    created.view.onDragChanged = { [weak self] seamID, isTarget, pt in
                        self?.callbacks?.onDragChanged(seamID, isTarget, pt)
                    }
                    created.view.onDragEnded = { [weak self] seamID, isTarget, pt in
                        self?.callbacks?.onDragEnded(seamID, isTarget, pt)
                    }
                    grabEntries[key] = created
                    return created
                }()

                grab.view.seamID = spec.seamID
                grab.view.isTargetSide = spec.isTargetSide
                grab.view.axis = spec.edge.isVerticalEdge ? .vertical : .horizontal

                let grabRect = segmentStripCocoaRect(
                    displayBoundsCG: actualDisp.cgBounds,
                    edge: spec.edge,
                    startLocal: crossable.startLocal,
                    endLocal: crossable.endLocal,
                    thickness: Double(Self.grabHandleThickness),
                    mainDisplayHeight: mainDisplayHeight
                )
                applyFrame(grabRect, to: grab.panel, view: grab.view)
                grab.panel.invalidateCursorRects(for: grab.view)
                if !grab.panel.isVisible {
                    grab.panel.orderFrontRegardless()
                }
            } else {
                grabEntries[key]?.panel.orderOut(nil)
            }
        }

        for (key, entry) in visualEntries where !activeKeys.contains(key) {
            entry.panel.orderOut(nil)
            visualEntries.removeValue(forKey: key)
        }
        for (key, entry) in grabEntries where !activeKeys.contains(key) {
            entry.panel.orderOut(nil)
            grabEntries.removeValue(forKey: key)
        }
    }

    func showDragReadout(text: String, nearCGPoint pt: CGPoint, mainDisplayHeight: Double) {
        readoutView.text = text
        let size = readoutView.preferredSize()
        let cocoaPt = AlignmentGeometry.cgPointToCocoa(pt, mainDisplayHeight: mainDisplayHeight)
        let frame = NSRect(
            x: (cocoaPt.x + 26).rounded(),
            y: (cocoaPt.y - size.height * 0.5).rounded(),
            width: size.width,
            height: size.height
        )
        applyFrame(frame, to: readoutPanel, view: readoutView)
        readoutView.needsDisplay = true
        if !readoutPanel.isVisible {
            readoutPanel.orderFrontRegardless()
        }
    }

    func hideDragReadout() {
        readoutPanel.orderOut(nil)
    }

    func hideAll() {
        hoveredSeamID = nil
        draggingSeamID = nil
        for (_, entry) in visualEntries { entry.panel.orderOut(nil) }
        for (_, entry) in grabEntries { entry.panel.orderOut(nil) }
        readoutPanel.orderOut(nil)
    }

    private func refreshHighlightStates() {
        for (_, entry) in visualEntries {
            guard let seamID = entry.view.spec?.seamID else { continue }
            entry.view.isHovered = (hoveredSeamID == seamID)
            entry.view.isDragging = (draggingSeamID == seamID)
        }
    }

    private func edgeStripCocoaRect(
        displayBoundsCG b: CGRect,
        edge: ScreenEdge,
        thickness: Double,
        mainDisplayHeight: Double
    ) -> NSRect {
        let cg: CGRect
        switch edge {
        case .left:
            cg = CGRect(x: b.minX, y: b.minY, width: thickness, height: b.height)
        case .right:
            cg = CGRect(x: b.maxX - thickness, y: b.minY, width: thickness, height: b.height)
        case .top:
            cg = CGRect(x: b.minX, y: b.minY, width: b.width, height: thickness)
        case .bottom:
            cg = CGRect(x: b.minX, y: b.maxY - thickness, width: b.width, height: thickness)
        }
        return AlignmentGeometry.cgRectToCocoa(cg, mainDisplayHeight: mainDisplayHeight).integral
    }

    private func segmentStripCocoaRect(
        displayBoundsCG b: CGRect,
        edge: ScreenEdge,
        startLocal: Double,
        endLocal: Double,
        thickness: Double,
        mainDisplayHeight: Double
    ) -> NSRect {
        let cg: CGRect
        switch edge {
        case .left:
            cg = CGRect(x: b.minX, y: b.minY + startLocal, width: thickness, height: endLocal - startLocal)
        case .right:
            cg = CGRect(x: b.maxX - thickness, y: b.minY + startLocal, width: thickness, height: endLocal - startLocal)
        case .top:
            cg = CGRect(x: b.minX + startLocal, y: b.minY, width: endLocal - startLocal, height: thickness)
        case .bottom:
            cg = CGRect(x: b.minX + startLocal, y: b.maxY - thickness, width: endLocal - startLocal, height: thickness)
        }
        return AlignmentGeometry.cgRectToCocoa(cg, mainDisplayHeight: mainDisplayHeight).integral
    }

    private func applyFrame(_ frame: NSRect, to panel: NSPanel, view: NSView) {
        let sizeChanged = abs(panel.frame.width - frame.width) > 0.5
            || abs(panel.frame.height - frame.height) > 0.5
        if sizeChanged {
            panel.setFrame(frame, display: true)
            view.frame = NSRect(origin: .zero, size: frame.size)
            view.needsDisplay = true
        } else if abs(panel.frame.origin.x - frame.origin.x) > 0.4
            || abs(panel.frame.origin.y - frame.origin.y) > 0.4
        {
            panel.setFrameOrigin(frame.origin)
        }
    }
}
