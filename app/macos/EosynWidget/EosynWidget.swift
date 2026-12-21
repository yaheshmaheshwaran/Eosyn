//  EosynWidget.swift
//  Eosyn — daily AI news on the macOS desktop.
//
//  The widget downloads news.json (published by the GitHub Actions pipeline)
//  by itself, so it stays fresh even when the Eosyn app is closed.
//  The five category buttons on the widget switch categories on and off with one click.

import AppIntents
import AppKit
import SwiftUI
import WidgetKit

private let newsURL = URL(string: "https://yaheshmaheshwaran.github.io/Eosyn/news.json")!
private let refreshInterval: TimeInterval = 30 * 60
private let quickCacheAge: TimeInterval = 10 * 60  // after a toggle, reuse news this fresh instead of downloading

// MARK: - Model (matches news.json version 1)

struct NewsItem: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let url: String
    let source: String
    let trust: String
    let published: String
    let categories: [String]
    let summary: String?
    let logo: String?
    let logoName: String?

    var publishedDate: Date { parseISODate(published) ?? .distantPast }
    var link: URL? { URL(string: url) }
    var isPrimary: Bool { trust == "primary" }
}

struct NewsFeed: Decodable {
    let version: Int
    let generatedAt: String
    let items: [NewsItem]
}

enum NewsCategory: String, CaseIterable {
    case updates, leaders, models, startups, podcasts

    var label: String {
        switch self {
        case .updates: return "Updates"
        case .leaders: return "Leaders"
        case .models: return "Models"
        case .startups: return "Startups"
        case .podcasts: return "Podcasts"
        }
    }

    var symbol: String {
        switch self {
        case .updates: return "bolt.fill"
        case .leaders: return "rosette"
        case .models: return "cpu"
        case .startups: return "chart.line.uptrend.xyaxis"
        case .podcasts: return "mic.fill"
        }
    }

    var color: Color {
        switch self {
        case .updates: return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .leaders: return Color(red: 1.0, green: 0.62, blue: 0.04)
        case .models: return Color(red: 0.19, green: 0.78, blue: 0.35)
        case .startups: return Color(red: 1.0, green: 0.22, blue: 0.37)
        case .podcasts: return Color(red: 0.75, green: 0.35, blue: 0.95)
        }
    }
}

func parseISODate(_ s: String) -> Date? {
    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = withFraction.date(from: s) { return d }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: s)
}

func shortAgo(_ date: Date, now: Date = Date()) -> String {
    let minutes = Int(now.timeIntervalSince(date) / 60)
    if minutes < 1 { return "now" }
    if minutes < 60 { return "\(minutes)m" }
    let hours = minutes / 60
    if hours < 48 { return "\(hours)h" }
    return "\(hours / 24)d"
}

// MARK: - The five toggles (saved inside the widget, separate from the app)

enum WidgetToggles {
    private static let key = "eosyn.widget.enabled"

    static var enabled: Set<String> {
        if let saved = UserDefaults.standard.array(forKey: key) as? [String] { return Set(saved) }
        return Set(NewsCategory.allCases.map(\.rawValue))
    }

    static func toggle(_ category: String) {
        var set = enabled
        if set.contains(category) { set.remove(category) } else { set.insert(category) }
        UserDefaults.standard.set(Array(set), forKey: key)
    }
}

/// Runs when a category button on the widget is clicked.
struct ToggleCategoryIntent: AppIntent {
    static var title: LocalizedStringResource { "Toggle news category" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Category") var category: String

    init() {}
    init(category: String) { self.category = category }

    func perform() async throws -> some IntentResult {
        WidgetToggles.toggle(category)
        return .result()  // WidgetKit redraws the widget after this
    }
}

// MARK: - Loading (with an offline copy)

enum NewsStore {
    private static let cacheKey = "eosyn.widget.cache"
    private static let cacheTimeKey = "eosyn.widget.cacheTime"

    static func load(preferCacheYoungerThan maxAge: TimeInterval = 0) async -> (NewsFeed?, Bool) {
        let defaults = UserDefaults.standard
        let cachedAt = defaults.double(forKey: cacheTimeKey)
        if maxAge > 0, cachedAt > 0, Date().timeIntervalSince1970 - cachedAt < maxAge,
           let data = defaults.data(forKey: cacheKey), let feed = try? decode(data) {
            return (feed, false)
        }
        var request = URLRequest(url: newsURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let feed = try decode(data)
            defaults.set(data, forKey: cacheKey)
            defaults.set(Date().timeIntervalSince1970, forKey: cacheTimeKey)
            return (feed, false)
        } catch {
            if let data = defaults.data(forKey: cacheKey), let feed = try? decode(data) {
                return (feed, true)
            }
            return (nil, true)
        }
    }

