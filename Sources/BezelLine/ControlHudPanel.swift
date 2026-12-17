import AppKit
import BezelLineCore
import Foundation

/// Floating translucent control HUD with dual-state mode switch, live offset slider, instant 1pt/10pt buttons, and reset.
@MainActor
final class ControlHudController {
    struct Actions {
        var onInstantNudge: (Double) -> Void
        var onSliderPreviewOrigin: (Double) -> Void
        var onSliderCommitOrigin: (Double) -> Void
        var onRestore: () -> Void
        var onSelectMode: (AlignmentMode) -> Void
        var onCycleStyle: () -> Void
        var onNextSeam: () -> Void
        var onHide: () -> Void
        var onQuit: () -> Void
        var onHoverChanged: (Bool) -> Void
    }

    struct ViewState {
        var targetName: String
        var axis: SeamAxis
        var currentCoordinate: Double
        var previewCoordinate: Double
        var allowedRange: ClosedRange<Double>
        var mmPerPoint: Double
        var canRestore: Bool
        var hasSecondaryDisplay: Bool
        var seamCount: Int
        var mode: AlignmentMode
        var style: GuideStyle
    }

    private final class PillButton: NSButton {
        override var intrinsicContentSize: NSSize {
            let base = super.intrinsicContentSize
            return NSSize(width: max(40, base.width + 16), height: 26)
        }
    }

    private final class HudContentView: NSVisualEffectView {
        var onHoverChanged: ((Bool) -> Void)?
        private var trackingArea: NSTrackingArea?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            onHoverChanged?(true)
        }

