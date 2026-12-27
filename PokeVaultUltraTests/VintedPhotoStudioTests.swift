import XCTest
@testable import PokeVaultUltra

final class VintedPhotoStudioTests: XCTestCase {
    private func image(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }

    func testFlowAsksFrontThenBackThenCard() {
        var flow = VintedPhotoPairFlow()
        XCTAssertEqual(flow.nextSide, .front)
        let front = image(.red)
        flow.add(front)
        XCTAssertEqual(flow.nextSide, .back)
        XCTAssertFalse(flow.isComplete)
        let back = image(.blue)
        flow.add(back)
        XCTAssertNil(flow.nextSide)
        XCTAssertTrue(flow.isComplete)
        XCTAssertTrue(flow.front === front)
        XCTAssertTrue(flow.back === back)
    }

    func testThirdPhotoIsIgnoredAndRetakeAsksThatSideAgain() {
        var flow = VintedPhotoPairFlow()
        let front = image(.red)
        flow.add(front)
        flow.add(image(.blue))
        flow.add(image(.green))
        XCTAssertTrue(flow.front === front)
        flow.retake(.front)
        XCTAssertEqual(flow.nextSide, .front)
        XCTAssertNotNil(flow.back)
        flow.reset()
        XCTAssertNil(flow.front)
        XCTAssertNil(flow.back)
    }

    func testPhotoPresetIsNoLongerOfferedInTheVideoRecorder() {
        XCTAssertFalse(ProCameraPreset.recorderPresets.contains(.photoVintedHD))
        XCTAssertEqual(ProCameraPreset.recorderPresets, [.tiktok1Booster, .liveOBSUSB])
    }

    func testPhotoStudioIsFoundByFrontAndBackWords() {
        XCTAssertTrue(KardsFeatureCatalog.search("recto").contains { $0.destination == .photoStudio })
        XCTAssertTrue(KardsFeatureCatalog.search("photo vinted").contains { $0.destination == .photoStudio })
    }
}