    private static func decode(_ data: Data) throws -> NewsFeed {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(NewsFeed.self, from: data)
    }
}

/// Widgets can't load images while drawing, so logos are downloaded first and kept for reuse.
enum LogoStore {
    private static let cacheKey = "eosyn.widget.logos"
    private static let maxCached = 80

    static func images(for urls: [String]) async -> [String: Data] {
        var cache = (UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Data]) ?? [:]
        let missing = Array(Set(urls.filter { cache[$0] == nil }))
        if !missing.isEmpty {
            let fetched = await withTaskGroup(of: (String, Data?).self, returning: [String: Data].self) { group in
                for u in missing {
                    group.addTask {
                        guard let url = URL(string: u) else { return (u, nil) }
                        var request = URLRequest(url: url)
                        request.timeoutInterval = 6
                        guard let result = try? await URLSession.shared.data(for: request) else { return (u, nil) }
                        let (data, response) = result
                        guard (response as? HTTPURLResponse)?.statusCode == 200,
                              data.count < 300_000, NSImage(data: data) != nil else { return (u, nil) }
                        return (u, data)
                    }
                }
                var out: [String: Data] = [:]
                for await (u, data) in group { if let data = data { out[u] = data } }
                return out
            }
            cache.merge(fetched) { _, new in new }
            if cache.count > maxCached {  // keep the store small
                let keep = Set(urls)
                cache = cache.filter { keep.contains($0.key) }
            }
            UserDefaults.standard.set(cache, forKey: cacheKey)
        }
        return cache.filter { urls.contains($0.key) }
    }
}

// MARK: - Timeline

struct NewsEntry: TimelineEntry {
    let date: Date
    let items: [NewsItem]
    let updated: Date?
    let enabled: Set<String>
    let offline: Bool
    let logos: [String: Data]

    static let sample = NewsEntry(
        date: Date(),
        items: [
            NewsItem(id: "1", title: "OpenAI ships GPT-7 with step-by-step reasoning", url: "https://openai.com",
                     source: "OpenAI", trust: "primary", published: "2026-12-21T08:00:00Z",
                     categories: ["updates", "models"],
                     summary: "OpenAI released GPT-7, a model that shows its reasoning as it works. It is free for students in ChatGPT.",
                     logo: nil, logoName: "OpenAI"),
            NewsItem(id: "2", title: "Anthropic raises $5 billion to expand computing power", url: "https://techcrunch.com",
                     source: "TechCrunch", trust: "press", published: "2026-12-21T06:00:00Z",
                     categories: ["startups"], summary: "The money will pay for data centres and chips to train bigger models.",
                     logo: nil, logoName: "Anthropic"),
            NewsItem(id: "3", title: "Jensen Huang on the next decade of AI chips", url: "https://youtube.com",
                     source: "Lex Fridman", trust: "press", published: "2026-12-20T18:00:00Z",
                     categories: ["podcasts", "leaders"], summary: "A three-hour conversation on compute and robotics.",
                     logo: nil, logoName: "Lex Fridman"),
        ],
        updated: Date(),
        enabled: Set(NewsCategory.allCases.map(\.rawValue)),
        offline: false,
        logos: [:]
    )
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> NewsEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (NewsEntry) -> Void) {
        if context.isPreview { completion(.sample); return }
        Task { completion(await makeEntry(count: 8)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NewsEntry>) -> Void) {
        Task {
            let entry = await makeEntry(count: 8)
            completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(refreshInterval))))
        }
    }

    private func makeEntry(count: Int) async -> NewsEntry {
        let enabled = WidgetToggles.enabled
        let (feed, offline) = await NewsStore.load(preferCacheYoungerThan: quickCacheAge)
        let items = (feed?.items ?? []).filter { !Set($0.categories).isDisjoint(with: enabled) }
        let logos = await LogoStore.images(for: items.prefix(count).compactMap(\.logo))
        return NewsEntry(date: Date(), items: items, updated: feed.flatMap { parseISODate($0.generatedAt) },
                         enabled: enabled, offline: offline, logos: logos)
    }
}

