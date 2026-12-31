import SwiftUI
import UIKit

struct AppIconView: View {
    let url: URL?
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        Group {
            if let url = url {
                CachedImage(url: url, contentMode: .fill) { placeholder }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.35), lineWidth: 0.5)
        )
    }

    private var placeholder: some View {
        ZStack {
            Color(uiColor: .secondarySystemBackground)
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: max(12, size * 0.3)))
                .foregroundColor(.secondary.opacity(0.55))
        }
    }
}

struct AppRowView: View {
    let app: AppRecord

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AppIconView(url: app.iconURL, size: 56, corner: 14)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(app.name)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let stars = app.starsText {
                        Text(stars)
                            .font(.caption.weight(.medium))
                            .foregroundColor(.orange.opacity(0.95))
                            .monospacedDigit()
                    }
                }
                HStack(spacing: 6) {
                    Text(app.categoryLabel)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12))
                        .foregroundColor(.accentColor)
                        .clipShape(Capsule())
                    if let platform = app.platform, !platform.isEmpty {
                        Text(platform)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                if !app.plainDesc.isEmpty {
                    Text(app.plainDesc)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                if !app.plainUsage.isEmpty {
                    Text(app.plainUsage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct HomeView: View {
    @StateObject private var catalog = AppCatalog.shared
    @StateObject private var settings = SiteSettingsStore.shared
    @StateObject private var session = AppSession.shared

    @State private var query = ""
    @State private var searchText = ""
    @State private var searchTask: Task<Void, Never>?
    @State private var filterMode = "cat"
    @State private var filterKey = "all"
    @State private var showLoginAlert = false

    var body: some View {
        NavigationView {
            ScrollViewReader { proxy in
                List {
                    if showIntro {
                        Section {
                            intro
                                .padding(14)
                                .background(Color(uiColor: .secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 16))
                                .listRowSeparator(.hidden)
                                .id("top")
                        }
                    }

                    if catalog.apps.isEmpty && catalog.loading {
                        Section {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("正在加载应用…").foregroundColor(.secondary)
                            }
                            .padding(.vertical, 8)
                        }
                    } else if let error = catalog.errorText, catalog.apps.isEmpty {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(error).foregroundColor(.secondary)
                                Button("重试") {
                                    Task { await catalog.refresh() }
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    } else if catalog.apps.isEmpty {
                        Section {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("正在加载应用…").foregroundColor(.secondary)
                            }
                            .padding(.vertical, 8)
                        }
                    } else if filteredApps.isEmpty {
                        Section {
                            VStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .font(.title2)
                                    .foregroundColor(.secondary)
                                Text("没有找到相关 App").font(.headline)
                                Text("换个更短的关键词，或者到「我的」里切换分类。")
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 36)
                            .listRowSeparator(.hidden)
                        }
                    } else {
                        Section(header: Text(sectionTitle).font(.footnote).textCase(nil).id("sectionTop")) {
                            ForEach(filteredApps) { app in
                                if session.signedIn {
                                    NavigationLink(destination: AppDetailView(preloaded: app)) {
                                        AppRowView(app: app)
                                    }
                                } else {
                                    Button {
                                        showLoginAlert = true
                                    } label: {
                                        AppRowView(app: app)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .navigationTitle("首页")
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索 App、项目或用法")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        filterMenu
                    }
                }
                .refreshable {
                    await catalog.refresh()
                    await settings.refresh()
                }
                .alert("需要登录", isPresented: $showLoginAlert) {
                    Button("取消", role: .cancel) {}
                    Button("去登录") {
                        NotificationCenter.default.post(name: .appGoToLoginRequested, object: nil)
                    }
                } message: {
                    Text("登录后才能查看详情和跳转链接，可以到「我的」里登录。")
                }
                .onReceive(NotificationCenter.default.publisher(for: .appReselectTab)) { note in
                    if (note.object as? Int) == 0 {
                        withAnimation {
                            proxy.scrollTo(showIntro ? "top" : "sectionTop", anchor: .top)
                        }
                    }
                }
                .modifier(ScrollDismissKeyboardModifier())
            }
        }
        .navigationViewStyle(.stack)
        .task {
            catalog.start()
            settings.start()
        }
        .onChange(of: query) { value in
            searchTask?.cancel()
            let next = value
            searchTask = Task {
                try? await Task.sleep(nanoseconds: 110_000_000)
                if Task.isCancelled { return }
                await MainActor.run { searchText = next }
            }
        }
        .onDisappear { searchTask?.cancel() }
    }

    private var showIntro: Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && filterMode == "cat" && filterKey == "all"
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AppIconView(url: settings.settings.avatarURL, size: 52, corner: 14)
                VStack(alignment: .leading, spacing: 3) {
                    Text(settings.settings.name)
                        .font(.headline)
                    Text(settings.settings.tagline)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            Text(settings.settings.bio)
                .font(.footnote)
                .foregroundColor(.secondary)
                .lineLimit(2)
        }
    }

    private var activeFilter: Bool {
        !(filterMode == "cat" && filterKey == "all")
    }

    private var sectionTitle: String {
        var base: String
        if filterMode == "cat" {
            base = AppCategoryOptions.label(filterKey)
        } else {
            base = AppCategoryOptions.linkLabel(filterKey)
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            return "\(base) · \(filteredApps.count) 个"
        }
        return "\(base) · 搜索「\(q)」找到 \(filteredApps.count) 个"
    }

    private var filteredApps: [AppRecord] {
        catalog.apps.filter { app in
            let modeOK: Bool
            if filterMode == "cat" {
                modeOK = filterKey == "all" || app.category == filterKey
            } else {
                modeOK = filterKey == "all" || app.linkType == filterKey
            }
            return modeOK && app.matches(searchText)
        }
    }

    private var filterMenu: some View {
        Menu {
            Section("按应用类型") {
                ForEach(AppCategoryOptions.all) { option in
                    Button {
                        chooseFilter(mode: "cat", key: option.key)
                    } label: {
                        if filterMode == "cat" && filterKey == option.key {
                            Label(option.label, systemImage: "checkmark")
                        } else {
                            Text(option.label)
                        }
                    }
                }
            }
            Section("按跳转类型") {
                ForEach(AppCategoryOptions.links) { option in
                    Button {
                        chooseFilter(mode: "link", key: option.key)
                    } label: {
                        if filterMode == "link" && filterKey == option.key {
                            Label(option.label, systemImage: "checkmark")
                        } else {
                            Text(option.label)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: activeFilter ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel("筛选分类")
    }

    private func chooseFilter(mode: String, key: String) {
        filterMode = mode
        filterKey = key
        UISelectionFeedbackGenerator().selectionChanged()
    }
}


private struct ScrollDismissKeyboardModifier: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.scrollDismissesKeyboard(.immediately)
        } else {
            content
        }
    }
}
