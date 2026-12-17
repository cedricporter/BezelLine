import AppKit
import BezelLineCore
import Foundation

/// High-contrast optical dual-backing guide strip with bezel-edge alignment chevrons.
private final class GuideStripView: NSView {
    let isHorizontal: Bool
    var style: GuideStyle = .opticalCyan {
        didSet { if oldValue != style { needsDisplay = true } }
    }
    var isEmphasized: Bool = false {
        didSet { if oldValue != isEmphasized { needsDisplay = true } }
    }
    var tickEdges: [ScreenEdge] = [] {
        didSet { if oldValue != tickEdges { needsDisplay = true } }
    }

    init(frame: NSRect, isHorizontal: Bool) {
        self.isHorizontal = isHorizontal
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)

        let glowThickness: CGFloat = isEmphasized ? 9.0 : 6.0
        let casingThickness: CGFloat = isEmphasized ? 4.0 : 3.4
        let coreThickness: CGFloat = isEmphasized ? 2.0 : 1.5

        let coreColor = isEmphasized ? style.activeDragCoreColor : style.coreColor
        let glowColor = style.glowColor.withAlphaComponent(isEmphasized ? 0.48 : 0.24)

        if isHorizontal {
            let midY = bounds.midY
            ctx.setFillColor(glowColor.cgColor)
            ctx.fill(CGRect(x: 0, y: midY - glowThickness * 0.5, width: bounds.width, height: glowThickness))
            ctx.setFillColor(style.casingColor.cgColor)
            ctx.fill(CGRect(x: 0, y: midY - casingThickness * 0.5, width: bounds.width, height: casingThickness))
            ctx.setFillColor(coreColor.cgColor)
            ctx.fill(CGRect(x: 0, y: midY - coreThickness * 0.5, width: bounds.width, height: coreThickness))

            for edge in tickEdges {
                if edge == .left {
                    drawSeamChevron(ctx: ctx, atX: 0, midY: midY, pointsRight: true, color: coreColor)
                } else if edge == .right {
                    drawSeamChevron(ctx: ctx, atX: bounds.width, midY: midY, pointsRight: false, color: coreColor)
                }
            }
        } else {
            let midX = bounds.midX
            ctx.setFillColor(glowColor.cgColor)
            ctx.fill(CGRect(x: midX - glowThickness * 0.5, y: 0, width: glowThickness, height: bounds.height))
            ctx.setFillColor(style.casingColor.cgColor)
            ctx.fill(CGRect(x: midX - casingThickness * 0.5, y: 0, width: casingThickness, height: bounds.height))
            ctx.setFillColor(coreColor.cgColor)
            ctx.fill(CGRect(x: midX - coreThickness * 0.5, y: 0, width: coreThickness, height: bounds.height))

            for edge in tickEdges {
                if edge == .top {
                    drawVerticalSeamChevron(ctx: ctx, midX: midX, atY: bounds.height, pointsDown: true, color: coreColor)
                } else if edge == .bottom {
                    drawVerticalSeamChevron(ctx: ctx, midX: midX, atY: 0, pointsDown: false, color: coreColor)
                }
            }
        }
    }

    private func drawSeamChevron(ctx: CGContext, atX: CGFloat, midY: CGFloat, pointsRight: Bool, color: NSColor) {
        let len: CGFloat = 10
        let halfH: CGFloat = 5.5
        let dir: CGFloat = pointsRight ? 1 : -1

        let path = CGMutablePath()
        path.move(to: CGPoint(x: atX, y: midY - halfH))
        path.addLine(to: CGPoint(x: atX + dir * len, y: midY))
        path.addLine(to: CGPoint(x: atX, y: midY + halfH))
        path.closeSubpath()

        ctx.setFillColor(style.casingColor.cgColor)
        ctx.addPath(path)
        ctx.fillPath()

        let inner = CGMutablePath()
        inner.move(to: CGPoint(x: atX, y: midY - halfH + 1.5))
        inner.addLine(to: CGPoint(x: atX + dir * (len - 2.2), y: midY))
        inner.addLine(to: CGPoint(x: atX, y: midY + halfH - 1.5))
        inner.closeSubpath()

        ctx.setFillColor(color.cgColor)
        ctx.addPath(inner)
        ctx.fillPath()
    }

    private func drawVerticalSeamChevron(ctx: CGContext, midX: CGFloat, atY: CGFloat, pointsDown: Bool, color: NSColor) {
        let len: CGFloat = 10
        let halfW: CGFloat = 5.5
        let dir: CGFloat = pointsDown ? -1 : 1

        let path = CGMutablePath()
        path.move(to: CGPoint(x: midX - halfW, y: atY))
        path.addLine(to: CGPoint(x: midX, y: atY + dir * len))
        path.addLine(to: CGPoint(x: midX + halfW, y: atY))
        path.closeSubpath()

        ctx.setFillColor(style.casingColor.cgColor)
        ctx.addPath(path)
        ctx.fillPath()

        let inner = CGMutablePath()
        inner.move(to: CGPoint(x: midX - halfW + 1.5, y: atY))
        inner.addLine(to: CGPoint(x: midX, y: atY + dir * (len - 2.2)))
        inner.addLine(to: CGPoint(x: midX + halfW - 1.5, y: atY))
        inner.closeSubpath()

        ctx.setFillColor(color.cgColor)
        ctx.addPath(inner)
        ctx.fillPath()
    }
}

