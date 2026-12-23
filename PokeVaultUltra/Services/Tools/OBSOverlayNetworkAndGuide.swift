import Foundation

extension OBSLocalHTTPServer {
    static func deviceWiFiIPAddress() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" || name == "en1" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        socklen_t(0),
                        NI_NUMERICHOST
                    )
                    address = String(cString: hostname)
                    break
                }
            }
        }
        return address
    }

    static func obsSetupPromptText(overlayURL: String) -> String {
        """
        PROMPT / CONFIG OBS STUDIO VERTICAL 9:16 ↔ KARDS (0 €)

        1. PROFIL OBS VERTICAL TIKTOK (9:16) :
           - Paramètres → Vidéo :
             • Résolution de base (canevas) : 1080x1920
             • Résolution de sortie (mise à l'échelle) : 1080x1920
             • Valeurs courantes de FPS : 60 (ou 30)
           - Paramètres → Sortie :
             • Encodeur : NVENC H.264 (ou x264) · Débit vidéo : 6000 Kbps · Audio : 160 Kbps

        2. LIEN DIRECT KARDS → OBS STUDIO (WI-FI LOCAL) :
           - Vérifie que ton iPhone et ton PC sont sur le même Wi-Fi.
           - Dans KARDS → Outils → Vidéo Cotes & Pont OBS → Active « Serveur OBS Wi-Fi ».
           - Dans OBS Studio → Sources → + → Navigateur (Browser Source) :
             • Nom : PokéVault HUD Cotes
             • URL : \(overlayURL)
             • Largeur : 1080 | Hauteur : 1920
             • CSS personnalisé : body { background-color: rgba(0, 0, 0, 0); margin: 0px auto; overflow: hidden; }
             • Cocher « Actualiser le navigateur lorsque la scène devient active »

        3. CAMÉRA IPHONE EN VERTICAL :
           - Ajoute ta caméra PC ou ton iPhone (Camo / EpocCam / Iriun / câble USB) en dessous de la source « PokéVault HUD Cotes ».
           - Dès que tu renseignes le prix du booster et ajoutes un hit dans KARDS, le petit encart en haut à droite sur OBS se met à jour en direct (Prix départ · Cotes · Bilan RENTABLE / EN COURS).
        """
    }
}
