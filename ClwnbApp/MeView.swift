import SwiftUI
import WebKit

struct MeView: View {
    @StateObject private var session = AppSession.shared
    @StateObject private var profile = AppProfile.shared
    @Environment(\.colorScheme) private var colorScheme

    @State private var showLogin = false
    @State private var alertItem: MeAlert?

    var body: some View {
        NavigationView {
            List {
                Section {
                    header
                }

                if session.signedIn {
                    Section {
                        NavigationLink(destination: EditProfileView()) {
                            Label("修改资料", systemImage: "pencil")
                        }
                        NavigationLink(destination: FavoritesView()) {
                            Label("我的收藏", systemImage: "star")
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
        .onAppear { profile.load() }
        .onChange(of: session.signedIn) { signed in
            if signed {
                showLogin = false
                profile.load(force: true)
            } else {
                profile.reset()
            }
        }
    }

    private var displayName: String {
        if !profile.nickname.isEmpty { return profile.nickname }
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
        if let url = profile.avatarURL {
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
