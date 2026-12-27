import UIKit
import XCTest
@testable import PokeVaultUltra

final class PhotoUprightTests: XCTestCase {
    private func landscape(_ width: Int, _ height: Int) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return image.cgImage!
    }

    func testCameraPhotoIsRedrawnPortraitAndCapped() {
        let photo = UIImage(cgImage: landscape(4032, 3024), scale: 1, orientation: .right)
        let upright = photo.kardsUpright(maxDimension: 1600)
        XCTAssertEqual(upright.imageOrientation, .up)
        XCTAssertEqual(upright.cgImage?.width, 1200)
        XCTAssertEqual(upright.cgImage?.height, 1600)
    }

    func testSmallUprightPhotoIsUntouched() {
        let photo = UIImage(cgImage: landscape(600, 800))
        XCTAssertTrue(photo.kardsUpright(maxDimension: 1600) === photo)
    }

    func testCardCropAfterUprightStaysPortrait() {
        let photo = UIImage(cgImage: landscape(4032, 3024), scale: 1, orientation: .right)
        let cropped = QoLImageProcessor.cropToCard63x88(photo.kardsUpright(maxDimension: 1600))
        XCTAssertLessThan(cropped.size.width, cropped.size.height)
    }
}