/// Manages lightweight per-display 14pt thin guide strip panels (zero full-screen redraws).
@MainActor
final class GuideLineOverlayController {
    private static let stripThickness: CGFloat = 14.0

    @MainActor
    private final class DisplayPool {
        let hPanel: ClickThroughOverlayPanel
        let hView: GuideStripView
        let vPanel: ClickThroughOverlayPanel
        let vView: GuideStripView

        init() {
            let hRect = NSRect(x: 0, y: 0, width: 100, height: GuideLineOverlayController.stripThickness)
            hPanel = ClickThroughOverlayPanel(contentRect: hRect)
            hView = GuideStripView(frame: NSRect(origin: .zero, size: hRect.size), isHorizontal: true)
            hPanel.contentView = hView

            let vRect = NSRect(x: 0, y: 0, width: GuideLineOverlayController.stripThickness, height: 100)
            vPanel = ClickThroughOverlayPanel(contentRect: vRect)
            vView = GuideStripView(frame: NSRect(origin: .zero, size: vRect.size), isHorizontal: false)
            vPanel.contentView = vView
        }

        func hideAll() {
            hPanel.orderOut(nil)
            vPanel.orderOut(nil)
        }
    }

    private var pools: [UInt32: DisplayPool] = [:]

    func update(
        projections: [GuideLineProjection],
        actualDisplays: [DisplaySnapshot],
        mainDisplayHeight: Double,
        style: GuideStyle,
        emphasized: Bool
    ) {
        let activeIDs = Set(actualDisplays.map(\.id))
        for (id, pool) in pools where !activeIDs.contains(id) {
            pool.hideAll()
            pools.removeValue(forKey: id)
        }

        let displayByID = Dictionary(uniqueKeysWithValues: actualDisplays.map { ($0.id, $0) })
        let half = Double(Self.stripThickness) * 0.5

        for proj in projections {
            guard let actualDisp = displayByID[proj.displayID] else { continue }
            let pool = pools[proj.displayID] ?? {
                let created = DisplayPool()
                pools[proj.displayID] = created
                return created
            }()

            let actualRect = actualDisp.cgBounds

            if let localY = proj.horizontalLocalY {
                let globalCGY = actualRect.minY + localY
                let stripCG = CGRect(
                    x: actualRect.minX,
                    y: globalCGY - half,
                    width: actualRect.width,
                    height: Double(Self.stripThickness)
                )
                let cocoa = AlignmentGeometry.cgRectToCocoa(stripCG, mainDisplayHeight: mainDisplayHeight)
                let rounded = NSRect(
                    x: cocoa.origin.x.rounded(),
                    y: cocoa.origin.y.rounded(),
                    width: cocoa.width.rounded(),
                    height: Self.stripThickness
                )
                pool.hView.style = style
                pool.hView.isEmphasized = emphasized
                pool.hView.tickEdges = proj.seamTickEdges
                applyFrame(rounded, to: pool.hPanel, view: pool.hView)
                if !pool.hPanel.isVisible {
                    pool.hPanel.orderFrontRegardless()
                }
            } else {
                pool.hPanel.orderOut(nil)
            }

            if let localX = proj.verticalLocalX {
                let globalCGX = actualRect.minX + localX
                let stripCG = CGRect(
                    x: globalCGX - half,
                    y: actualRect.minY,
                    width: Double(Self.stripThickness),
                    height: actualRect.height
                )
                let cocoa = AlignmentGeometry.cgRectToCocoa(stripCG, mainDisplayHeight: mainDisplayHeight)
                let rounded = NSRect(
                    x: cocoa.origin.x.rounded(),
                    y: cocoa.origin.y.rounded(),
                    width: Self.stripThickness,
                    height: cocoa.height.rounded()
                )
                pool.vView.style = style
                pool.vView.isEmphasized = emphasized
                pool.vView.tickEdges = proj.seamTickEdges
                applyFrame(rounded, to: pool.vPanel, view: pool.vView)
                if !pool.vPanel.isVisible {
                    pool.vPanel.orderFrontRegardless()
                }
            } else {
                pool.vPanel.orderOut(nil)
            }
        }
    }

    func hideAll() {
        for (_, pool) in pools {
            pool.hideAll()
        }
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
