import SwiftUI

struct FavoriteItem: Identifiable {
    let id: Int
    let name: String
    let desc: String
    let icon: String?
}

struct FavoritesView: View {
    @StateObject private var session = AppSession.shared
    @State private var items: [FavoriteItem] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        List {
            if loading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在加载收藏…").foregroundColor(.secondary)
                }
            } else if let error = errorText {
                VStack(alignment: .leading, spacing: 10) {
                    Text(error).foregroundColor(.secondary)
                    Button("重试") { load() }
                }
                .padding(.vertical, 6)
            } else if items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("还没有收藏").font(.headline)
                    Text("在首页点开一个 App，在详情页点收藏，这里就会出现。")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
            } else {
                ForEach(items) { item in
                    NavigationLink(destination: AppDetailView(appId: item.id, initialName: item.name, initialIcon: item.icon)) {
                        HStack(spacing: 12) {
                            iconView(item.icon)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name).font(.headline)
                                if !item.desc.isEmpty {
                                    Text(item.desc)
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                        .lineLimit(2)
                                }
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("我的收藏")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { load() }
        .onReceive(NotificationCenter.default.publisher(for: .favoritesChanged)) { _ in load() }
    }

    @ViewBuilder private func iconView(_ src: String?) -> some View {
        if let src = src,
           let url = URL(string: src.hasPrefix("http") ? src : "https://clwnb666.xyz/icons/" + src) {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "square.fill").foregroundColor(.secondary)
            }
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            Image(systemName: "square.fill")
                .frame(width: 42, height: 42)
                .foregroundColor(.secondary)
        }
    }

    private func load() {
        guard session.signedIn, !session.userId.isEmpty else {
            loading = false
            errorText = "登录后才能查看收藏"
            return
        }
        loading = true
        errorText = nil
        session.withFreshToken { [weak self] token in
            guard let self = self, let token = token, !token.isEmpty else {
                DispatchQueue.main.async {
                    self?.loading = false
                    self?.errorText = "登录状态已过期，请到「我的」重新登录"
                }
                return
            }
            self.fetchFavorites(token: token)
        }
    }

    private func fetchFavorites(token: String) {
        let request = SupabaseConfig.request(
            "/rest/v1/favorites?user_id=eq.\(session.userId)&select=app_id,created_at&order=created_at.desc",
            token: token
        )
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                DispatchQueue.main.async {
                    self.loading = false
                    self.errorText = "加载失败：\(error.localizedDescription)"
                }
                return
            }
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let data = data,
                  let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
            else {
                DispatchQueue.main.async {
                    self.loading = false
                    self.errorText = "收藏加载失败，请稍后再试"
                }
                return
            }
            let ids: [Int] = rows.compactMap { row in
                if let n = row["app_id"] as? Int { return n }
                if let s = row["app_id"] as? String { return Int(s) }
                return nil
            }
            if ids.isEmpty {
                DispatchQueue.main.async {
                    self.items = []
                    self.loading = false
                }
                return
            }
            let list = ids.map(String.init).joined(separator: ",")
            let appsRequest = SupabaseConfig.request(
                "/rest/v1/apps?id=in.(\(list))&select=id,n,d,i",
                token: token
            )
            URLSession.shared.dataTask(with: appsRequest) { data, response, error in
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let data = data,
                      let appRows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
                else {
                    DispatchQueue.main.async {
                        self.loading = false
                        self.errorText = "收藏内容加载失败，请稍后再试"
                    }
                    return
                }
                var map: [Int: FavoriteItem] = [:]
                for row in appRows {
                    guard let rawId = row["id"] as? Int ?? Int(row["id"] as? String ?? "") else { continue }
                    let name = row["n"] as? String ?? "未命名"
                    let rawDesc = row["d"] as? String ?? ""
                    let desc = plainText(rawDesc)
                    map[rawId] = FavoriteItem(id: rawId, name: name, desc: desc, icon: row["i"] as? String)
                }
                let ordered = ids.compactMap { map[$0] }
                DispatchQueue.main.async {
                    self.items = ordered
                    self.loading = false
                }
            }.resume()
        }.resume()
    }
}
