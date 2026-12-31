import SwiftUI

struct AIRankingItem: Codable, Identifiable {
    let rank: Int
    let name: String
    let org: String
    let icon: String
    let cn: Bool
    let priceUSD: Double
    let priceText: String
    let priceTier: String
    let perYuan: String
    let desc: String
    var id: Int { rank }
}

struct AILeader: Codable, Identifiable {
    let name: String
    let org: String
    let icon: String
    let source: String
    let text: String
    let priceUSD: Double
    let priceTier: String
    let perYuan: String
    var id: String { name }
}

struct AIPickModel: Codable, Hashable {
    let name: String
    let icon: String
    let priceTier: String
}

struct AIPick: Codable, Identifiable {
    let title: String
    let text: String
    let models: [AIPickModel]
    var id: String { title }
}

struct AICompany: Codable, Identifiable {
    let name: String
    let org: String
    let cn: Bool
    let url: String
    let icon: String
    let logo: String?
    let mainModel: String
    let bestModel: String
    let desc: String
    let fit: String
    let cheap: String
    let rich: String
    var id: String { name }
}

struct AISource: Codable, Identifiable {
    let label: String
    let url: String
    var id: String { url }
}

struct AIData: Codable {
    let updated: String
    let meta: String
    let summaryTitle: String
    let summary: String
    let ranking: [AIRankingItem]
    let companies: [AICompany]?
    let leaders: [AILeader]
    let picks: [AIPick]
    let note: String
    let sources: [AISource]
}

final class AIStore: ObservableObject {
    static let shared = AIStore()
    @Published private(set) var data: AIData?
    @Published private(set) var loading = false
    @Published private(set) var errorText: String?
    private var started = false
    private let cacheURL: URL

    private init() {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheURL = dir.appendingPathComponent("clw_ai_v1.json")
        if let raw = try? Data(contentsOf: cacheURL), let saved = try? JSONDecoder().decode(AIData.self, from: raw) {
            data = saved
        }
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
        let urlString = "https://clwnb666.xyz/ai.json?t=\(Int(Date().timeIntervalSince1970))"
        guard let url = URL(string: urlString) else { loading = false; return }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (raw, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw NSError(domain: "clwnb666", code: 1, userInfo: [NSLocalizedDescriptionKey: "服务器返回错误"])
            }
            let parsed = await Task.detached(priority: .userInitiated) {
                try? JSONDecoder().decode(AIData.self, from: raw)
            }.value
            if let parsed = parsed {
                data = parsed
                let target = cacheURL
                Task.detached(priority: .utility) { try? raw.write(to: target, options: .atomic) }
            } else if data == nil {
                errorText = "榜单加载失败，请检查网络后重试"
            }
        } catch {
            if data == nil { errorText = "榜单加载失败，请检查网络后重试" }
        }
        loading = false
    }
}

private struct AIBadge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14))
            .foregroundColor(color)
            .clipShape(Capsule())
    }
}

private func tierColor(_ tier: String) -> Color {
    switch tier {
    case "低": return .green
    case "中": return .blue
    default: return .red
    }
}

private struct AIIconView: View {
    let icon: String
    var logo: String? = nil
    let size: CGFloat

    private var imageURL: URL? {
        if let logo = logo, !logo.isEmpty, let url = URL(string: logo) { return url }
        return URL(string: "https://clwnb666.xyz/ai-icons/png/\(icon).png")
    }

    var body: some View {
        CachedImage(url: imageURL, contentMode: .fit) {
            Color(uiColor: .secondarySystemBackground)
        }
        .padding(size * 0.16)
        .frame(width: size, height: size)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.28), lineWidth: 0.5)
        )
    }
}

struct AIBoardView: View {
    @StateObject private var store = AIStore.shared

