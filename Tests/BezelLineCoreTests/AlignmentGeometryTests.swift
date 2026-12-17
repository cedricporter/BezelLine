import CoreGraphics
import XCTest
@testable import BezelLineCore

final class AlignmentGeometryTests: XCTestCase {
    /// Asymmetric dual-display fixture: 2560x1440 landscape main + 1440x2560 portrait secondary on the left.
    private var sampleDisplays: [DisplaySnapshot] {
        [
            DisplaySnapshot(
                id: 2,
                name: "Main Landscape",
                isMain: true,
                cgBounds: CGRect(x: 0, y: 0, width: 2560, height: 1440),
                physicalSizeMm: CGSize(width: 599.3, height: 340.2)
            ),
            DisplaySnapshot(
                id: 3,
                name: "Left Portrait",
                isMain: false,
                cgBounds: CGRect(x: -1440, y: -559, width: 1440, height: 2560),
                physicalSizeMm: CGSize(width: 340.2, height: 599.3)
            )
        ]
    }

    func testCGRectToCocoaMatchesPortraitSecondaryScreen() {
        let secondary = sampleDisplays[1]
        let cocoa = AlignmentGeometry.cgRectToCocoa(secondary.cgBounds, mainDisplayHeight: 1440)
        XCTAssertEqual(cocoa.origin.x, -1440, accuracy: 0.001)
        XCTAssertEqual(cocoa.origin.y, -561, accuracy: 0.001)
        XCTAssertEqual(cocoa.width, 1440, accuracy: 0.001)
        XCTAssertEqual(cocoa.height, 2560, accuracy: 0.001)
    }

    func testDetectVerticalSeamBetweenLandscapeMainAndLeftPortraitSecondary() {
        let seams = AlignmentGeometry.detectSeams(displays: sampleDisplays)
        XCTAssertEqual(seams.count, 1)
        let seam = seams[0]
        XCTAssertEqual(seam.anchorDisplayID, 2)
        XCTAssertEqual(seam.targetDisplayID, 3)
        XCTAssertEqual(seam.anchorEdge, .left)
        XCTAssertEqual(seam.targetEdge, .right)
        XCTAssertEqual(seam.axis, .vertical)
        XCTAssertEqual(seam.overlapStart, 0, accuracy: 0.001)
        XCTAssertEqual(seam.overlapEnd, 1440, accuracy: 0.001)
        XCTAssertEqual(seam.seamCoordinate, 0, accuracy: 0.001)
    }

    func testEdgeOverlaysSplitPortraitSecondaryIntoThreeSegments() {
        let overlays = AlignmentGeometry.buildEdgeOverlays(displays: sampleDisplays, draft: nil)
        XCTAssertEqual(overlays.count, 2)

        let targetSpec = try! XCTUnwrap(overlays.first { $0.displayID == 3 })
        XCTAssertEqual(targetSpec.edge, .right)
        XCTAssertTrue(targetSpec.isTargetSide)
        XCTAssertEqual(targetSpec.segments.count, 3)
        XCTAssertFalse(targetSpec.segments[0].isCrossable)
        XCTAssertEqual(targetSpec.segments[0].startLocal, 0, accuracy: 0.001)
        XCTAssertEqual(targetSpec.segments[0].endLocal, 559, accuracy: 0.001)
        XCTAssertTrue(targetSpec.segments[1].isCrossable)
        XCTAssertEqual(targetSpec.segments[1].startLocal, 559, accuracy: 0.001)
        XCTAssertEqual(targetSpec.segments[1].endLocal, 1999, accuracy: 0.001)
        XCTAssertFalse(targetSpec.segments[2].isCrossable)
        XCTAssertEqual(targetSpec.segments[2].startLocal, 1999, accuracy: 0.001)
        XCTAssertEqual(targetSpec.segments[2].endLocal, 2560, accuracy: 0.001)
    }

    func testDragTargetSideUpMovesTargetGuideUpWhileAnchorStaysPinned() {
        let displays = sampleDisplays
        let startCG = CGPoint(x: -5, y: 700)
        let currentCG = CGPoint(x: -5, y: 660)
        let originDelta = AlignmentGeometry.originDeltaForSeamDrag(
            dragDeltaCG: currentCG.y - startCG.y,
            draggedIsTargetSide: true
        )
        XCTAssertEqual(originDelta, 40, accuracy: 0.001)

        let draft = AlignmentDraft(targetDisplayID: 3, axis: .vertical, originDelta: originDelta)
        let ref = AlignmentGeometry.dragGuideReferencePointCG(
            dragStartCG: startCG,
            currentCursorCG: currentCG,
            axis: .vertical,
            draggedIsTargetSide: true
        )
        let guides = AlignmentGeometry.projectGuides(
            referencePointCG: ref,
            displays: displays,
            draft: draft,
            showHorizontal: true,
            showVertical: false
        )

        let mainGuide = try! XCTUnwrap(guides.first { $0.displayID == 2 })
        let targetGuide = try! XCTUnwrap(guides.first { $0.displayID == 3 })
        XCTAssertEqual(mainGuide.horizontalLocalY ?? -1, 700, accuracy: 0.001)
        XCTAssertEqual(targetGuide.horizontalLocalY ?? -1, 1219, accuracy: 0.001)

        let newOrigin = CGPoint(x: -1440, y: -559 + originDelta)
        let warped = try! XCTUnwrap(AlignmentGeometry.compensatedCursorCGPoint(
            cursorBeforeCG: currentCG,
            oldTargetBounds: displays[1].cgBounds,
            newTargetOrigin: newOrigin
        ))
        XCTAssertEqual(warped.y, 700, accuracy: 0.001)
        XCTAssertEqual(warped.y - newOrigin.y, 1219, accuracy: 0.001)
    }

