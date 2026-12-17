import AppKit
import BezelLineCore
import CoreGraphics
import Foundation

/// Main application controller coordinating the status bar menu, mouse tracking, guide overlays, seam dragging, and CoreGraphics persistence.
@MainActor
final class AppController: NSObject, NSApplicationDelegate {
    private let guideOverlay = GuideLineOverlayController()
    private let seamOverlay = SeamOverlayController()
    private let hud = ControlHudController()

    private var statusItem: NSStatusItem?
    private var toggleMenuItem: NSMenuItem?
    private var modeMenuItem: NSMenuItem?
    private var styleMenuItems: [GuideStyle: NSMenuItem] = [:]
    private var restoreMenuItem: NSMenuItem?

    private var displays: [DisplaySnapshot] = []
    private var initialSnapshot: [DisplaySnapshot] = []
    private var seams: [DisplaySeam] = []
    private var selectedSeamID: String?

    private var isOverlayVisible: Bool = true
    private var mode: AlignmentMode = .fullAlign
    private var style: GuideStyle = .opticalCyan

    private var draft: AlignmentDraft?

    private struct ActiveSeamDrag {
        let seam: DisplaySeam
        let draggedIsTargetSide: Bool
        let startCursorCG: CGPoint
        var currentCursorCG: CGPoint
    }
    private var activeDrag: ActiveSeamDrag?

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var cursorFallbackTimer: Timer?
    private var lastRenderedRefCG: CGPoint = .zero
    private var screenObserver: NSObjectProtocol?

    private let verifyMode: Bool
    private let verifyResultPath: String?

