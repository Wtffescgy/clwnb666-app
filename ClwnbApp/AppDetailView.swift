import SwiftUI
import UIKit

struct AppDetailView: View {
    @StateObject private var session = AppSession.shared
    private let appId: Int?
    private let initialName: String
    private let initialIcon: String?
    @State private var app: AppRecord?
    @State private var loading = false
    @State private var errorText: String?
    @State private var isFavorite = false
    @State private var favoriteBusy = false
    @State private var alertMessage: String?

    init(preloaded: AppRecord) {
        self.appId = preloaded.id
        self.initialName = preloaded.name
        self.initialIcon = preloaded.icon
        _app = State(initialValue: preloaded)
    }

    init(appId: Int?, initialName: String, initialIcon: String?) {
        self.appId = appId
        self.initialName = initialName
        self.initialIcon = initialIcon
        _app = State(initialValue: nil)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let app = app {
                    content(app)
                } else if loading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("正在加载详情…").foregroundColor(.secondary)
                    }
                    .padding(.top, 24)
                } else if let error = errorText {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(error).foregroundColor(.secondary)
                        Button("重试") { Task { await load() } }
                    }
                    .padding(.top, 24)
                } else {
                    placeholderHeader
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .navigationTitle(app?.name ?? initialName)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .alert("提示", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private var placeholderHeader: some View {
        HStack(alignment: .top, spacing: 14) {
            AppIconView(url: iconURL(initialIcon), size: 84, corner: 20)
            VStack(alignment: .leading, spacing: 6) {
                Text(initialName).font(.title2.weight(.bold))
                Text("正在加载…").font(.subheadline).foregroundColor(.secondary)
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private func content(_ app: AppRecord) -> some View {
        HStack(alignment: .top, spacing: 14) {
            AppIconView(url: app.iconURL, size: 84, corner: 20)
            VStack(alignment: .leading, spacing: 6) {
                Text(app.name).font(.title2.weight(.bold))
                HStack(spacing: 6) {
                    tagView(app.categoryLabel, color: .accentColor)
                    if let platform = app.platform, !platform.isEmpty {
                        tagView(platform, color: .secondary)
                    }
                }
                if let stars = app.starsText {
                    Text(stars).font(.subheadline).foregroundColor(.secondary)
                }
            }
        }
        .padding(.top, 4)

        VStack(spacing: 10) {
            if let url = app.primaryURL {
                Button {
                    UIApplication.shared.open(url)
                } label: {
                    Label(app.linkLabel, systemImage: "arrow.up.right.square")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            HStack(spacing: 10) {
                Button {
                    toggleFavorite(app)
                } label: {
                    Label(isFavorite ? "已收藏" : "收藏", systemImage: isFavorite ? "star.fill" : "star")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(favoriteBusy)

                if let repoURL = app.repoURL, repoURL != app.primaryURL {
                    Button {
                        UIApplication.shared.open(repoURL)
                    } label: {
                        Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        }

        let desc = plainText(app.desc)
        if !desc.isEmpty {
            sectionCard("介绍", desc)
        }
        let usage = plainText(app.usage)
        if !usage.isEmpty {
            sectionCard("用法 / 说明", usage)
        }
        let tutorial = plainText(app.tutorial)
        if !tutorial.isEmpty {
            sectionCard("教程", tutorial)
        }
        if let updated = app.updated, !updated.isEmpty {
            Text("更新于 \(updated)")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
        }
    }

    private func tagView(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.14))
            .foregroundColor(color)
            .clipShape(Capsule())
    }

    private func sectionCard(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func iconURL(_ raw: String?) -> URL? {
        guard let raw = raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix("http") { return URL(string: raw) }
        if raw.hasPrefix("/") { return URL(string: "https://clwnb666.xyz" + raw) }
        return URL(string: "https://clwnb666.xyz/icons/" + raw)
    }

    @MainActor
    private func load() async {
        if app == nil {
            loading = true
            errorText = nil
            app = await fetchApp()
            loading = false
            if app == nil {
                errorText = "详情加载失败，请检查网络后重试"
                return
            }
        }
        if let app = app {
            checkFavorite(app)
        }
    }

    private func fetchApp() async -> AppRecord? {
        var path: String?
        if let id = appId {
            path = "/rest/v1/apps?id=eq.\(id)&select=*"
        } else if !initialName.isEmpty {
            let encoded = initialName.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? initialName
            path = "/rest/v1/apps?n=eq.\(encoded)&select=*"
        }
        guard let path = path else { return nil }
        let request = SupabaseConfig.request(path)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return nil }
            let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
            return rows.compactMap(AppRecord.init(row:)).first
        } catch {
            return nil
        }
    }

    private func checkFavorite(_ app: AppRecord) {
        guard session.signedIn, !session.userId.isEmpty else { isFavorite = false; return }
        session.withFreshToken { token in
            guard let token = token, !token.isEmpty else { return }
            let request = SupabaseConfig.request(
                "/rest/v1/favorites?user_id=eq.\(session.userId)&app_id=eq.\(app.id)&select=app_id",
                token: token
            )
            URLSession.shared.dataTask(with: request) { data, _, _ in
                guard let data = data,
                      let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
                DispatchQueue.main.async {
                    isFavorite = !rows.isEmpty
                }
            }.resume()
        }
    }

    private func toggleFavorite(_ app: AppRecord) {
        guard session.signedIn, !session.userId.isEmpty else {
            alertMessage = "登录后才能收藏，可以到「我的」里登录。"
            return
        }
        favoriteBusy = true
        let wasFavorite = isFavorite
        session.withFreshToken { token in
            guard let token = token, !token.isEmpty else {
                DispatchQueue.main.async {
                    favoriteBusy = false
                    alertMessage = "登录状态已过期，请到「我的」重新登录。"
                }
                return
            }
            var request: URLRequest
            if wasFavorite {
                request = SupabaseConfig.request(
                    "/rest/v1/favorites?user_id=eq.\(session.userId)&app_id=eq.\(app.id)",
                    token: token,
                    method: "DELETE"
                )
            } else {
                let body = try? JSONSerialization.data(withJSONObject: ["user_id": session.userId, "app_id": app.id])
                request = SupabaseConfig.request(
                    "/rest/v1/favorites",
                    token: token,
                    method: "POST",
                    body: body,
                    contentType: "application/json",
                    prefer: "return=minimal"
                )
            }
            URLSession.shared.dataTask(with: request) { data, response, _ in
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                let ok = (200...299).contains(status)
                DispatchQueue.main.async {
                    favoriteBusy = false
                    if ok {
                        isFavorite = !wasFavorite
                        UISelectionFeedbackGenerator().selectionChanged()
                        NotificationCenter.default.post(name: .favoritesChanged, object: nil)
                    } else {
                        alertMessage = "操作失败，请稍后再试"
                    }
                }
            }.resume()
        }
    }
}