    var body: some View {
        NavigationView {
            ScrollViewReader { proxy in
                List {
                    if let data = store.data {
                        summarySection(data)
                        rankingSection(data)
                        companiesSection(data)
                        leadersSection(data)
                        picksSection(data)
                        sourcesSection(data)
                    } else if store.loading {
                        Section {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("正在加载榜单…").foregroundColor(.secondary)
                            }
                            .padding(.vertical, 8)
                            .id("top")
                        }
                    } else if let error = store.errorText {
                        Section {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(error).foregroundColor(.secondary)
                                Button("重试") { Task { await store.refresh() } }
                            }
                            .padding(.vertical, 6)
                            .id("top")
                        }
                    }
                }
                .listStyle(.plain)
                .navigationTitle("AI 榜")
                .refreshable { await store.refresh() }
                .onReceive(NotificationCenter.default.publisher(for: .appReselectTab)) { note in
                    if (note.object as? Int) == 1 {
                        withAnimation { proxy.scrollTo("top", anchor: .top) }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .task { store.start() }
    }

    @ViewBuilder private func summarySection(_ data: AIData) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(data.meta)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(plainText(data.summaryTitle))
                    .font(.headline)
                Text(plainText(data.summary))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineSpacing(2)
            }
            .padding(.vertical, 4)
            .id("top")
        }
    }

    @ViewBuilder private func rankingSection(_ data: AIData) -> some View {
        Section(header: Text("综合能力排行 · 前 20 名").font(.footnote).textCase(nil)) {
            ForEach(data.ranking) { item in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(item.rank)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(item.rank <= 3 ? .accentColor : .secondary)
                        .frame(width: 22, alignment: .center)
                        .padding(.top, 13)
                    AIIconView(icon: item.icon, size: 46)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(item.name).font(.headline)
                            Text(item.org).font(.caption).foregroundColor(.secondary)
                        }
                        HStack(spacing: 6) {
                            AIBadge(text: item.cn ? (item.rank == 7 ? "国产第 1" : "国产") : "非国产", color: item.cn ? .orange : .secondary)
                            AIBadge(text: "价格 \(item.priceTier)", color: tierColor(item.priceTier))
                        }
                        Text(item.desc)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                            .lineLimit(3)
                        Text("输入 \(item.priceText)/百万 tokens · 1 元 ≈ \(item.perYuan) tokens")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    @ViewBuilder private func companiesSection(_ data: AIData) -> some View {
        if let companies = data.companies, !companies.isEmpty {
            Section(header: Text("30 个常用 AI · 官网与选型").font(.footnote).textCase(nil)) {
                ForEach(companies) { c in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 10) {
                            AIIconView(icon: c.icon, logo: c.logo, size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(c.name).font(.headline)
                                    AIBadge(text: c.cn ? "国产" : "海外", color: c.cn ? .orange : .secondary)
                                }
                                Text(c.org).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer(minLength: 4)
                            if let url = URL(string: c.url) {
                                Link(destination: url) {
                                    Text("官网")
                                        .font(.caption.weight(.semibold))
                                }
                            }
                        }
                        Text("主推 \(c.mainModel) · 最强 \(c.bestModel)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text(c.desc)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                        Text("适合：\(c.fit)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("省钱：\(c.cheap)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("不差钱：\(c.rich)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    @ViewBuilder private func leadersSection(_ data: AIData) -> some View {
        Section(header: Text("不同榜单的第一名").font(.footnote).textCase(nil)) {
            ForEach(data.leaders) { leader in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        AIIconView(icon: leader.icon, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(leader.name).font(.headline)
                            Text(leader.org).font(.caption).foregroundColor(.secondary)
                        }
                    }
                    Text(leader.source).font(.caption).foregroundColor(.secondary)
                    Text(leader.text)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    HStack(spacing: 6) {
                        AIBadge(text: "价格 \(leader.priceTier)", color: tierColor(leader.priceTier))
                        Text("输入 $\(leader.priceUSD.formattedPrice)/百万 tokens · 1 元 ≈ \(leader.perYuan) tokens")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder private func picksSection(_ data: AIData) -> some View {
        Section(header: Text("怎么选").font(.footnote).textCase(nil)) {
            ForEach(data.picks) { pick in
                VStack(alignment: .leading, spacing: 8) {
                    Text(pick.title).font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 6) {
                        ForEach(pick.models, id: \.name) { model in
                            HStack(spacing: 5) {
                                AIIconView(icon: model.icon, size: 22)
                                Text(model.name)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Text(model.priceTier)
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(tierColor(model.priceTier))
                            }
                            .padding(.trailing, 6)
                            .padding(.vertical, 2)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .clipShape(Capsule())
                        }
                    }
                    Text(pick.text)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder private func sourcesSection(_ data: AIData) -> some View {
        Section {
            Text(plainText(data.note))
                .font(.caption)
                .foregroundColor(.secondary)
            ForEach(data.sources) { source in
                if let url = URL(string: source.url) {
                    Link(destination: url) {
                        HStack(spacing: 6) {
                            Image(systemName: "link")
                                .font(.caption)
                            Text(source.label)
                                .font(.footnote)
                                .lineLimit(2)
                        }
                    }
                }
            }
        } header: {
            Text("说明与参考来源").font(.footnote).textCase(nil)
        }
    }
}

private extension Double {
    var formattedPrice: String {
        if self == rounded() { return String(format: "%.0f", self) }
        return String(format: "%.3g", self)
    }
}
