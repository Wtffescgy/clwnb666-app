import SwiftUI
import WebKit

struct MeView: View {
    @StateObject private var session = AppSession.shared
    @Environment(\.colorScheme) private var colorScheme

    @State private var showLogin = false
    @State private var alertItem: MeAlert?
    @State private var nickname = ""
    @State private var avatarURL: URL?

    private static let anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImF3a2pma2prZGlnanFmenR2d3prIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc3NzI3MzksImV4cCI6MjExMzM0ODczOX0.qD19ujrZ2GM-YlUq7JXZTkzYZNSvQhmFUxjzN-GOevE"

    var body: some View {
        NavigationView {
            List {
                Section {
                    header
                }

                if session.signedIn {
                    Section("我的") {
                        NavigationLink(destination: WebPageScreen(url: "https://clwnb666.xyz/profile.html").navigationTitle("个人主页")) {
                            Label("个人主页与收藏", systemImage: "person.text.rectangle")
                        }
                        if session.role == "admin" {
                            NavigationLink(destination: WebPageScreen(url: "https://clwnb666.xyz/admin.html").navigationTitle("管理员后台")) {
                                Label("管理员后台", systemImage: "gearshape.2")
                            }
                        }
                    }
                }

                Section("通用") {
                    HStack {
                        Label("外观", systemImage: "circle.lefthalf.filled")
                        Spacer()
                        Text(colorScheme == .dark ? "跟随系统 · 深色" : "跟随系统 · 浅色")
                            .foregroundColor(.secondary)
                    }
                    Button {
                        alertItem = .cacheConfirm
                    } label: {
                        Label("清除缓存", systemImage: "trash")
                    }
                    .foregroundColor(.primary)
                }

                Section("关于") {
                    HStack {
                        Label("版本", systemImage: "info.circle")
                        Spacer()
                        Text(versionText).foregroundColor(.secondary)
                    }
                    Link(destination: URL(string: "mailto:s3445861246@163.com")!) {
                        Label("联系我们", systemImage: "envelope")
                    }
                    Link(destination: URL(string: "https://github.com/Wtffescgy/clwnb666-app/releases/latest")!) {
                        Label("检查更新", systemImage: "arrow.down.circle")
                    }
                }

                if session.signedIn {
                    Section {
                        Button(role: .destructive) {
                            alertItem = .logoutConfirm
                        } label: {
                            Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .sheet(isPresented: $showLogin) {
                NavigationView {
                    WebPageScreen(url: "https://clwnb666.xyz/?login=1")
                        .navigationTitle("登录 / 注册")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("关闭") { showLogin = false }
                            }
                        }
                }
                .navigationViewStyle(.stack)
            }
            .alert(item: $alertItem) { item in
                switch item {
                case .cacheConfirm:
                    return Alert(
                        title: Text("清除缓存？"),
                        message: Text("只清网页缓存，不会退出登录，也不会删除收藏。"),
                        primaryButton: .destructive(Text("清除")) { clearCache() },
                        secondaryButton: .cancel(Text("取消"))
                    )
                case .cacheDone:
                    return Alert(title: Text("缓存已清除"), dismissButton: .default(Text("好")))
                case .logoutConfirm:
                    return Alert(
                        title: Text("退出登录？"),
                        primaryButton: .destructive(Text("退出")) { logout() },
                        secondaryButton: .cancel(Text("取消"))
                    )
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { loadProfile() }
        .onChange(of: session.signedIn) { signed in
            if signed {
                showLogin = false
                loadProfile()
            } else {
                nickname = ""
                avatarURL = nil
            }
        }
    }

    private var displayName: String {
        if !nickname.isEmpty { return nickname }
        if let name = session.email.split(separator: "@").first, !name.isEmpty {
            return String(name)
        }
        return "我"
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }

    @ViewBuilder private var header: some View {
        if session.signedIn {
            HStack(spacing: 14) {
                avatar
                VStack(alignment: .leading, spacing: 3) {
                    Text(displayName).font(.headline)
                    if !session.email.isEmpty {
                        Text(session.email).font(.subheadline).foregroundColor(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 50))
                        .foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("未登录").font(.headline)
                        Text("登录后可以同步收藏和个人资料").font(.footnote).foregroundColor(.secondary)
                    }
                }
                Button {
                    showLogin = true
                } label: {
                    Label("登录 / 注册", systemImage: "person.crop.circle.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder private var avatar: some View {
        if let url = avatarURL {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                avatarFallback
            }
            .frame(width: 56, height: 56)
            .clipShape(Circle())
        } else {
            avatarFallback
        }
    }

    private var avatarFallback: some View {
        Text(String(displayName.prefix(1)).uppercased())
            .font(.title2.weight(.semibold))
            .foregroundColor(.accentColor)
            .frame(width: 56, height: 56)
            .background(Color.accentColor.opacity(0.15))
            .clipShape(Circle())
    }

    private func loadProfile() {
        guard session.signedIn, !session.accessToken.isEmpty else { return }
        let token = session.accessToken
        guard let userURL = URL(string: "https://awkjfkjkdigjqfztvwzk.supabase.co/auth/v1/user") else { return }
        var userRequest = URLRequest(url: userURL)
        userRequest.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
        userRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: userRequest) { data, _, _ in
            guard let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let uid = obj["id"] as? String
            else { return }
            guard let profileURL = URL(string: "https://awkjfkjkdigjqfztvwzk.supabase.co/rest/v1/profiles?id=eq.\(uid)&select=nickname,avatar_url") else { return }
            var profileRequest = URLRequest(url: profileURL)
            profileRequest.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
            profileRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            URLSession.shared.dataTask(with: profileRequest) { data, _, _ in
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
                    self.nickname = nick
                    self.avatarURL = avatar
                }
            }.resume()
        }.resume()
    }

    private func clearCache() {
        let types: Set<String> = [WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeDiskCache]
        WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast) {
            DispatchQueue.main.async {
                self.alertItem = .cacheDone
            }
        }
    }

    private func logout() {
        NotificationCenter.default.post(name: .appLogoutRequested, object: nil)
    }
}

enum MeAlert: Identifiable {
    case cacheConfirm
    case cacheDone
    case logoutConfirm

    var id: Int {
        switch self {
        case .cacheConfirm: return 0
        case .cacheDone: return 1
        case .logoutConfirm: return 2
        }
    }
}

struct WebPageScreen: UIViewControllerRepresentable {
    let url: String

    func makeUIViewController(context: Context) -> WebViewController {
        WebViewController(urlString: url)
    }

    func updateUIViewController(_ uiViewController: WebViewController, context: Context) {}
}