    init(verifyMode: Bool, verifyResultPath: String?) {
        self.verifyMode = verifyMode
        self.verifyResultPath = verifyResultPath
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        reloadDisplays(captureInitialIfEmpty: true)
        setupMenuBar()
        setupCallbacks()
        setupObservers()

        if verifyMode {
            runSelfVerificationAndQuit()
            return
        }

        showOverlay()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopMonitoring()
        guideOverlay.hideAll()
        seamOverlay.hideAll()
        hud.hide()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let img = NSImage(systemSymbolName: "align.horizontal.center", accessibilityDescription: "BezelLine") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "┼"
            }
            button.toolTip = L10n.appTooltip
        }

        let menu = NSMenu()
        let toggle = NSMenuItem(title: L10n.menuHideOverlay, action: #selector(menuToggleOverlay), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        toggleMenuItem = toggle

        let modeItem = NSMenuItem(title: L10n.menuSwitchToGuideOnly, action: #selector(menuToggleMode), keyEquivalent: "")
        modeItem.target = self
        menu.addItem(modeItem)
        modeMenuItem = modeItem

        menu.addItem(.separator())

        let styleHeader = NSMenuItem(title: L10n.menuStyleHeader, action: nil, keyEquivalent: "")
        styleHeader.isEnabled = false
        menu.addItem(styleHeader)

        for s in GuideStyle.allCases {
            let mi = NSMenuItem(title: "  \(s.title)", action: #selector(menuSelectStyle(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = s.rawValue
            menu.addItem(mi)
            styleMenuItems[s] = mi
        }

        menu.addItem(.separator())

        let restore = NSMenuItem(title: L10n.menuRestoreInitial, action: #selector(menuRestoreInitial), keyEquivalent: "")
        restore.target = self
        menu.addItem(restore)
        restoreMenuItem = restore

        let openSettings = NSMenuItem(title: L10n.menuOpenDisplaySettings, action: #selector(menuOpenDisplaySettings), keyEquivalent: "")
        openSettings.target = self
        menu.addItem(openSettings)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: L10n.menuQuit, action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
        syncMenuStates()
    }

    private func setupCallbacks() {
        seamOverlay.callbacks = SeamOverlayController.DragCallbacks(
            onDragBegan: { [weak self] seamID, isTargetSide, pt in
                self?.handleSeamDragBegan(seamID: seamID, isTargetSide: isTargetSide, startCG: pt)
            },
            onDragChanged: { [weak self] seamID, isTargetSide, pt in
                self?.handleSeamDragChanged(seamID: seamID, isTargetSide: isTargetSide, currentCG: pt)
            },
            onDragEnded: { [weak self] seamID, isTargetSide, pt in
                self?.handleSeamDragEnded(seamID: seamID, isTargetSide: isTargetSide, endCG: pt)
            }
        )

        hud.bind(actions: ControlHudController.Actions(
            onInstantNudge: { [weak self] delta in
                self?.instantNudgeActiveSeam(by: delta)
            },
            onSliderPreviewOrigin: { [weak self] targetCoord in
                self?.previewTargetOrigin(targetCoord)
            },
            onSliderCommitOrigin: { [weak self] targetCoord in
                self?.commitTargetOrigin(targetCoord)
            },
            onRestore: { [weak self] in
                self?.restoreInitialLayout()
            },
            onSelectMode: { [weak self] newMode in
                self?.selectMode(newMode)
            },
            onCycleStyle: { [weak self] in
                self?.style = self?.style.next ?? .opticalCyan
                self?.syncMenuStates()
                self?.renderAll(force: true)
            },
            onNextSeam: { [weak self] in
                self?.cycleActiveSeam()
            },
            onHide: { [weak self] in
                self?.hideOverlay()
            },
            onQuit: {
                NSApp.terminate(nil)
            },
            onHoverChanged: { [weak self] _ in
                self?.renderAll(force: false)
            }
        ))
    }

    private func setupObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeDrag = nil
                self.draft = nil
                self.seamOverlay.hideDragReadout()
                self.reloadDisplays(captureInitialIfEmpty: false)
                if self.isOverlayVisible {
                    self.renderAll(force: true)
                }
            }
        }
    }

    // MARK: - Visibility & Input Monitoring

    private func showOverlay() {
        isOverlayVisible = true
        reloadDisplays(captureInitialIfEmpty: false)
        startMonitoring()
        hud.show()
        renderAll(force: true)
        syncMenuStates()
    }

    private func hideOverlay() {
        isOverlayVisible = false
        activeDrag = nil
        draft = nil
        stopMonitoring()
        guideOverlay.hideAll()
        seamOverlay.hideAll()
        hud.hide()
        syncMenuStates()
    }

    private func selectMode(_ newMode: AlignmentMode) {
        guard mode != newMode else { return }
        mode = newMode
        if mode == .guideOnly {
            activeDrag = nil
            draft = nil
            seamOverlay.hideAll()
        }
        syncMenuStates()
        renderAll(force: true)
    }

    private func cycleActiveSeam() {
        guard seams.count > 1 else { return }
        if let currentID = selectedSeamID,
           let idx = seams.firstIndex(where: { $0.id == currentID })
        {
            selectedSeamID = seams[(idx + 1) % seams.count].id
        } else {
            selectedSeamID = seams.first?.id
        }
        renderAll(force: true)
    }

    private func startMonitoring() {
        stopMonitoring()

        let mouseMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouseMask) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleCursorUpdated()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mouseMask) { [weak self] event in
            self?.handleCursorUpdated()
            return event
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isOverlayVisible else { return event }
            return self.handleKeyDown(event) ? nil : event
        }

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleCursorUpdated()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        cursorFallbackTimer = timer
    }

    private func stopMonitoring() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        cursorFallbackTimer?.invalidate()
        cursorFallbackTimer = nil
    }

    private func currentGuideReferencePointCG() -> CGPoint {
        if let drag = activeDrag {
            return AlignmentGeometry.dragGuideReferencePointCG(
                dragStartCG: drag.startCursorCG,
                currentCursorCG: drag.currentCursorCG,
                axis: drag.seam.axis,
                draggedIsTargetSide: drag.draggedIsTargetSide
            )
        }
        if mode == .fullAlign, hud.isHovered, let seam = activeSeam() {
            return AlignmentGeometry.seamMidpointCG(seam)
        }
        return DisplayHardware.currentCursorCGPoint()
    }

    private func handleCursorUpdated() {
        guard isOverlayVisible, activeDrag == nil else { return }
        let ref = currentGuideReferencePointCG()
        if abs(ref.x - lastRenderedRefCG.x) < 0.25 && abs(ref.y - lastRenderedRefCG.y) < 0.25 {
            return
        }
        lastRenderedRefCG = ref
        renderGuidesOnly(referencePointCG: ref, emphasized: draft != nil || hud.isHovered)
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53: // Esc
            if draft != nil || activeDrag != nil {
                activeDrag = nil
                draft = nil
                seamOverlay.hideDragReadout()
                renderAll(force: true)
            } else {
                hideOverlay()
            }
            return true
        case 126: // Up arrow
            guard mode == .fullAlign, activeSeam()?.axis == .vertical else { return false }
            instantNudgeActiveSeam(by: stepForModifiers(event.modifierFlags))
            return true
        case 125: // Down arrow
            guard mode == .fullAlign, activeSeam()?.axis == .vertical else { return false }
            instantNudgeActiveSeam(by: -stepForModifiers(event.modifierFlags))
            return true
        case 123: // Left arrow
            guard mode == .fullAlign, activeSeam()?.axis == .horizontal else { return false }
            instantNudgeActiveSeam(by: stepForModifiers(event.modifierFlags))
            return true
        case 124: // Right arrow
            guard mode == .fullAlign, activeSeam()?.axis == .horizontal else { return false }
            instantNudgeActiveSeam(by: -stepForModifiers(event.modifierFlags))
            return true
        case 6 where event.modifierFlags.contains(.command): // Cmd+Z
            restoreInitialLayout()
            return true
        default:
            return false
        }
    }

    private func stepForModifiers(_ flags: NSEvent.ModifierFlags) -> Double {
        if flags.contains(.option) { return 50 }
        if flags.contains(.shift) { return 10 }
        return 1
    }

    // MARK: - Direct Seam Dragging & Instant Nudge

    private func handleSeamDragBegan(seamID: String, isTargetSide: Bool, startCG: CGPoint) {
        guard mode == .fullAlign, let seam = seams.first(where: { $0.id == seamID }) else { return }
        selectedSeamID = seam.id
        draft = AlignmentDraft(targetDisplayID: seam.targetDisplayID, axis: seam.axis, originDelta: 0)
        activeDrag = ActiveSeamDrag(
            seam: seam,
            draggedIsTargetSide: isTargetSide,
            startCursorCG: startCG,
            currentCursorCG: startCG
        )
        renderAll(force: true)
    }

    private func handleSeamDragChanged(seamID: String, isTargetSide: Bool, currentCG: CGPoint) {
        guard var drag = activeDrag, drag.seam.id == seamID else { return }
        drag.currentCursorCG = currentCG
        activeDrag = drag

        let rawDeltaCG: Double = (drag.seam.axis == .vertical)
            ? (currentCG.y - drag.startCursorCG.y)
            : (currentCG.x - drag.startCursorCG.x)
        let proposedOriginDelta = AlignmentGeometry.originDeltaForSeamDrag(
            dragDeltaCG: rawDeltaCG,
            draggedIsTargetSide: drag.draggedIsTargetSide
        )
        let clamped = AlignmentGeometry.clampOriginDelta(
            proposedOriginDelta,
            seam: drag.seam,
            displays: displays
        )
        draft = AlignmentDraft(
            targetDisplayID: drag.seam.targetDisplayID,
            axis: drag.seam.axis,
            originDelta: clamped
        )

        renderAll(force: true)

        if let target = displays.first(where: { $0.id == drag.seam.targetDisplayID }) {
            let mmPerPt = (drag.seam.axis == .vertical) ? target.mmPerPointY : target.mmPerPointX
            let axisName = (drag.seam.axis == .vertical) ? "ΔY" : "ΔX"
            let ptInt = Int(clamped.rounded())
            let sign = ptInt >= 0 ? "+" : ""
            let mmText = String(format: "%@%.1f mm", clamped >= 0 ? "+" : "", clamped * mmPerPt)
            seamOverlay.showDragReadout(
                text: "\(axisName) \(sign)\(ptInt) pt · \(mmText)",
                nearCGPoint: currentCG,
                mainDisplayHeight: DisplayHardware.mainDisplayHeight()
            )
        }
    }

    private func handleSeamDragEnded(seamID: String, isTargetSide: Bool, endCG: CGPoint) {
        guard let drag = activeDrag, drag.seam.id == seamID else { return }
        activeDrag = nil
        seamOverlay.hideDragReadout()

        if let currentDraft = draft, abs(currentDraft.originDelta) >= 1 {
            applyDraftToSystem(currentDraft, warpCursor: true, cursorBeforeCG: endCG)
        } else {
            draft = nil
            renderAll(force: true)
        }
    }

    private func previewTargetOrigin(_ targetCoord: Double) {
        guard mode == .fullAlign,
              let seam = activeSeam(),
              let target = displays.first(where: { $0.id == seam.targetDisplayID })
        else { return }
        let base = (seam.axis == .vertical) ? target.cgBounds.origin.y : target.cgBounds.origin.x
        let clamped = AlignmentGeometry.clampOriginDelta(targetCoord - base, seam: seam, displays: displays)
        draft = AlignmentDraft(targetDisplayID: seam.targetDisplayID, axis: seam.axis, originDelta: clamped)
        renderAll(force: true)
    }

    private func commitTargetOrigin(_ targetCoord: Double) {
        guard mode == .fullAlign,
              let seam = activeSeam(),
              let target = displays.first(where: { $0.id == seam.targetDisplayID })
        else {
            draft = nil
            return
        }
        let base = (seam.axis == .vertical) ? target.cgBounds.origin.y : target.cgBounds.origin.x
        let clamped = AlignmentGeometry.clampOriginDelta(targetCoord - base, seam: seam, displays: displays)
        if abs(clamped) >= 1 {
            applyDraftToSystem(
                AlignmentDraft(targetDisplayID: seam.targetDisplayID, axis: seam.axis, originDelta: clamped),
                warpCursor: false,
                cursorBeforeCG: nil
            )
        } else {
            draft = nil
            renderAll(force: true)
        }
    }

    private func instantNudgeActiveSeam(by delta: Double) {
        guard mode == .fullAlign, let seam = activeSeam() else { return }
        let clamped = AlignmentGeometry.clampOriginDelta(delta, seam: seam, displays: displays)
        guard abs(clamped) >= 1 else { return }
        applyDraftToSystem(
            AlignmentDraft(targetDisplayID: seam.targetDisplayID, axis: seam.axis, originDelta: clamped),
            warpCursor: false,
            cursorBeforeCG: nil
        )
    }

    private func applyDraftToSystem(
        _ pending: AlignmentDraft,
        warpCursor: Bool,
        cursorBeforeCG: CGPoint?
    ) {
        guard let target = displays.first(where: { $0.id == pending.targetDisplayID }) else {
            draft = nil
            return
        }

        let oldBounds = target.cgBounds
        var newOrigin = oldBounds.origin
        switch pending.axis {
        case .vertical:
            newOrigin.y += pending.originDelta
        case .horizontal:
            newOrigin.x += pending.originDelta
        }

        let cursorBefore = cursorBeforeCG ?? DisplayHardware.currentCursorCGPoint()
        let ok = DisplayHardware.applyOrigin(displayID: target.id, newOrigin: newOrigin)
        draft = nil

        if ok {
            reloadDisplays(captureInitialIfEmpty: false)
            if warpCursor, let warped = AlignmentGeometry.compensatedCursorCGPoint(
                cursorBeforeCG: cursorBefore,
                oldTargetBounds: oldBounds,
                newTargetOrigin: newOrigin
            ) {
                DisplayHardware.warpCursor(toCGPoint: warped)
            }
        }
        renderAll(force: true)
        syncMenuStates()
    }

    private func restoreInitialLayout() {
        activeDrag = nil
        draft = nil
        seamOverlay.hideDragReadout()
        guard !initialSnapshot.isEmpty else { return }
        _ = DisplayHardware.restoreOrigins(initialSnapshot)
        reloadDisplays(captureInitialIfEmpty: false)
        renderAll(force: true)
        syncMenuStates()
    }

    // MARK: - Rendering Pipeline

    private func reloadDisplays(captureInitialIfEmpty: Bool) {
        displays = DisplayHardware.snapshotDisplays()
        if captureInitialIfEmpty && initialSnapshot.isEmpty {
            initialSnapshot = displays
        }
        seams = AlignmentGeometry.detectSeams(displays: displays)
        if selectedSeamID == nil || !seams.contains(where: { $0.id == selectedSeamID }) {
            selectedSeamID = seams.first?.id
        }
    }

    private func activeSeam() -> DisplaySeam? {
        if let selectedSeamID, let found = seams.first(where: { $0.id == selectedSeamID }) {
            return found
        }
        return seams.first
    }

    private func hasChangesFromInitial() -> Bool {
        for initDisp in initialSnapshot where !initDisp.isMain {
            if let cur = displays.first(where: { $0.id == initDisp.id }) {
                if abs(cur.cgBounds.origin.x - initDisp.cgBounds.origin.x) > 0.5
                    || abs(cur.cgBounds.origin.y - initDisp.cgBounds.origin.y) > 0.5
                {
                    return true
                }
            }
        }
        return false
    }

    private func renderAll(force: Bool) {
        guard isOverlayVisible else { return }
        let mainH = DisplayHardware.mainDisplayHeight()

        let refPoint = currentGuideReferencePointCG()
        lastRenderedRefCG = refPoint
        renderGuidesOnly(referencePointCG: refPoint, emphasized: activeDrag != nil || draft != nil || hud.isHovered)

        if mode == .fullAlign && !seams.isEmpty {
            let specs = AlignmentGeometry.buildEdgeOverlays(displays: displays, draft: draft)
            seamOverlay.update(
                specs: specs,
                actualDisplays: displays,
                mainDisplayHeight: mainH,
                interactive: true,
                draggingSeamID: activeDrag?.seam.id
            )
        } else {
            seamOverlay.hideAll()
        }

        let mainScreenFrame = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame
            ?? NSScreen.main?.frame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let seam = activeSeam()
        let targetDisp = seam.flatMap { s in displays.first(where: { $0.id == s.targetDisplayID }) }
        let axis = seam?.axis ?? .vertical
        let currentCoord: Double
        let mmPerPt: Double
        let allowedRange: ClosedRange<Double>

        if let seam, let targetDisp {
            currentCoord = (axis == .vertical) ? targetDisp.cgBounds.origin.y : targetDisp.cgBounds.origin.x
            mmPerPt = (axis == .vertical) ? targetDisp.mmPerPointY : targetDisp.mmPerPointX
            allowedRange = AlignmentGeometry.allowedTargetOriginRange(seam: seam, displays: displays) ?? (-2000...2000)
        } else {
            currentCoord = 0
            mmPerPt = 0.236
            allowedRange = -1000...1000
        }
        let previewCoord = currentCoord + (draft?.originDelta ?? 0)

        hud.update(
            state: ControlHudController.ViewState(
                targetName: targetDisp?.name ?? L10n.noSecondaryName,
                axis: axis,
                currentCoordinate: currentCoord,
                previewCoordinate: previewCoord,
                allowedRange: allowedRange,
                mmPerPoint: mmPerPt,
                canRestore: hasChangesFromInitial(),
                hasSecondaryDisplay: targetDisp != nil,
                seamCount: seams.count,
                mode: mode,
                style: style
            ),
            mainScreenFrame: mainScreenFrame
        )
        if force && !hud.isVisible {
            hud.show()
        }
    }

    private func renderGuidesOnly(referencePointCG: CGPoint, emphasized: Bool) {
        let hasVerticalSeam = seams.contains(where: { $0.axis == .vertical })
        let hasHorizontalSeam = seams.contains(where: { $0.axis == .horizontal })

        let showHorizontal = hasVerticalSeam || !hasHorizontalSeam || style.forcesCrosshair
        let showVertical = hasHorizontalSeam || style.forcesCrosshair

        let projections = AlignmentGeometry.projectGuides(
            referencePointCG: referencePointCG,
            displays: displays,
            draft: draft,
            showHorizontal: showHorizontal,
            showVertical: showVertical
        )

        guideOverlay.update(
            projections: projections,
            actualDisplays: displays,
            mainDisplayHeight: DisplayHardware.mainDisplayHeight(),
            style: style,
            emphasized: emphasized
        )
    }

    private func syncMenuStates() {
        toggleMenuItem?.title = isOverlayVisible ? L10n.menuHideOverlay : L10n.menuShowOverlay
        modeMenuItem?.title = (mode == .fullAlign) ? L10n.menuSwitchToGuideOnly : L10n.menuSwitchToAlign
        for (s, item) in styleMenuItems {
            item.state = (s == style) ? .on : .off
        }
        restoreMenuItem?.isEnabled = hasChangesFromInitial() || draft != nil
    }

    // MARK: - Menu Actions

    @objc private func menuToggleOverlay() {
        if isOverlayVisible { hideOverlay() } else { showOverlay() }
    }

    @objc private func menuToggleMode() {
        if !isOverlayVisible { showOverlay() }
        selectMode(mode == .fullAlign ? .guideOnly : .fullAlign)
    }

    @objc private func menuSelectStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let chosen = GuideStyle(rawValue: raw) else { return }
        style = chosen
        if !isOverlayVisible { showOverlay() }
        syncMenuStates()
        renderAll(force: true)
    }

    @objc private func menuRestoreInitial() {
        restoreInitialLayout()
    }

    @objc private func menuOpenDisplaySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: - Non-Interactive Verification

    private func runSelfVerificationAndQuit() {
        let cursor = DisplayHardware.currentCursorCGPoint()
        let projections = AlignmentGeometry.projectGuides(
            referencePointCG: cursor,
            displays: displays,
            draft: nil,
            showHorizontal: true,
            showVertical: false
        )
        let specs = AlignmentGeometry.buildEdgeOverlays(displays: displays, draft: nil)

        guideOverlay.update(
            projections: projections,
            actualDisplays: displays,
            mainDisplayHeight: DisplayHardware.mainDisplayHeight(),
            style: style,
            emphasized: false
        )
        seamOverlay.update(
            specs: specs,
            actualDisplays: displays,
            mainDisplayHeight: DisplayHardware.mainDisplayHeight(),
            interactive: false,
            draggingSeamID: nil
        )
        guideOverlay.hideAll()
        seamOverlay.hideAll()

        let summary = "verified-ok displays=\(displays.count) seams=\(seams.count) projections=\(projections.count)\n"
        if let path = verifyResultPath {
            let url = URL(fileURLWithPath: path)
            let dir = url.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let tmp = dir.appendingPathComponent(".verify-\(UUID().uuidString).tmp")
            try? summary.data(using: .utf8)?.write(to: tmp, options: .atomic)
            _ = try? FileManager.default.replaceItemAt(url, withItemAt: tmp)
        }
        DispatchQueue.main.async {
            NSApp.terminate(nil)
        }
    }
}
