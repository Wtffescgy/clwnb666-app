import Foundation
import Combine
import WebKit

struct CategoryOption: Identifiable, Hashable {
    let key: String
    let label: String
    var id: String { key }
}

enum AppCategoryOptions {
    static let all: [CategoryOption] = [
        CategoryOption(key: "all", label: "全部"),
        CategoryOption(key: "ios", label: "iOS 折腾"),
        CategoryOption(key: "jailbreak", label: "越狱 · 注入"),
        CategoryOption(key: "sign", label: "签名 · 侧载"),
        CategoryOption(key: "game", label: "游戏 · 模拟器"),
        CategoryOption(key: "media", label: "影视 · 音乐"),
        CategoryOption(key: "read", label: "阅读 · 漫画"),
        CategoryOption(key: "ai", label: "AI 工具"),
        CategoryOption(key: "net", label: "网络 · 代理"),
        CategoryOption(key: "dev", label: "开发 · 终端"),
        CategoryOption(key: "social", label: "社交 · 社区"),
        CategoryOption(key: "tool", label: "工具 · 效率"),
        CategoryOption(key: "selfhost", label: "自托管"),
        CategoryOption(key: "watch", label: "手表应用"),
        CategoryOption(key: "web", label: "网页收藏"),
    ]

    static let links: [CategoryOption] = [
        CategoryOption(key: "all", label: "全部"),
        CategoryOption(key: "appstore", label: "App Store"),
        CategoryOption(key: "github", label: "GitHub"),
        CategoryOption(key: "site", label: "其他官网"),
    ]

    static func label(_ key: String) -> String {
        all.first(where: { $0.key == key })?.label ?? "全部"
    }

    static func linkLabel(_ key: String) -> String {
        links.first(where: { $0.key == key })?.label ?? "全部"
    }
}

func plainText(_ html: String) -> String {
    if !html.contains("<") && !html.contains("&") {
        return html.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var s = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    let entities = [
        "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": " ",
        "&ldquo;": "“", "&rdquo;": "”", "&hellip;": "…"
    ]
    for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v) }
    return s.trimmingCharacters(in: .whitespacesAndNewlines)
}

struct AppRecord: Identifiable, Hashable {
    let id: Int
    let name: String
    let urlString: String?
    let type: String?
    let repo: String?
    let stars: Int?
    let heat: Int?
    let category: String
    let icon: String?
    let desc: String
    let usage: String
    let tutorial: String
    let platform: String?
    let updated: String?
    let plainDesc: String
    let plainUsage: String
    let plainTutorial: String
    let searchText: String

