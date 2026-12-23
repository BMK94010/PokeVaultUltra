import XCTest
@testable import PokeVaultUltra

final class DevinAndPokePokaSyncTests: XCTestCase {
    func testNormalizeAPISessionIDHandlesAllFormats() {
        XCTAssertEqual(
            DevinCardExpertNetworking.normalizeAPISessionID("25610b21d9ea4d419ac7de813e0edb41"),
            "devin-25610b21d9ea4d419ac7de813e0edb41"
        )
        XCTAssertEqual(
            DevinCardExpertNetworking.normalizeAPISessionID("devin-25610b21d9ea4d419ac7de813e0edb41"),
            "devin-25610b21d9ea4d419ac7de813e0edb41"
        )
        XCTAssertEqual(
            DevinCardExpertNetworking.normalizeAPISessionID("https://app.devin.ai/sessions/25610b21d9ea4d419ac7de813e0edb41?foo=1"),
            "devin-25610b21d9ea4d419ac7de813e0edb41"
        )
        XCTAssertEqual(
            DevinCardExpertNetworking.normalizeAPISessionID("bot-abc123"),
            "bot-abc123"
        )
    }

    func testParseAttachmentURLSupportsStringAndJSONObjectFormats() {
        let jsonString = Data("\"https://app.devin.ai/attachments/abc/card.jpg\"".utf8)
        XCTAssertEqual(
            DevinCardExpertNetworking.parseAttachmentURL(from: jsonString),
            "https://app.devin.ai/attachments/abc/card.jpg"
        )

        let jsonObject = Data("{\"url\":\"https://app.devin.ai/attachments/xyz/card.jpg\"}".utf8)
        XCTAssertEqual(
            DevinCardExpertNetworking.parseAttachmentURL(from: jsonObject),
            "https://app.devin.ai/attachments/xyz/card.jpg"
        )

        let jsonAttachmentKey = Data("{\"attachment_url\":\"https://app.devin.ai/attachments/999/card.jpg\"}".utf8)
        XCTAssertEqual(
            DevinCardExpertNetworking.parseAttachmentURL(from: jsonAttachmentKey),
            "https://app.devin.ai/attachments/999/card.jpg"
        )
    }

    func testBuildMultipartJPEGContainsExpectedHeadersAndBytes() {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let body = DevinCardExpertNetworking.buildMultipartJPEG(jpegData: jpeg, boundary: "B123")
        let str = String(decoding: body, as: UTF8.self)
        XCTAssertTrue(str.contains("--B123\r\n"))
        XCTAssertTrue(str.contains("name=\"file\"; filename=\"card.jpg\""))
        XCTAssertTrue(str.contains("Content-Type: image/jpeg"))
        XCTAssertTrue(str.contains("--B123--\r\n"))
    }

    @MainActor
    func testLinkedGoogleAccountIsMattheoCaulier() {
        XCTAssertEqual(PokePokaCloudSyncClient.linkedGoogleEmail, "mattheocaulier@gmail.com")
    }
}
