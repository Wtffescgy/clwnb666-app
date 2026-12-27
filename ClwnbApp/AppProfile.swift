import Foundation
import Combine

final class AppProfile: ObservableObject {
    static let shared = AppProfile()

    @Published var nickname = ""
    @Published var avatarURL: URL?
    @Published var loaded = false

    private var loadedToken = ""

    private init() {}

    func reset() {
        nickname = ""
        avatarURL = nil
        loaded = false
        loadedToken = ""
    }

    func load(force: Bool = false) {
        let session = AppSession.shared
        guard session.signedIn, !session.userId.isEmpty else {
            reset()
            return
        }
        if !force && loaded && loadedToken == session.accessToken { return }
        loadedToken = session.accessToken

        session.withFreshToken { [weak self] token in
            guard let token = token, !token.isEmpty else { return }
            let request = SupabaseConfig.request(
                "/rest/v1/profiles?id=eq.\(session.userId)&select=nickname,avatar_url",
                token: token
            )
            URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
                guard let data = data,
                      let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                      let row = rows.first
                else { return }
                let nick = row["nickname"] as? String ?? ""
                var avatar: URL?
                if let raw = row["avatar_url"] as? String, !raw.isEmpty {
                    avatar = URL(string: raw.hasPrefix("http") ? raw : "https://clwnb666.xyz/" + raw)
                }
                DispatchQueue.main.async {
                    self?.nickname = nick
                    self?.avatarURL = avatar
                    self?.loaded = true
                }
            }.resume()
        }
    }

    func apply(nickname: String, avatarURL: URL?) {
        self.nickname = nickname
        self.avatarURL = avatarURL
        self.loaded = true
    }
}
