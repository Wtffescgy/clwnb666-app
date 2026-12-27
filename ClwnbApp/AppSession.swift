import Foundation
import Combine

final class AppSession: ObservableObject {
    static let shared = AppSession()

    @Published private(set) var signedIn = false
    @Published private(set) var email = ""
    @Published private(set) var role = ""
    @Published private(set) var accessToken = ""
    @Published private(set) var userId = ""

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
        userId = Self.jwtSubject(token) ?? ""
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
        userId = ""
    }

    private static func jwtSubject(_ token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count > 1 else { return nil }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload += "=" }
        guard let data = Data(base64Encoded: payload),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return obj["sub"] as? String
    }
}
