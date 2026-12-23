import Foundation
import Network

extension OBSLocalHTTPServer {
    nonisolated func pushLiveCameraJPEG(_ jpegData: Data) {
        mjpegLock.lock()
        let snapshot = mjpegClients
        mjpegLock.unlock()
        guard !snapshot.isEmpty else { return }

        let header = "--pokevaultframe\r\nContent-Type: image/jpeg\r\nContent-Length: \(jpegData.count)\r\n\r\n"
        var chunk = Data(header.utf8)
        chunk.append(jpegData)
        chunk.append(Data("\r\n".utf8))

        for (id, conn) in snapshot {
            mjpegLock.lock()
            let busy = mjpegBusyClients.contains(id)
            if !busy { mjpegBusyClients.insert(id) }
            mjpegLock.unlock()
            if busy { continue }

            conn.send(content: chunk, completion: .contentProcessed { [weak self] err in
                guard let self else { return }
                self.mjpegLock.lock()
                self.mjpegBusyClients.remove(id)
                if err != nil {
                    self.mjpegClients.removeValue(forKey: id)
                }
                self.mjpegLock.unlock()
                if err != nil {
                    conn.cancel()
                }
            })
        }
    }

    nonisolated func handle(connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }
            let reqStr = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let firstLine = reqStr.components(separatedBy: "\r\n").first ?? ""
            let path = firstLine.components(separatedBy: " ").dropFirst().first ?? "/overlay"

            let responseData: Data
            if path.hasPrefix("/stream.mjpg") {
                let header = [
                    "HTTP/1.1 200 OK",
                    "Content-Type: multipart/x-mixed-replace; boundary=pokevaultframe",
                    "Cache-Control: no-cache, no-store, must-revalidate",
                    "Pragma: no-cache",
                    "Access-Control-Allow-Origin: *",
                    "Connection: keep-alive",
                    "",
                    ""
                ].joined(separator: "\r\n")
                let clientId = ObjectIdentifier(connection)
                connection.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] err in
                    guard let self else { return }
                    if err != nil {
                        connection.cancel()
                        return
                    }
                    self.mjpegLock.lock()
                    self.mjpegClients[clientId] = connection
                    self.mjpegLock.unlock()
                })
                return
            } else if path.hasPrefix("/camera") {
                responseData = Self.httpResponse(
                    contentType: "text/html; charset=utf-8",
                    body: Data(Self.liveCameraOBSHTML().utf8)
                )
            } else if path.hasPrefix("/api/state") {
                responseData = Self.httpResponse(
                    contentType: "application/json; charset=utf-8",
                    body: self.latestJSONPayload
                )
            } else if path.hasPrefix("/tiktok") {
                responseData = Self.httpResponse(
                    contentType: "text/html; charset=utf-8",
                    body: Data(Self.verticalOBSOverlayHTML(tiktokMode: true).utf8)
                )
            } else {
                responseData = Self.httpResponse(
                    contentType: "text/html; charset=utf-8",
                    body: Data(Self.verticalOBSOverlayHTML(tiktokMode: false).utf8)
                )
            }

            connection.send(content: responseData, completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    nonisolated static func httpResponse(contentType: String, body: Data) -> Data {
        let headers = [
            "HTTP/1.1 200 OK",
            "Content-Type: \(contentType)",
            "Content-Length: \(body.count)",
            "Access-Control-Allow-Origin: *",
            "Cache-Control: no-cache, no-store",
            "Connection: close",
            "",
            ""
        ].joined(separator: "\r\n")
        var data = Data(headers.utf8)
        data.append(body)
        return data
    }
}
