import Foundation
import Combine

final class AppSession: ObservableObject {
    static let shared = AppSession()

    @Published private(set) var signedIn = false
    @Published private(set) var email = ""
    @Published private(set) var role = ""
    @Published private(set) var accessToken = ""

    private var lastRaw: String?

    private init() {}

    func update(raw: String?) {
        let raw = raw ?? ""
        if raw == lastRaw { return }
        lastRaw = raw

        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = obj["access_token"] as? String,
              !token.isEmpty
        else {
            setSignedOut()
            return
        }
        if let keep = obj["keep_until"] as? Double, keep <= Date().timeIntervalSince1970 * 1000.0 {
            setSignedOut()
            return
        }
        accessToken = token
        email = obj["email"] as? String ?? ""
        role = obj["role"] as? String ?? ""
        signedIn = true
    }

    func clear() {
        lastRaw = nil
        setSignedOut()
    }

    private func setSignedOut() {
        signedIn = false
        email = ""
        role = ""
        accessToken = ""
    }
}