        override func mouseExited(with event: NSEvent) {
            onHoverChanged?(false)
        }
    }

    private final class HudPanel: NSPanel {
        var onScrollNudge: ((Double) -> Void)?

        init(contentRect: NSRect) {
            super.init(
                contentRect: contentRect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            isOpaque = false
            backgroundColor = .clear
            hasShadow = true
            isMovableByWindowBackground = true
            hidesOnDeactivate = false
            isReleasedWhenClosed = false
            level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 3)
            collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        }

        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { false }

        override func scrollWheel(with event: NSEvent) {
            let delta = event.scrollingDeltaY
            guard abs(delta) >= 0.5 else { return }
            let step: Double = delta > 0 ? 1 : -1
            onScrollNudge?(step)
        }
    }

    private let panel: HudPanel
    private let effectView: HudContentView
    private let statusDot = NSView()
    private let infoLabel = NSTextField(labelWithString: "")
    private let hintLabel = NSTextField(labelWithString: "")

    private let btnNextSeam = PillButton()
    private let btnModeAlign = PillButton()
    private let btnModeGuideOnly = PillButton()
    private let btnStyle = PillButton()
    private let btnHide = PillButton()
    private let btnQuit = PillButton()

    private let btnPlus10 = PillButton()
    private let btnPlus1 = PillButton()
    private let btnMinus1 = PillButton()
    private let btnMinus10 = PillButton()
    private let offsetSlider = NSSlider()
    private let btnRestore = PillButton()

    private let adjustRow = NSStackView()
    private var actions: Actions?
    private var hasPositionedOnce = false
    private var isSliderTracking = false
    private var isPointerInside = false

    init() {
        let initialRect = NSRect(x: 0, y: 0, width: 780, height: 104)
        panel = HudPanel(contentRect: initialRect)

        effectView = HudContentView(frame: NSRect(origin: .zero, size: initialRect.size))
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.appearance = NSAppearance(named: .darkAqua)
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 16
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 1.0
        effectView.layer?.borderColor = NSColor(srgbRed: 0.30, green: 0.88, blue: 1.0, alpha: 0.36).cgColor
        effectView.layer?.backgroundColor = NSColor(srgbRed: 0.05, green: 0.07, blue: 0.11, alpha: 0.78).cgColor

        panel.contentView = effectView
        setupSubviews()
    }

    func bind(actions: Actions) {
        self.actions = actions
        panel.onScrollNudge = { [weak self] step in
            self?.actions?.onInstantNudge(step)
        }
        effectView.onHoverChanged = { [weak self] inside in
            guard let self else { return }
            self.isPointerInside = inside
            self.actions?.onHoverChanged(inside)
        }
    }

    var isHovered: Bool { isPointerInside || isSliderTracking }

    func update(state: ViewState, mainScreenFrame: NSRect) {
        let axisName = (state.axis == .vertical) ? "Y" : "X"
        let upSym = (state.axis == .vertical) ? "↑" : "←"
        let downSym = (state.axis == .vertical) ? "↓" : "→"

        btnPlus10.title = "\(upSym)10"
        btnPlus1.title = "\(upSym)1"
        btnMinus1.title = "\(downSym)1"
        btnMinus10.title = "\(downSym)10"

        styleModeButton(btnModeAlign, active: state.mode == .fullAlign)
        styleModeButton(btnModeGuideOnly, active: state.mode == .guideOnly)
        btnStyle.title = state.style.title
        btnNextSeam.isHidden = !(state.mode == .fullAlign && state.seamCount > 1)

        let showAdjust = state.hasSecondaryDisplay && state.mode == .fullAlign
        adjustRow.isHidden = !showAdjust

        if !state.hasSecondaryDisplay {
            infoLabel.stringValue = L10n.singleDisplayInfo
            hintLabel.stringValue = L10n.singleDisplayHint
            statusDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
        } else {
            let curInt = Int(state.currentCoordinate.rounded())
            let preInt = Int(state.previewCoordinate.rounded())
            let delta = preInt - curInt
            if delta != 0 {
                let sign = delta > 0 ? "+" : ""
                let mmStr = String(format: "%@%.1fmm", delta >= 0 ? "+" : "", Double(delta) * state.mmPerPoint)
                infoLabel.stringValue = "\(state.targetName)  \(axisName): \(curInt) → \(preInt)pt  (\(sign)\(delta)pt · \(mmStr))"
                statusDot.layer?.backgroundColor = NSColor(srgbRed: 0.24, green: 0.94, blue: 1.0, alpha: 1.0).cgColor
            } else {
                infoLabel.stringValue = "\(state.targetName)  \(axisName): \(curInt)pt"
                statusDot.layer?.backgroundColor = NSColor(srgbRed: 0.28, green: 0.88, blue: 0.58, alpha: 1.0).cgColor
            }

            if !isSliderTracking {
                offsetSlider.minValue = state.allowedRange.lowerBound
                offsetSlider.maxValue = state.allowedRange.upperBound
                offsetSlider.doubleValue = state.previewCoordinate
            }
            btnRestore.isEnabled = state.canRestore

            if state.mode == .fullAlign {
                hintLabel.stringValue = L10n.alignHint(up: upSym, down: downSym)
            } else {
                hintLabel.stringValue = L10n.guideOnlyHint
            }
        }

        let targetWidth: CGFloat = showAdjust ? (state.seamCount > 1 ? 840 : 780) : 620
        let targetHeight: CGFloat = showAdjust ? 104 : 68

        if !hasPositionedOnce {
            let origin = NSPoint(
                x: (mainScreenFrame.midX - targetWidth * 0.5).rounded(),
                y: (mainScreenFrame.maxY - targetHeight - 42).rounded()
            )
            panel.setFrame(NSRect(origin: origin, size: NSSize(width: targetWidth, height: targetHeight)), display: true)
            hasPositionedOnce = true
        } else if abs(panel.frame.width - targetWidth) > 1 || abs(panel.frame.height - targetHeight) > 1 {
            let oldMidX = panel.frame.midX
            let oldTopY = panel.frame.maxY
            let newFrame = NSRect(
                x: (oldMidX - targetWidth * 0.5).rounded(),
                y: (oldTopY - targetHeight).rounded(),
                width: targetWidth,
                height: targetHeight
            )
            panel.setFrame(newFrame, display: true)
        }
    }

    func show() {
        panel.orderFrontRegardless()
    }

    func hide() {
        isPointerInside = false
        isSliderTracking = false
        panel.orderOut(nil)
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func focusForKeyboard() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func setupSubviews() {
        statusDot.wantsLayer = true
        statusDot.layer?.cornerRadius = 4
        statusDot.layer?.backgroundColor = NSColor(srgbRed: 0.28, green: 0.88, blue: 0.58, alpha: 1.0).cgColor
        statusDot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            statusDot.widthAnchor.constraint(equalToConstant: 8),
            statusDot.heightAnchor.constraint(equalToConstant: 8)
        ])

        infoLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .semibold)
        infoLabel.textColor = NSColor(srgbRed: 0.94, green: 0.98, blue: 1.0, alpha: 0.96)
        infoLabel.lineBreakMode = .byTruncatingTail
        infoLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        hintLabel.font = NSFont.systemFont(ofSize: 10.5, weight: .regular)
        hintLabel.textColor = NSColor(srgbRed: 0.74, green: 0.83, blue: 0.92, alpha: 0.82)
        hintLabel.lineBreakMode = .byTruncatingTail

        configurePillButton(btnNextSeam, title: L10n.nextSeamButton, action: #selector(handleNextSeam))
        configurePillButton(btnModeAlign, title: L10n.modeAlign, action: #selector(handleSelectAlign))
        configurePillButton(btnModeGuideOnly, title: L10n.modeGuideOnly, action: #selector(handleSelectGuideOnly))
        configurePillButton(btnStyle, title: L10n.styleOpticalCyan, action: #selector(handleCycleStyle))
        configurePillButton(btnHide, title: L10n.hideButton, action: #selector(handleHide))
        configurePillButton(btnQuit, title: L10n.quitButton, action: #selector(handleQuit))

        configurePillButton(btnPlus10, title: "↑10", action: #selector(handlePlus10))
        configurePillButton(btnPlus1, title: "↑1", action: #selector(handlePlus1))
        configurePillButton(btnMinus1, title: "↓1", action: #selector(handleMinus1))
        configurePillButton(btnMinus10, title: "↓10", action: #selector(handleMinus10))
        configurePillButton(btnRestore, title: L10n.resetButton, action: #selector(handleRestore))

        offsetSlider.isContinuous = true
        offsetSlider.target = self
        offsetSlider.action = #selector(handleSliderChanged(_:))
        offsetSlider.controlSize = .small
        offsetSlider.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let topRow = NSStackView(views: [
            statusDot,
            infoLabel,
            spacer,
            btnNextSeam,
            btnModeAlign,
            btnModeGuideOnly,
            btnStyle,
            btnHide,
            btnQuit
        ])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY
        topRow.spacing = 6

        let sliderTitle = NSTextField(labelWithString: L10n.offsetLabel)
        sliderTitle.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        sliderTitle.textColor = NSColor(srgbRed: 0.78, green: 0.88, blue: 0.96, alpha: 0.88)

        adjustRow.orientation = .horizontal
        adjustRow.alignment = .centerY
        adjustRow.spacing = 6
        adjustRow.setViews([
            sliderTitle,
            btnPlus10,
            btnPlus1,
            offsetSlider,
            btnMinus1,
            btnMinus10,
            btnRestore
        ], in: .leading)

        let root = NSStackView(views: [topRow, adjustRow, hintLabel])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 7
        root.translatesAutoresizingMaskIntoConstraints = false

        effectView.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 14),
            root.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -14),
            root.topAnchor.constraint(equalTo: effectView.topAnchor, constant: 10),
            root.bottomAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -10),
            topRow.widthAnchor.constraint(equalTo: root.widthAnchor),
            adjustRow.widthAnchor.constraint(equalTo: root.widthAnchor),
            offsetSlider.widthAnchor.constraint(greaterThanOrEqualToConstant: 210)
        ])
    }

    private func configurePillButton(_ button: NSButton, title: String, action: Selector) {
        button.title = title
        button.target = self
        button.action = action
        button.isBordered = false
        button.wantsLayer = true
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        button.contentTintColor = NSColor(srgbRed: 0.92, green: 0.96, blue: 1.0, alpha: 0.94)
        button.layer?.cornerRadius = 7
        button.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        button.layer?.borderWidth = 0.7
        button.layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
    }

    private func styleModeButton(_ button: NSButton, active: Bool) {
        if active {
            button.layer?.backgroundColor = NSColor(srgbRed: 0.16, green: 0.78, blue: 0.94, alpha: 0.92).cgColor
            button.layer?.borderColor = NSColor(srgbRed: 0.55, green: 0.96, blue: 1.0, alpha: 0.95).cgColor
            button.contentTintColor = NSColor(srgbRed: 0.02, green: 0.06, blue: 0.10, alpha: 1.0)
        } else {
            button.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.08).cgColor
            button.layer?.borderColor = NSColor(white: 1.0, alpha: 0.14).cgColor
            button.contentTintColor = NSColor(srgbRed: 0.86, green: 0.92, blue: 0.98, alpha: 0.85)
        }
    }

    @objc private func handleSliderChanged(_ sender: NSSlider) {
        let val = sender.doubleValue.rounded()
        guard let event = NSApp.currentEvent else {
            actions?.onSliderCommitOrigin(val)
            return
        }
        switch event.type {
        case .leftMouseDown, .leftMouseDragged:
            isSliderTracking = true
            actions?.onSliderPreviewOrigin(val)
        case .leftMouseUp:
            isSliderTracking = false
            actions?.onSliderCommitOrigin(val)
        default:
            isSliderTracking = false
            actions?.onSliderCommitOrigin(val)
        }
    }

    @objc private func handlePlus10() {
        focusForKeyboard()
        actions?.onInstantNudge(10)
    }

    @objc private func handlePlus1() {
        focusForKeyboard()
        actions?.onInstantNudge(1)
    }

    @objc private func handleMinus1() {
        focusForKeyboard()
        actions?.onInstantNudge(-1)
    }

    @objc private func handleMinus10() {
        focusForKeyboard()
        actions?.onInstantNudge(-10)
    }

    @objc private func handleNextSeam() { actions?.onNextSeam() }
    @objc private func handleRestore() { actions?.onRestore() }
    @objc private func handleSelectAlign() { actions?.onSelectMode(.fullAlign) }
    @objc private func handleSelectGuideOnly() { actions?.onSelectMode(.guideOnly) }
    @objc private func handleCycleStyle() { actions?.onCycleStyle() }
    @objc private func handleHide() { actions?.onHide() }
    @objc private func handleQuit() { actions?.onQuit() }
}