// MARK: - Views

struct ToggleBar: View {
    let enabled: Set<String>
    let compact: Bool  // icons only (small widget)

    var body: some View {
        HStack(spacing: compact ? 5 : 5) {
            ForEach(NewsCategory.allCases, id: \.self) { cat in
                let on = enabled.contains(cat.rawValue)
                Button(intent: ToggleCategoryIntent(category: cat.rawValue)) {
                    HStack(spacing: 3) {
                        Image(systemName: cat.symbol).font(.system(size: compact ? 9 : 9, weight: .semibold))
                        if !compact { Text(cat.label).font(.system(size: 10, weight: .semibold)).lineLimit(1) }
                    }
                    .padding(.horizontal, compact ? 0 : 7)
                    .frame(width: compact ? 22 : nil, height: 20)
                    .foregroundStyle(on ? cat.color : Color.secondary.opacity(0.7))
                    .background(Capsule().fill(on ? cat.color.opacity(0.18) : Color.clear))
                    .overlay(Capsule().strokeBorder(on ? Color.clear : Color.secondary.opacity(0.35), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
                .help(on ? "Hide \(cat.label)" : "Show \(cat.label)")
            }
            if !compact { Spacer(minLength: 0) }
        }
    }
}

struct Logo: View {
    let item: NewsItem
    let data: Data?
    let size: CGFloat

    private var color: Color {
        item.categories.compactMap(NewsCategory.init(rawValue:)).first?.color ?? .gray
    }

    var body: some View {
        Group {
            if let data, let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: (item.logo ?? "").contains("ytimg") ? .fill : .fit)
                    .padding((item.logo ?? "").contains("ytimg") ? 0 : size * 0.14)
                    .background(Color.white)
            } else {
                Text(String((item.logoName ?? item.source).prefix(1)).uppercased())
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(color.opacity(0.16))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
    }
}

struct StoryRow: View {
    let item: NewsItem
    let logo: Data?
    let showSummary: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Logo(item: item, data: logo, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Text("\(item.source) · \(shortAgo(item.publishedDate))").lineLimit(1)
                    if item.isPrimary { Image(systemName: "checkmark.seal.fill") }
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                if showSummary, let summary = item.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Header: View {
    let entry: NewsEntry

    var body: some View {
        HStack(spacing: 6) {
            Text("Eosyn").font(.system(size: 13, weight: .bold))
            Spacer(minLength: 4)
            if entry.offline {
                Image(systemName: "wifi.slash").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            if let updated = entry.updated {
                Text(shortAgo(updated)).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
    }
}

struct EmptyMessage: View {
    let entry: NewsEntry

    var body: some View {
        Text(entry.enabled.isEmpty
             ? "Click a category above to turn it on."
             : (entry.updated == nil ? "Can't reach the news server yet." : "No stories in these categories right now."))
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SmallView: View {
    let entry: NewsEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Header(entry: entry)
            ToggleBar(enabled: entry.enabled, compact: true)
            if let item = entry.items.first {
                Logo(item: item, data: item.logo.flatMap { entry.logos[$0] }, size: 22)
                Text(item.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(3)
                Spacer(minLength: 0)
            } else {
                EmptyMessage(entry: entry)
            }
        }
        .widgetURL(entry.items.first?.link)
    }
}

struct ListStoriesView: View {
    let entry: NewsEntry
    let count: Int
    let showSummary: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Header(entry: entry)
            ToggleBar(enabled: entry.enabled, compact: false)
            if entry.items.isEmpty {
                EmptyMessage(entry: entry)
            } else {
                ForEach(entry.items.prefix(count)) { item in
                    let row = StoryRow(item: item, logo: item.logo.flatMap { entry.logos[$0] }, showSummary: showSummary)
                    if let link = item.link { Link(destination: link) { row } } else { row }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct EosynWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NewsEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallView(entry: entry)
        case .systemMedium:
            ListStoriesView(entry: entry, count: 2, showSummary: false)
        case .systemLarge:
            ListStoriesView(entry: entry, count: 5, showSummary: false)
        default:
            ListStoriesView(entry: entry, count: 5, showSummary: true)
        }
    }
}

// MARK: - Widget

struct EosynWidget: Widget {
    let kind = "EosynWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            EosynWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Eosyn AI News")
        .description("Daily AI news from trusted sources. Click the category buttons to switch them on or off.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}
