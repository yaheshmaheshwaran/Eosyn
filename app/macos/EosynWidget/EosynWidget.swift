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
        case .updates: return .dynamic(0x4F7A8C, 0x86AEC0)
        case .leaders: return .dynamic(0xA8761C, 0xDDAA4D)
        case .models: return .dynamic(0x627E4C, 0x9AB781)
        case .startups: return .dynamic(0xB95A3D, 0xE08A5E)
        case .podcasts: return .dynamic(0x7C5E8C, 0xB096C0)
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


// MARK: - Golden Hour palette (follows the Mac's light/dark setting)

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

enum Eos {
    static let text = Color.dynamic(0x3A2A1E, 0xF6EBDD)
    static let secondary = Color.dynamic(0x6B5646, 0xC4B09C)
    static let accent = Color.dynamic(0xB95A3D, 0xE08A5E)
    static let glassTint = Color.dynamic(0xFBF5EC, 0x1D1612)
    static let line = Color.dynamic(0xE3D5C2, 0x3A2D25)
}

// MARK: - Timeline

struct NewsEntry: TimelineEntry {
    let date: Date
    let items: [NewsItem]
    let updated: Date?
    let enabled: Set<String>
    let offline: Bool
    let logos: [String: Data]
    let today: Int        // stories in the last 24 hours (switched-on categories)
    let recent: Int       // of those, how many in the last 6 hours
    let bins: [Int]       // stories per 2-hour slice over the last 24 hours, oldest first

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
        logos: [:],
        today: 56, recent: 12, bins: [2, 3, 2, 5, 4, 3, 6, 4, 8, 5, 7, 7]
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
        let now = Date()
        var bins = Array(repeating: 0, count: 12)
        var today = 0
        var recent = 0
        for item in items {
            let age = now.timeIntervalSince(item.publishedDate)
            guard age >= 0, age < 24 * 3600 else { continue }
            today += 1
            if age < 6 * 3600 { recent += 1 }
            bins[11 - min(11, Int(age / 7200))] += 1
        }
        return NewsEntry(date: now, items: items, updated: feed.flatMap { parseISODate($0.generatedAt) },
                         enabled: enabled, offline: offline, logos: logos, today: today, recent: recent, bins: bins)
    }
}

// MARK: - Views

/// A thin wave through the values, like the cards in the app.
struct Wave: Shape {
    let values: [Int]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        let top = CGFloat(max(1, values.max() ?? 1))
        let dx = rect.width / CGFloat(values.count - 1)
        let points = values.enumerated().map { i, v in
            CGPoint(x: rect.minX + CGFloat(i) * dx, y: rect.maxY - 2 - CGFloat(v) / top * (rect.height - 4))
        }
        path.move(to: points[0])
        for i in 0..<(points.count - 1) {
            let mid = (points[i].x + points[i + 1].x) / 2
            path.addCurve(to: points[i + 1], control1: CGPoint(x: mid, y: points[i].y), control2: CGPoint(x: mid, y: points[i + 1].y))
        }
        return path
    }
}

/// The five category buttons. Clicking one switches it on or off right on the widget.
struct ToggleBar: View {
    let enabled: Set<String>
    let dotsOnly: Bool  // small widget: coloured dots instead of labelled chips

    var body: some View {
        HStack(spacing: dotsOnly ? 7 : 5) {
            ForEach(NewsCategory.allCases, id: \.self) { cat in
                let on = enabled.contains(cat.rawValue)
                Button(intent: ToggleCategoryIntent(category: cat.rawValue)) {
                    if dotsOnly {
                        Circle()
                            .fill(on ? cat.color : Color.clear)
                            .overlay(Circle().strokeBorder(on ? Color.clear : Eos.secondary.opacity(0.7), lineWidth: 1.2))
                            .frame(width: 15, height: 15)
                    } else {
                        HStack(spacing: 3) {
                            Image(systemName: cat.symbol).font(.system(size: 8.5, weight: .bold))
                            Text(cat.label).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                        }
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .foregroundStyle(on ? cat.color : Eos.secondary)
                        .background(Capsule().fill(on ? cat.color.opacity(0.17) : Color.clear))
                        .overlay(Capsule().strokeBorder(on ? Color.clear : Eos.secondary.opacity(0.45), lineWidth: 0.6))
                    }
                }
                .buttonStyle(.plain)
                .help(on ? "Hide \(cat.label)" : "Show \(cat.label)")
            }
            if !dotsOnly { Spacer(minLength: 0) }
        }
    }
}

/// The round glass arrow from the design.
struct Orb: View {
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            Circle().fill(
                RadialGradient(colors: [Color.white.opacity(0.85), Color.white.opacity(0.25)],
                               center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: size * 0.75))
            Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 0.8)
            Image(systemName: "arrow.up.right").font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(Eos.text)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.12), radius: 3, y: 1.5)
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
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
    }
}

