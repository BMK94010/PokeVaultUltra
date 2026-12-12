import Foundation
import Observation

@Observable
@MainActor
final class PrivacyManager {
    var isBlurred: Bool = false
    var shakeToToggleEnabled: Bool = true

    func toggleBlur() {
        isBlurred.toggle()
        Haptics.selection()
    }
}