    func testDragAnchorSideDownProducesSameOriginDeltaWhileTargetStaysPinned() {
        let displays = sampleDisplays
        let startCG = CGPoint(x: 5, y: 700)
        let currentCG = CGPoint(x: 5, y: 740)
        let originDelta = AlignmentGeometry.originDeltaForSeamDrag(
            dragDeltaCG: currentCG.y - startCG.y,
            draggedIsTargetSide: false
        )
        XCTAssertEqual(originDelta, 40, accuracy: 0.001)

        let draft = AlignmentDraft(targetDisplayID: 3, axis: .vertical, originDelta: originDelta)
        let ref = AlignmentGeometry.dragGuideReferencePointCG(
            dragStartCG: startCG,
            currentCursorCG: currentCG,
            axis: .vertical,
            draggedIsTargetSide: false
        )
        let guides = AlignmentGeometry.projectGuides(
            referencePointCG: ref,
            displays: displays,
            draft: draft,
            showHorizontal: true,
            showVertical: false
        )

        let mainGuide = try! XCTUnwrap(guides.first { $0.displayID == 2 })
        let targetGuide = try! XCTUnwrap(guides.first { $0.displayID == 3 })
        XCTAssertEqual(mainGuide.horizontalLocalY ?? -1, 740, accuracy: 0.001)
        XCTAssertEqual(targetGuide.horizontalLocalY ?? -1, 1259, accuracy: 0.001)

        let warped = AlignmentGeometry.compensatedCursorCGPoint(
            cursorBeforeCG: currentCG,
            oldTargetBounds: displays[1].cgBounds,
            newTargetOrigin: CGPoint(x: -1440, y: -519)
        )
        XCTAssertNil(warped)
    }

    func testClampOriginDeltaPreventsDetachingDisplays() {
        let displays = sampleDisplays
        let seam = AlignmentGeometry.detectSeams(displays: displays)[0]
        let clampedHigh = AlignmentGeometry.clampOriginDelta(5000, seam: seam, displays: displays)
        XCTAssertEqual(-559 + clampedHigh, 1408, accuracy: 0.001)

        let clampedLow = AlignmentGeometry.clampOriginDelta(-5000, seam: seam, displays: displays)
        XCTAssertEqual(-559 + clampedLow, -2528, accuracy: 0.001)
    }

    func testHorizontalSeamTopBottomSetup() {
        let stacked = [
            DisplaySnapshot(
                id: 1,
                name: "Main Bottom",
                isMain: true,
                cgBounds: CGRect(x: 0, y: 0, width: 2560, height: 1440),
                physicalSizeMm: CGSize(width: 600, height: 340)
            ),
            DisplaySnapshot(
                id: 2,
                name: "Top Monitor",
                isMain: false,
                cgBounds: CGRect(x: 300, y: -1080, width: 1920, height: 1080),
                physicalSizeMm: CGSize(width: 480, height: 270)
            )
        ]
        let seams = AlignmentGeometry.detectSeams(displays: stacked)
        XCTAssertEqual(seams.count, 1)
        XCTAssertEqual(seams[0].axis, .horizontal)
        XCTAssertEqual(seams[0].anchorEdge, .top)
        XCTAssertEqual(seams[0].targetEdge, .bottom)
        XCTAssertEqual(seams[0].overlapStart, 300, accuracy: 0.001)
        XCTAssertEqual(seams[0].overlapEnd, 2220, accuracy: 0.001)
    }

    func testThreeDisplaySetupDetectsTwoIndependentSeams() {
        let triple = [
            DisplaySnapshot(
                id: 1,
                name: "Center Main",
                isMain: true,
                cgBounds: CGRect(x: 0, y: 0, width: 2560, height: 1440),
                physicalSizeMm: CGSize(width: 600, height: 340)
            ),
            DisplaySnapshot(
                id: 2,
                name: "Left Portrait",
                isMain: false,
                cgBounds: CGRect(x: -1440, y: -400, width: 1440, height: 2560),
                physicalSizeMm: CGSize(width: 340, height: 600)
            ),
            DisplaySnapshot(
                id: 3,
                name: "Right Laptop",
                isMain: false,
                cgBounds: CGRect(x: 2560, y: 450, width: 1512, height: 982),
                physicalSizeMm: CGSize(width: 302, height: 196)
            )
        ]
        let seams = AlignmentGeometry.detectSeams(displays: triple)
        XCTAssertEqual(seams.count, 2)
        XCTAssertTrue(seams.allSatisfy { $0.anchorDisplayID == 1 && $0.axis == .vertical })
    }

    func testSeamMidpointAndAllowedTargetRange() {
        let displays = sampleDisplays
        let seam = AlignmentGeometry.detectSeams(displays: displays)[0]
        let mid = AlignmentGeometry.seamMidpointCG(seam)
        XCTAssertEqual(mid.x, 0, accuracy: 0.001)
        XCTAssertEqual(mid.y, 720, accuracy: 0.001)

        let range = try! XCTUnwrap(AlignmentGeometry.allowedTargetOriginRange(seam: seam, displays: displays))
        XCTAssertEqual(range.lowerBound, -2528, accuracy: 0.001)
        XCTAssertEqual(range.upperBound, 1408, accuracy: 0.001)
    }
}
