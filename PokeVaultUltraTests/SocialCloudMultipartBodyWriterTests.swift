import XCTest
@testable import PokeVaultUltra

final class SocialCloudMultipartBodyWriterTests: XCTestCase {
    func testBodyMatchesLegacyInMemoryMultipart() async throws {
        let source = FileManager.default.temporaryDirectory.appendingPathComponent("kards-src-\(UUID().uuidString).mp4")
        var payload = Data(count: SocialCloudMultipartBodyWriter.chunkSize * 2 + 123)
        for i in payload.indices { payload[i] = UInt8(truncatingIfNeeded: i &* 31) }
        try payload.write(to: source)
        defer { try? FileManager.default.removeItem(at: source) }

        let boundary = "Boundary-TEST"
        let bodyURL = try await SocialCloudMultipartBodyWriter.writeBody(
            sourceFile: source, fieldName: "file", fileName: "clip.mp4", mimeType: "video/mp4", boundary: boundary)
        defer { try? FileManager.default.removeItem(at: bodyURL) }

        var expected = Data()
        expected.append(Data("--\(boundary)\r\n".utf8))
        expected.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"clip.mp4\"\r\n".utf8))
        expected.append(Data("Content-Type: video/mp4\r\n\r\n".utf8))
        expected.append(payload)
        expected.append(Data("\r\n--\(boundary)--\r\n".utf8))

        XCTAssertEqual(try Data(contentsOf: bodyURL), expected)
    }

    func testMissingSourceThrowsAndLeavesNoTempFile() async {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("kards-missing-\(UUID().uuidString).mp4")
        let before = (try? FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory())) ?? []
        do {
            _ = try await SocialCloudMultipartBodyWriter.writeBody(
                sourceFile: missing, fieldName: "file", fileName: "x.mp4", mimeType: "video/mp4", boundary: "B")
            XCTFail("Une source absente doit lever une erreur")
        } catch {}
        let after = (try? FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory())) ?? []
        XCTAssertEqual(Set(after.filter { $0.hasPrefix("kards-upload-") }), Set(before.filter { $0.hasPrefix("kards-upload-") }))
    }
}