struct StoryRow: View {
    let item: NewsItem
    let logo: Data?
    let showSummary: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Logo(item: item, data: logo, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Eos.text)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Text("\(item.source) · \(shortAgo(item.publishedDate))").lineLimit(1)
                    if item.isPrimary { Image(systemName: "checkmark.seal.fill").foregroundStyle(Eos.accent) }
                }
                .font(.system(size: 10))
                .foregroundStyle(Eos.secondary)
                if showSummary, let summary = item.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 11))
                        .foregroundStyle(Eos.secondary)
                        .lineLimit(3)
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TitleBlock: View {
    let entry: NewsEntry
    var showCount = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(Date(), format: .dateTime.weekday(.wide).day().month(.wide))
                if showCount { Text("· \(entry.items.count) stories") }
                if entry.offline { Image(systemName: "wifi.slash") }
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Eos.secondary)
            Text("Today in AI").font(.system(size: 16, weight: .bold)).foregroundStyle(Eos.text)
        }
    }
}

struct EmptyMessage: View {
    let entry: NewsEntry

    var body: some View {
        Text(entry.enabled.isEmpty
             ? "Click a category to turn it on."
             : (entry.updated == nil ? "Can't reach the news server yet." : "No stories in these categories right now."))
            .font(.system(size: 11))
            .foregroundStyle(Eos.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Small: today's count with a mini chart, and the five category dots.
struct SmallView: View {
    let entry: NewsEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("Today\nin AI").font(.system(size: 13, weight: .semibold)).foregroundStyle(Eos.text).lineSpacing(0)
                Spacer()
                Orb(size: 32)
            }
            Spacer(minLength: 6)
            ToggleBar(enabled: entry.enabled, dotsOnly: true)
            Spacer(minLength: 6)
            HStack(alignment: .bottom, spacing: 0) {
                Text("\(entry.today)").font(.system(size: 34, weight: .medium)).foregroundStyle(Eos.text).monospacedDigit()
                Text("+\(entry.recent)").font(.system(size: 11)).foregroundStyle(Eos.secondary).padding(.bottom, 22).padding(.leading, 2)
                Spacer(minLength: 4)
                Wave(values: entry.bins)
                    .stroke(Eos.text.opacity(0.6), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                    .frame(width: 52, height: 26)
                    .padding(.bottom, 6)
            }
        }
        .widgetURL(entry.items.first?.link)
    }
}

struct ListStoriesView: View {
    let entry: NewsEntry
    let count: Int
    let compactHeader: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if compactHeader {
                HStack {
                    Text("Eosyn").font(.system(size: 13, weight: .bold)).foregroundStyle(Eos.text)
                    Spacer()
                    if let updated = entry.updated {
                        Text("Updated \(shortAgo(updated))").font(.system(size: 10)).foregroundStyle(Eos.secondary)
                    }
                }
            } else {
                HStack(alignment: .top) { TitleBlock(entry: entry); Spacer(); Orb() }
            }
            ToggleBar(enabled: entry.enabled, dotsOnly: false)
            if entry.items.isEmpty {
                EmptyMessage(entry: entry)
            } else {
                ForEach(entry.items.prefix(count)) { item in
                    let row = StoryRow(item: item, logo: item.logo.flatMap { entry.logos[$0] }, showSummary: false)
                    if let link = item.link { Link(destination: link) { row } } else { row }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Extra large: header with the category chips, then two columns of stories with summaries.
struct ExtraLargeView: View {
    let entry: NewsEntry

    var body: some View {
        let items = Array(entry.items.prefix(6))
        let left = items.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        let right = items.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                TitleBlock(entry: entry, showCount: true)
                Spacer()
                ToggleBar(enabled: entry.enabled, dotsOnly: false).fixedSize()
                Orb()
            }
            if items.isEmpty {
                EmptyMessage(entry: entry)
            } else {
                HStack(alignment: .top, spacing: 22) {
                    column(left)
                    column(right)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func column(_ items: [NewsItem]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(items) { item in
                let row = StoryRow(item: item, logo: item.logo.flatMap { entry.logos[$0] }, showSummary: true)
                if let link = item.link { Link(destination: link) { row } } else { row }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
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
            ListStoriesView(entry: entry, count: 2, compactHeader: true)
        case .systemLarge:
            ListStoriesView(entry: entry, count: 5, compactHeader: false)
        default:
            ExtraLargeView(entry: entry)
        }
    }
}

/// Soft frosted glass with a warm tint: the desktop shows through, text stays readable.
struct GlassBackground: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Eos.glassTint.opacity(0.58)
            LinearGradient(colors: [Color.white.opacity(0.10), Color.clear], startPoint: .top, endPoint: .center)
        }
    }
}

// MARK: - Widget

struct EosynWidget: Widget {
    let kind = "EosynWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            EosynWidgetView(entry: entry)
                .containerBackground(for: .widget) { GlassBackground() }
        }
        .configurationDisplayName("Eosyn AI News")
        .description("Daily AI news from trusted sources. Click the category buttons to switch them on or off.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}
