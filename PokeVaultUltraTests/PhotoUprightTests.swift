import UIKit
import XCTest
@testable import PokeVaultUltra

final class PhotoUprightTests: XCTestCase {
    func testGalleryIndexKeepsFrontFirstAndDoesNotOverwriteUnreadableData() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let id = UUID()
        let front = VaultGalleryPhoto(id: UUID(), filename: "front.jpg", capturedAt: .distantPast,
                                      linkedStockItemId: id, linkedCardName: nil, note: "Devant")
        let back = VaultGalleryPhoto(id: UUID(), filename: "back.jpg", capturedAt: .distantFuture,
                                     linkedStockItemId: id, linkedCardName: nil, note: "Dos")
        try JSONEncoder().encode([back, front]).write(to: url)
        let gallery = VaultPhotoGalleryStore(indexURL: url)
        XCTAssertEqual(gallery.photos(for: id), [front, back])
        gallery.unlink(photoId: back.id)
        XCTAssertEqual(VaultPhotoGalleryStore(indexURL: url).photos(for: id), [front])
        let invalid = Data("invalid".utf8)
        try invalid.write(to: url)
        gallery.load()
        XCTAssertFalse(gallery.delete(photoId: front.id))
        XCTAssertEqual(try Data(contentsOf: url), invalid)
    }

    func testNewGalleryCanWrite() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(VaultPhotoGalleryStore(indexURL: url).delete(photoId: UUID()))
        XCTAssertEqual(try JSONDecoder().decode([VaultGalleryPhoto].self, from: Data(contentsOf: url)), [])
    }

    private func landscape(_ width: Int, _ height: Int) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
            UIColor.red.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return image.cgImage!
    }

    func testImportCapsPreviewAndRejectsInvalidData() async throws {
        let image = UIImage(cgImage: landscape(2048, 1024))
        let data = try XCTUnwrap(image.pngData())
        let preview = await ImageCacheManager.importPhoto(data, maxDimension: 900)
        XCTAssertEqual(preview?.cgImage?.width, 900)
        XCTAssertEqual(preview?.cgImage?.height, 450)
        let invalid = await ImageCacheManager.importPhoto(Data())
        XCTAssertNil(invalid)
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
