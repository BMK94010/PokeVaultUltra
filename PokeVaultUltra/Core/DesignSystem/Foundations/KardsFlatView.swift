import SwiftUI

extension View {
    /// Erases the view's type. The Swift runtime decodes a nested view type recursively on the main thread
    /// (1 MB stack on device): a screen nested too deep crashes when it opens. Cutting the type here keeps
    /// each piece shallow. Place it before `.transition`, which must stay on the outer view.
    func kardsFlat(_ label: String = #fileID, line: Int = #line) -> AnyView {
        #if DEBUG
        KardsFlatViewLog.record(Self.self, label: "\(label):\(line)")
        #endif
        return AnyView(self)
    }
}

#if DEBUG
/// Logs once the nesting depth of each erased piece, to check that none is close to the crash depth.
enum KardsFlatViewLog {
    private static var seen = Set<String>()

    static func depth(of type: Any.Type) -> Int {
        var depth = 0
        var deepest = 0
        for character in _typeName(type, qualified: false) {
            if character == "<" || character == "(" {
                depth += 1
                deepest = max(deepest, depth)
            } else if character == ">" || character == ")" {
                depth -= 1
            }
        }
        return deepest
    }

    static func record(_ type: Any.Type, label: String) {
        guard Thread.isMainThread, seen.insert(label).inserted else { return }
        print("KARDSFLAT \(label) depth=\(depth(of: type))")
    }
}
#endif