    init?(row: [String: Any]) {
        func intValue(_ value: Any?) -> Int? {
            if let n = value as? Int { return n }
            if let n = value as? Double { return Int(n) }
            if let n = value as? NSNumber { return n.intValue }
            if let s = value as? String { return Int(s) }
            return nil
        }
        guard let id = intValue(row["id"]), let name = row["n"] as? String, !name.isEmpty else { return nil }
        self.id = id
        self.name = name
        self.urlString = row["u"] as? String
        self.type = row["t"] as? String
        self.repo = (row["r"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        self.stars = intValue(row["s"])
        self.heat = intValue(row["h"])
        self.category = row["c"] as? String ?? "tool"
        self.icon = row["i"] as? String
        self.desc = row["d"] as? String ?? ""
        self.usage = row["w"] as? String ?? ""
        self.tutorial = row["tutorial"] as? String ?? ""
        self.platform = row["p"] as? String
        self.updated = row["up"] as? String
        let pd = plainText(self.desc)
        let pu = plainText(self.usage)
        let pt = plainText(self.tutorial)
        self.plainDesc = pd
        self.plainUsage = pu
        self.plainTutorial = pt
        self.searchText = [
            name, pd, pu, pt, self.platform ?? "",
            self.type ?? "", AppCategoryOptions.label(self.category), self.repo ?? "", self.urlString ?? ""
        ].joined(separator: " ").lowercased()
    }

    var iconURL: URL? {
        guard let icon = icon, !icon.isEmpty else { return nil }
        if icon.hasPrefix("http") { return URL(string: icon) }
        if icon.hasPrefix("/") { return URL(string: "https://clwnb666.xyz" + icon) }
        return URL(string: "https://clwnb666.xyz/icons/" + icon)
    }

    var categoryLabel: String { AppCategoryOptions.label(category) }

    var linkType: String {
        if repo != nil { return "github" }
        if let urlString = urlString, urlString.contains("apps.apple.com") { return "appstore" }
        return "site"
    }

    var primaryURL: URL? {
        if let raw = urlString, !raw.isEmpty, let url = URL(string: raw) { return url }
        if let repo = repo, let url = URL(string: "https://github.com/" + repo) { return url }
        return nil
    }

    var repoURL: URL? {
        guard let repo = repo else { return nil }
        return URL(string: "https://github.com/" + repo)
    }

    var linkLabel: String {
        if let raw = urlString {
            if raw.contains("apps.apple.com") { return "前往 App Store" }
            if raw.contains("github.com") { return "前往 GitHub" }
            if !raw.isEmpty { return "打开官网 / 下载" }
        }
        if repo != nil { return "前往 GitHub" }
        return ""
    }

    var starsText: String? {
        guard let stars = stars, stars > 0 else { return nil }
        if stars >= 100000 { return "★ \(Int((Double(stars) / 1000).rounded()))k" }
        if stars >= 1000 { return String(format: "★ %.1fk", Double(stars) / 1000).replacingOccurrences(of: ".0k", with: "k") }
        return "★ \(stars)"
    }

    func matches(_ rawQuery: String) -> Bool {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty { return true }
        return query.split(whereSeparator: { $0 == " " }).allSatisfy { searchText.contains(String($0)) }
    }
}

final class AppCatalog: ObservableObject {
    static let shared = AppCatalog()
    @Published private(set) var apps: [AppRecord] = []
    @Published private(set) var loading = false
    @Published private(set) var errorText: String?
    private var started = false
    private let cacheURL: URL

    private init() {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheURL = dir.appendingPathComponent("clw_apps_v1.json")
        loadCache()
    }

    func start() {
        if started { return }
        started = true
        Task { await refresh() }
    }

    @MainActor
    func refresh() async {
        loading = true
        errorText = nil
        let request = SupabaseConfig.request("/rest/v1/apps?select=*&order=id.asc")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw NSError(domain: "clwnb666", code: 1, userInfo: [NSLocalizedDescriptionKey: "服务器返回错误"])
            }
            let parsed = await Task.detached(priority: .userInitiated) {
                AppCatalog.parse(data)
            }.value
            if !parsed.isEmpty {
                apps = parsed
                let cacheTarget = cacheURL
                Task.detached(priority: .utility) {
                    try? data.write(to: cacheTarget, options: .atomic)
                }
            }
        } catch {
            if apps.isEmpty {
                errorText = "加载失败，请检查网络后重试"
            }
        }
        loading = false
    }

    nonisolated static func parse(_ data: Data) -> [AppRecord] {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return rows.compactMap { AppRecord(row: $0) }.sorted { a, b in
            let ag = a.repo != nil ? 1 : 0
            let bg = b.repo != nil ? 1 : 0
            if ag != bg { return ag > bg }
            if ag == 1 { return (a.stars ?? 0) > (b.stars ?? 0) }
            return (a.heat ?? 0) > (b.heat ?? 0)
        }
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheURL) else { return }
        apps = Self.parse(data)
    }
}

struct SiteSettings: Codable {
    var name: String = "陈LW"
    var tagline: String = "欢迎来到陈LW的小站 👋"
    var bio: String = "这里收录了我 GitHub 上收藏的开源项目，还有手机里在用的 App —— 每个都配了图标、链接和一句用法。"
    var avatar: String = "avatar.jpg?v=320"

    var avatarURL: URL? {
        if avatar.hasPrefix("http") { return URL(string: avatar) }
        if avatar.hasPrefix("/") { return URL(string: "https://clwnb666.xyz" + avatar) }
        if avatar.contains("avatar.jpg") && !avatar.contains("?") { return URL(string: "https://clwnb666.xyz/avatar.jpg?v=320") }
        return URL(string: "https://clwnb666.xyz/" + avatar)
    }
}

final class SiteSettingsStore: ObservableObject {
    static let shared = SiteSettingsStore()
    @Published private(set) var settings = SiteSettings()
    private var started = false
    private let cacheKey = "clw_site_settings_v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let saved = try? JSONDecoder().decode(SiteSettings.self, from: data) {
            settings = saved
        }
    }

    func start() {
        if started { return }
        started = true
        Task { await refresh() }
    }

    @MainActor
    func refresh() async {
        let request = SupabaseConfig.request("/rest/v1/site_settings?id=eq.1&select=*")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return }
            let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
            guard let row = rows.first else { return }
            var next = settings
            if let v = row["name"] as? String, !v.isEmpty { next.name = v }
            if let v = row["tagline"] as? String, !v.isEmpty { next.tagline = v }
            if let v = row["bio"] as? String, !v.isEmpty { next.bio = v }
            if let v = row["avatar_url"] as? String, !v.isEmpty { next.avatar = v }
            settings = next
            if let cached = try? JSONEncoder().encode(next) {
                UserDefaults.standard.set(cached, forKey: cacheKey)
            }
        } catch {}
    }
}
