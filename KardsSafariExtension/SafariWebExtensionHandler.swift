import SafariServices
import Foundation

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    private let appGroupId = "group.com.pokevault.ultra"

    private var bridgeDir: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupId)?
            .appendingPathComponent("KardsBridge", isDirectory: true)
    }

    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        let action = message?["action"] as? String ?? ""

        var responsePayload: Any = ["ok": true]
        if action == "fetchOutgoing",
           let url = bridgeDir?.appendingPathComponent("kards_bridge_outgoing.json"),
           let data = try? Data(contentsOf: url),
           let json = try? JSONSerialization.jsonObject(with: data) {
            responsePayload = json
        } else if action == "incomingEvent",
                  let event = message?["event"] as? [String: Any],
                  let dir = bridgeDir {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let incomingURL = dir.appendingPathComponent("kards_bridge_incoming.json")
            var list = ((try? Data(contentsOf: incomingURL))
                .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] }) ?? []
            list.append(event)
            if let out = try? JSONSerialization.data(withJSONObject: list) {
                try? out.write(to: incomingURL, options: .atomic)
            }
        }

        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: responsePayload]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}
