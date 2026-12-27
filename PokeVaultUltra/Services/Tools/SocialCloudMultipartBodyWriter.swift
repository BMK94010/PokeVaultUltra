import Foundation

/// Écrit un corps `multipart/form-data` à un seul fichier dans un fichier temporaire,
/// en streamant la source par blocs hors du MainActor (mémoire bornée, UI non bloquée).
enum SocialCloudMultipartBodyWriter {
    static let chunkSize = 1 << 20

    static func writeBody(
        sourceFile: URL,
        fieldName: String,
        fileName: String,
        mimeType: String,
        boundary: String
    ) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            try Self.writeBodySync(sourceFile: sourceFile, fieldName: fieldName, fileName: fileName,
                              mimeType: mimeType, boundary: boundary)
        }.value
    }

    static func writeBodySync(
        sourceFile: URL,
        fieldName: String,
        fileName: String,
        mimeType: String,
        boundary: String
    ) throws -> URL {
        let fm = FileManager.default
        let outURL = fm.temporaryDirectory.appendingPathComponent("kards-upload-\(UUID().uuidString).multipart")
        guard fm.createFile(atPath: outURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: outURL.path])
        }
        do {
            let input = try FileHandle(forReadingFrom: sourceFile)
            defer { try? input.close() }
            let output = try FileHandle(forWritingTo: outURL)
            defer { try? output.close() }

            let header = "--\(boundary)\r\n"
                + "Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(fileName)\"\r\n"
                + "Content-Type: \(mimeType)\r\n\r\n"
            try output.write(contentsOf: Data(header.utf8))
            while try autoreleasepool(invoking: {
                guard let chunk = try input.read(upToCount: Self.chunkSize), !chunk.isEmpty else { return false }
                try output.write(contentsOf: chunk)
                return true
            }) {}
            try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
        } catch {
            try? fm.removeItem(at: outURL)
            throw error
        }
        return outURL
    }
}
