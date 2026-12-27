import Foundation
import Combine

final class AppSession: ObservableObject {
    static let shared = AppSession()

    @Published private(set) var signedIn = false
    @Published private(set) var email = ""
    @Published private(set) var role = ""
    @Published private(set) var accessToken = ""
    @Published private(set) var userId = ""
    private(set) var rawSession = ""

    private var refreshToken = ""
    private var expiresAt: Double = 0
    private var keepUntil: Double = 0
    private var lastRaw: String?
    private let storeKey = "clw_native_session_v1"
    private var refreshing = false
    private var refreshWaiters: [(Bool) -> Void] = []

    private init() {
        if let raw = UserDefaults.standard.string(forKey: storeKey) {
            update(raw: raw)
        }
    }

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
        let now = Date().timeIntervalSince1970 * 1000
        let keep = (obj["keep_until"] as? Double) ?? 0
        if keep > 0 && keep <= now {
            clear()
            return
        }
        accessToken = token
        refreshToken = obj["refresh_token"] as? String ?? ""
        expiresAt = (obj["expires_at"] as? Double) ?? 0
        keepUntil = keep
        email = obj["email"] as? String ?? ""
        role = obj["role"] as? String ?? ""
        userId = Self.jwtSubject(token) ?? ""
        rawSession = raw
        signedIn = true
        UserDefaults.standard.set(raw, forKey: storeKey)
    }

    func clear() {
        lastRaw = nil
        rawSession = ""
        refreshToken = ""
        expiresAt = 0
        keepUntil = 0
        UserDefaults.standard.removeObject(forKey: storeKey)
        setSignedOut()
    }

    private func setSignedOut() {
        signedIn = false
        email = ""
        role = ""
        accessToken = ""
        userId = ""
        rawSession = ""
    }

    /// Returns a token that is still valid, refreshing it in the background first if it is about to expire.
    func withFreshToken(_ completion: @escaping (String?) -> Void) {
        guard signedIn, !accessToken.isEmpty else {
            completion(nil)
            return
        }
        let now = Date().timeIntervalSince1970 * 1000
        if expiresAt == 0 || expiresAt > now + 60_000 {
            completion(accessToken)
            return
        }
        refreshIfNeeded { ok in
            DispatchQueue.main.async {
                completion(ok ? AppSession.shared.accessToken : nil)
            }
        }
    }

    func refreshIfNeeded(_ completion: ((Bool) -> Void)? = nil) {
        guard signedIn, !refreshToken.isEmpty else {
            DispatchQueue.main.async { completion?(false) }
            return
        }
        let now = Date().timeIntervalSince1970 * 1000
        if expiresAt == 0 || expiresAt > now + 60_000 {
            DispatchQueue.main.async { completion?(true) }
            return
        }
        if refreshing {
            if let completion = completion { refreshWaiters.append(completion) }
            return
        }
        refreshing = true
        if let completion = completion { refreshWaiters.append(completion) }

        let oldRefresh = refreshToken
        let oldEmail = email
        let oldRole = role
        let oldKeep = keepUntil
        let url = URL(string: SupabaseConfig.url + "/auth/v1/token?grant_type=refresh_token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["refresh_token": oldRefresh])

        URLSession.shared.dataTask(with: request) { [weak self] data, response, _ in
            guard let self = self else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            var success = false
            var newRaw: String?
            if let data = data,
               let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let token = d["access_token"] as? String, !token.isEmpty {
                let expSeconds = (d["expires_at"] as? Double) ?? (Date().timeIntervalSince1970 + Double((d["expires_in"] as? Int) ?? 3600))
                var obj: [String: Any] = [
                    "access_token": token,
                    "refresh_token": (d["refresh_token"] as? String) ?? oldRefresh,
                    "expires_at": expSeconds * 1000,
                    "email": oldEmail,
                    "role": oldRole
                ]
                if oldKeep > 0 { obj["keep_until"] = oldKeep }
                if let user = d["user"] as? [String: Any] {
                    if let em = user["email"] as? String { obj["email"] = em }
                    if let meta = user["app_metadata"] as? [String: Any], let r = meta["role"] as? String { obj["role"] = r }
                }
                if let rawData = try? JSONSerialization.data(withJSONObject: obj),
                   let raw = String(data: rawData, encoding: .utf8) {
                    newRaw = raw
                    success = true
                }
            }
            DispatchQueue.main.async {
                if let raw = newRaw {
                    self.update(raw: raw)
                } else if status == 400 || status == 401 {
                    self.clear()
                }
                self.refreshing = false
                let waiters = self.refreshWaiters
                self.refreshWaiters.removeAll()
                waiters.forEach { $0(success) }
            }
        }.resume()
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
