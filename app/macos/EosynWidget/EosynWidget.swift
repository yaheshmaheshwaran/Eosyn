//  EosynWidget.swift
//  Eosyn — daily AI news on the macOS desktop.
//
//  The widget downloads news.json (published by the GitHub Actions pipeline)
//  by itself, so it stays fresh even when the Eosyn app is closed.
//  The five category buttons on the widget switch categories on and off with one click.

import AppIntents
import AppKit
import CoreImage
import CryptoKit
import ImageIO
import OSLog
import SwiftUI
import WidgetKit

private let newsURL = URL(string: "https://yaheshmaheshwaran.github.io/Eosyn/news.json")!
private let refreshInterval: TimeInterval = 30 * 60
private let quickCacheAge: TimeInterval = 10 * 60  // after a toggle, reuse news this fresh instead of downloading
private let glideInterval: TimeInterval = 5 * 60   // how often the background gradient moves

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
    var image: String? = nil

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
        case .leaders: return "person.fill"
        case .models: return "cube"
        case .startups: return "chart.line.uptrend.xyaxis"
        case .podcasts: return "mic.fill"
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
    private static let clicksKey = "eosyn.widget.clicks"

    static var enabled: Set<String> {
        if let saved = UserDefaults.standard.array(forKey: key) as? [String] { return Set(saved) }
        return Set(NewsCategory.allCases.map(\.rawValue))
    }

    /// How many times a category was clicked. Each click moves the gradient on.
    static var clicks: Int { UserDefaults.standard.integer(forKey: clicksKey) }

    static func toggle(_ category: String) {
        var set = enabled
        if set.contains(category) { set.remove(category) } else { set.insert(category) }
        UserDefaults.standard.set(Array(set), forKey: key)
        UserDefaults.standard.set((clicks + 1) % 4, forKey: clicksKey)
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

    static var hasCopy: Bool { UserDefaults.standard.data(forKey: cacheKey) != nil }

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

/// The lead story's photo, shrunk and cropped to the size it is shown at, because
/// widgets have little memory. The last few are kept on disk for offline use.
enum PhotoStore {
    private static let maxCached = 8
    private static let maxPixels = 1000

    private static var folder: URL {
        URL.cachesDirectory.appending(path: "eosyn.widget.photos", directoryHint: .isDirectory)
    }

    /// JPEG data filling `size` (in points, drawn at 2x), or nil when there is no usable photo.
    static func photo(for address: String, filling size: CGSize, gray: Bool = false) async -> Data? {
        guard let url = URL(string: address), url.scheme == "https" else { return nil }
        let name = SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
        let file = folder.appending(path: name + ".jpg")
        if !FileManager.default.fileExists(atPath: file.path) { await download(url, to: file) }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        // YouTube's 4:3 thumbnails have black bars above and below the 16:9 picture.
        let video = address.contains("ytimg")
        return crop(image, to: CGSize(width: size.width * 2, height: size.height * 2), trimBars: video, gray: gray)
    }

    /// The same picture without colour, for the Faded look.
    static func gray(_ data: Data) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return data }
        return draw(image, width: image.width, height: image.height, gray: true) ?? data
    }

    private static func download(_ url: URL, to file: URL) async {
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        guard let (temp, response) = try? await URLSession.shared.download(for: request) else { return }
        defer { try? FileManager.default.removeItem(at: temp) }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixels]
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let source = CGImageSourceCreateWithURL(temp as CFURL, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let data = jpeg(small) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        removeOldPhotos()
    }

    private static func removeOldPhotos() {
        let key = URLResourceKey.contentModificationDateKey
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [key]) else { return }
        func age(_ f: URL) -> Date { (try? f.resourceValues(forKeys: [key]).contentModificationDate) ?? .distantPast }
        for old in files.sorted(by: { age($0) > age($1) }).dropFirst(maxCached) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    private static func crop(_ image: CGImage, to target: CGSize, trimBars: Bool, gray: Bool) -> Data? {
        var area = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        if trimBars, area.width / area.height < 1.5 {
            area = area.insetBy(dx: 0, dy: (area.height - area.width * 9 / 16) / 2)
        }
        let aspect = target.width / target.height
        if area.width / area.height > aspect {
            area = area.insetBy(dx: (area.width - area.height * aspect) / 2, dy: 0)
        } else {
            area = area.insetBy(dx: 0, dy: (area.height - area.width / aspect) / 2)
        }
        guard let cut = image.cropping(to: area.integral) else { return nil }
        let scale = min(1, target.width / CGFloat(cut.width))
        let width = max(1, Int(CGFloat(cut.width) * scale)), height = max(1, Int(CGFloat(cut.height) * scale))
        return draw(cut, width: width, height: height, gray: gray)
    }

    private static func draw(_ image: CGImage, width: Int, height: Int, gray: Bool) -> Data? {
        let space = CGColorSpace(name: gray ? CGColorSpace.genericGrayGamma2_2 : CGColorSpace.sRGB)!
        let info = gray ? CGImageAlphaInfo.none : .noneSkipLast
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: info.rawValue) else { return nil }
        let area = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(gray: 1, alpha: 1))  // see-through logos sit on white
        context.fill(area)
        context.interpolationQuality = .high
        context.draw(image, in: area)
        return context.makeImage().flatMap(jpeg)
    }

    private static func jpeg(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.85])
    }
}

/// A blurred copy of the desktop picture, used as frosted glass.
///
/// In its normal style macOS draws a solid plate behind every widget, so a widget can't show the
/// real desktop through itself. This imitates glass: it blurs the part of the wallpaper where
/// widgets usually sit (the left side). The small copy stays inside the widget's own folder.
struct Backdrop {
    let image: Data
    let rows: [ClosedRange<Double>]  // darkest to brightest in each strip, top to bottom: 0 is black, 1 is white

    private static let context = CIContext()

    /// Nil when the wallpaper is a video or the widget isn't allowed to read it.
    static func current(gray: Bool, aspect: CGFloat) async -> Backdrop? {
        let url = await MainActor.run { NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) } }
        guard let url else { return nil }
        // Each desktop (Space) can have its own wallpaper, and macOS keeps widgets out of folders such as
        // Downloads. A copy with the same name in Pictures is used when the original can't be read.
        guard let picture = read(url) ?? read(pictures.appending(path: url.lastPathComponent)) else {
            log.notice("Wallpaper can't be read; using a plain background")
            return nil
        }
        return make(from: picture, gray: gray, aspect: aspect)
    }

    private static let log = Logger(subsystem: "io.github.yaheshmaheshwaran.eosyn", category: "widget")

    /// The user's own Pictures folder (the usual functions give the widget's private folder instead).
    private static var pictures: URL {
        let home = getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(filePath: home, directoryHint: .isDirectory).appending(path: "Pictures", directoryHint: .isDirectory)
    }

    private static func read(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 1200]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func make(from picture: CGImage, gray: Bool, aspect: CGFloat) -> Backdrop? {
        var part = CGRect(x: 0, y: 0, width: CGFloat(picture.width) * 0.45, height: CGFloat(picture.height) * 0.8)
        if part.width / part.height > aspect {
            part = part.insetBy(dx: (part.width - part.height * aspect) / 2, dy: 0)
        } else {
            part = part.insetBy(dx: 0, dy: (part.height - part.width / aspect) / 2)
        }
        guard let cut = picture.cropping(to: part.integral) else { return nil }
        let scale = 360 / CGFloat(cut.width)
        let small = CIImage(cgImage: cut).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 22])
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: gray ? 0 : 1.35])
            .cropped(to: small.extent)
        guard let result = context.createCGImage(blurred, from: small.extent.integral.insetBy(dx: 1, dy: 1)),
              let data = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:]) else { return nil }
        return Backdrop(image: data, rows: brightness(of: result))
    }

    private static func brightness(of image: CGImage) -> [ClosedRange<Double>] {
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let small = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            small?.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        let values = stride(from: 0, to: pixels.count, by: 4).map { i in
            (0.2126 * Double(pixels[i]) + 0.7152 * Double(pixels[i + 1]) + 0.0722 * Double(pixels[i + 2])) / 255
        }
        return stride(from: 0, to: values.count, by: side).map { start in
            let row = values[start..<(start + side)]
            return row.min()!...row.max()!
        }
    }
}

// MARK: - Settings (right-click the widget, then Edit Widget)

enum WidgetAppearance: String, CaseIterable {
    case automatic = "Automatic", light = "Light", dark = "Dark", faded = "Faded"

    /// Accepts any letter case; anything unknown follows the Mac's own light or dark setting.
    init(saved: String) {
        self = Self.allCases.first { $0.rawValue.caseInsensitiveCompare(saved) == .orderedSame } ?? .automatic
    }
}

struct AppearanceOptions: DynamicOptionsProvider {
    func results() async throws -> [String] { WidgetAppearance.allCases.map(\.rawValue) }
    func defaultResult() async -> String? { WidgetAppearance.automatic.rawValue }
}

struct EosynWidgetSettings: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Eosyn AI News" }
    static var description: IntentDescription { "Choose how the widget looks." }

    // Saved as text on purpose: on macOS 27.2 a choice saved as an AppEnum never reached the widget
    // ("a caseDisplayRepresentations entry was not found"), so every mode came back as Automatic.
    @Parameter(title: "Appearance", optionsProvider: AppearanceOptions())
    var appearance: String?

    var look: WidgetAppearance { WidgetAppearance(saved: appearance ?? "") }

    init() {}
}

// MARK: - Graphite on frosted glass

/// The widget's colours. Small text stays close to full ink so it reads over any wallpaper.
struct Look: Equatable {
    var ink, ink2, onInk, line: Color
    var tintTop = Color.clear, tintBottom = Color.clear   // the glass tint over the blurred wallpaper
    var plateTop = 0.0, plateBottom = 0.0   // brightness of that tint, 0 to 1
    var limit = 0.0             // text stays readable while the glass is darker (dark) or lighter (light) than this
    var shine = 0.0             // strength of the highlight along the top
    var lightA = Color.clear, lightB = Color.clear   // the two soft lights of the Mist gradient
    var isDark = false
    var gray = false            // Faded: the photo (already made grey) is also softened
    var system = false          // macOS is recolouring the widget itself, so draw only shapes and text

    static let light = Look(ink: Color(hex: 0x1D1D1F), ink2: Color(hex: 0x26262A), onInk: .white, line: .black.opacity(0.14),
                            tintTop: Color(hex: 0xF9F9FB), tintBottom: Color(hex: 0xEAEAEE), plateTop: 0.976, plateBottom: 0.918, limit: 0.59, shine: 0.3,
                            lightA: .white.opacity(0.35), lightB: Color(hex: 0x969EAE).opacity(0.16))
    static let dark = Look(ink: Color(hex: 0xF4F4F6), ink2: Color(hex: 0xEFEFF2), onInk: Color(hex: 0x1D1D1F), line: .white.opacity(0.16),
                           tintTop: Color(hex: 0x28282C), tintBottom: Color(hex: 0x141417), plateTop: 0.158, plateBottom: 0.08, limit: 0.385, shine: 0.1,
                           lightA: Color(hex: 0x969EAC).opacity(0.14), lightB: .black.opacity(0.2), isDark: true)
    static let faded = Look(ink: Color(hex: 0x121214), ink2: Color(hex: 0x1C1C20), onInk: .white, line: .black.opacity(0.18),
                            tintTop: Color(hex: 0xE6E6E8), tintBottom: Color(hex: 0xD6D6DA), plateTop: 0.902, plateBottom: 0.84, limit: 0.57, shine: 0.2,
                            lightA: .white.opacity(0.3), lightB: Color(hex: 0x9E9E9E).opacity(0.16), gray: true)
    /// When macOS tints desktop widgets it supplies real glass and keeps only brightness, so everything is white.
    static let systemTinted = Look(ink: .white, ink2: .white.opacity(0.85), onInk: .white, line: .white.opacity(0.25), system: true)

    /// How strong the tint must be: light, unless the wallpaper would make the words hard to read.
    func tint(over backdrop: Backdrop?) -> Double {
        guard let backdrop else { return 1 }  // no picture: a plain plate
        let last = Double(max(1, backdrop.rows.count - 1))
        let needed = backdrop.rows.enumerated().map { index, row -> Double in
            let y = Double(index) / last
            let plate = plateTop + (plateBottom - plateTop) * y
            // The highlight brightens the upper half, so dark glass has less room there.
            let edge = isDark && y < 0.5 ? limit - shine * 0.6 : limit
            let worst = isDark ? row.upperBound : row.lowerBound
            guard isDark ? worst > edge : worst < edge else { return 0 }
            return (worst - edge) / (worst - plate)
        }
        return min(0.95, max(0.42, needed.max() ?? 0))
    }

    static func pick(_ appearance: WidgetAppearance, scheme: ColorScheme, mode: WidgetRenderingMode) -> Look {
        guard mode == .fullColor else { return .systemTinted }
        switch appearance {
        case .automatic: return scheme == .dark ? .dark : .light
        case .light: return .light
        case .dark: return .dark
        case .faded: return .faded
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look.light }

extension EnvironmentValues {
    var look: Look {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

/// Frosted glass: the blurred wallpaper under a light Graphite tint, with a soft highlight along the top.
/// When macOS tints widgets it swaps this for real Liquid Glass.
struct FrostedGlass: View {
    let look: Look
    let backdrop: Backdrop?

    var body: some View {
        let tint = look.tint(over: backdrop)
        ZStack {
            if let backdrop, let image = NSImage(data: backdrop.image) {
                Color.clear.overlay { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill) }.clipped()
            }
            LinearGradient(colors: [look.tintTop, look.tintBottom], startPoint: .top, endPoint: .bottom).opacity(tint)
            LinearGradient(colors: [.white.opacity(look.shine), .white.opacity(0)],
                           startPoint: .topLeading, endPoint: UnitPoint(x: 0.5, y: 0.45))
        }
    }
}

/// Two soft lights on the glass. macOS animates a widget only when it redraws,
/// so the lights glide to their next place on each timeline entry and after each click.
struct MistBackground: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let phase: Int

    // Where each light sits, as a share of its own size.
    private static let spotsA: [CGPoint] = [.init(x: -0.38, y: -0.24), .init(x: -0.08, y: -0.34), .init(x: 0.30, y: -0.20), .init(x: -0.04, y: 0.18)]
    private static let spotsB: [CGPoint] = [.init(x: 0.38, y: 0.26), .init(x: 0.10, y: 0.36), .init(x: -0.32, y: 0.24), .init(x: 0.06, y: -0.26)]

    var body: some View {
        GeometryReader { box in
            ZStack {
                light(look.lightA, at: Self.spotsA[phase % 4], in: box.size)
                light(look.lightB, at: Self.spotsB[phase % 4], in: box.size)
            }
            .frame(width: box.size.width, height: box.size.height)
            .clipped()
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 2), value: phase)
        .accessibilityHidden(true)
    }

    private func light(_ color: Color, at spot: CGPoint, in size: CGSize) -> some View {
        let width = size.width * 1.2, height = width / 1.25
        return EllipticalGradient(colors: [color, color.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: width, height: height)
            .offset(x: spot.x * width, y: spot.y * height)
    }
}

// MARK: - Timeline

struct NewsEntry: TimelineEntry {
    var date: Date
    let items: [NewsItem]      // the lead story first
    let updated: Date?
    let enabled: Set<String>
    let offline: Bool
    let logos: [String: Data]
    let today: Int             // stories in the last 24 hours (switched-on categories)
    var photo: Data?           // the lead story's photo
    var appearance = WidgetAppearance.automatic
    var backdrop: Backdrop?    // the blurred wallpaper
    var phase = 0              // where the gradient's lights are

    static let sample: NewsEntry = {
        func hoursAgo(_ h: Double) -> String { ISO8601DateFormatter().string(from: Date().addingTimeInterval(-h * 3600)) }
        func story(_ id: String, _ title: String, _ source: String, _ hours: Double) -> NewsItem {
            NewsItem(id: id, title: title, url: "https://github.com/yaheshmaheshwaran/Eosyn", source: source, trust: "press",
                     published: hoursAgo(hours), categories: ["updates"], summary: nil, logo: nil, logoName: source)
        }
        return NewsEntry(date: Date(), items: [
            story("1", "Your daily AI news, gathered from trusted sources", "Eosyn", 1),
            story("2", "New models and what they can do", "Models", 2),
            story("3", "What AI leaders are saying today", "Leaders", 3),
            story("4", "Start-ups, funding and launches", "Startups", 5),
            story("5", "The latest AI podcast episodes", "Podcasts", 8),
            story("6", "Updates from the big AI labs", "Updates", 9),
        ], updated: Date(), enabled: Set(NewsCategory.allCases.map(\.rawValue)), offline: false, logos: [:], today: 6)
    }()
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NewsEntry { .sample }

    func snapshot(for settings: EosynWidgetSettings, in context: Context) async -> NewsEntry {
        if context.isPreview, !NewsStore.hasCopy { return .sample }
        return await makeEntry(settings, context.family)
    }

    func timeline(for settings: EosynWidgetSettings, in context: Context) async -> Timeline<NewsEntry> {
        let first = await makeEntry(settings, context.family)
        let end = first.date.addingTimeInterval(refreshInterval)
        // One entry now, then one at each 5-minute mark until the next download:
        // the gradient glides and the story ages stay right.
        var entries = [first]
        var next = Date(timeIntervalSince1970: (floor(first.date.timeIntervalSince1970 / glideInterval) + 1) * glideInterval)
        while next < end {
            var entry = first
            entry.date = next
            entry.phase = Self.phase(at: next)
            entries.append(entry)
            next += glideInterval
        }
        return Timeline(entries: entries, policy: .after(end))
    }

    /// Moves on by one every 5 minutes and with every category click.
    static func phase(at date: Date) -> Int {
        Int(date.timeIntervalSince1970 / glideInterval) + WidgetToggles.clicks
    }

    private func makeEntry(_ settings: EosynWidgetSettings, _ family: WidgetFamily) async -> NewsEntry {
        let enabled = WidgetToggles.enabled
        let (feed, offline) = await NewsStore.load(preferCacheYoungerThan: quickCacheAge)
        let matching = (feed?.items ?? []).filter { !Set($0.categories).isDisjoint(with: enabled) }
        let items = Self.leadFirst(matching)
        let gray = settings.look == .faded
        async let logos = LogoStore.images(for: items.dropFirst().prefix(family.listCount).compactMap(\.logo))
        var photo: Data?
        if let address = items.first?.image { photo = await PhotoStore.photo(for: address, filling: family.photoSize, gray: gray) }
        let backdrop = await Backdrop.current(gray: gray, aspect: family.aspect)
        let now = Date()
        let today = items.filter { (0..<(24 * 3600)).contains(now.timeIntervalSince($0.publishedDate)) }.count
        return NewsEntry(date: now, items: items, updated: feed.flatMap { parseISODate($0.generatedAt) },
                         enabled: enabled, offline: offline, logos: gray ? await logos.mapValues(PhotoStore.gray) : await logos, today: today, photo: photo,
                         appearance: settings.look, backdrop: backdrop, phase: Self.phase(at: now))
    }

    /// Same rule as the app's front page: lead with a story that has a photo, a podcast only if nothing else does.
    static func leadFirst(_ items: [NewsItem]) -> [NewsItem] {
        func hasPhoto(_ i: NewsItem) -> Bool { !(i.image ?? "").isEmpty }
        guard let lead = items.firstIndex(where: { hasPhoto($0) && !$0.categories.contains("podcasts") })
                ?? items.firstIndex(where: hasPhoto) else { return items }
        var sorted = items
        sorted.insert(sorted.remove(at: lead), at: 0)
        return sorted
    }
}

extension WidgetFamily {
    /// Stories listed under or beside the lead.
    var listCount: Int {
        switch self {
        case .systemLarge: return 3  // 2 when the lead has a photo
        case .systemExtraLarge: return 5
        default: return 0
        }
    }

    /// Width compared with height.
    var aspect: CGFloat { self == .systemSmall || self == .systemLarge ? 1 : 2.07 }

    /// The lead photo's size in points.
    var photoSize: CGSize {
        switch self {
        case .systemSmall: return CGSize(width: 142, height: 74)
        case .systemMedium: return CGSize(width: 142, height: 142)
        case .systemLarge: return CGSize(width: 332, height: 160)
        default: return CGSize(width: 379, height: 210)
        }
    }
}

// MARK: - Views

/// The five category buttons. Clicking one switches it on or off right on the widget.
struct ToggleBar: View {
    @Environment(\.look) private var look
    let enabled: Set<String>
    var labels = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(NewsCategory.allCases, id: \.self) { cat in
                let on = enabled.contains(cat.rawValue)
                Button(intent: ToggleCategoryIntent(category: cat.rawValue)) {
                    HStack(spacing: 4) {
                        Image(systemName: cat.symbol).font(.system(size: 9.5, weight: .bold))
                        if labels { Text(cat.label).font(.system(size: 11, weight: .semibold)).fixedSize() }
                    }
                    .padding(.horizontal, labels ? 9 : 0)
                    .frame(width: labels ? nil : 22, height: 22)
                    .foregroundStyle(on ? look.onInk : look.ink2)
                    .background(Capsule().fill(fill(on)))
                    .overlay(RoundedRectangle(cornerRadius: 10.5).inset(by: 0.5).stroke(on ? Color.clear : look.ink2.opacity(0.35), lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(on ? "Hide \(cat.label)" : "Show \(cat.label)")
                .accessibilityLabel(cat.label)
                .accessibilityValue(on ? "On" : "Off")
            }
        }
    }

    private func fill(_ on: Bool) -> Color {
        if look.system { return on ? .white.opacity(0.3) : .clear }
        return on ? look.ink : look.ink.opacity(0.08)
    }
}

/// A picture that keeps its own colours when macOS tints widgets (macOS 15 and later).
struct Picture: View {
    let image: NSImage

    var body: some View {
        Group {
            if #available(macOS 15.0, *) {
                Image(nsImage: image).resizable().widgetAccentedRenderingMode(.fullColor)
            } else {
                Image(nsImage: image).resizable()
            }
        }
    }
}

struct LeadPhoto: View {
    @Environment(\.look) private var look
    let image: NSImage
    var height: CGFloat = .infinity  // at most; it shrinks when the words need the room (sizes differ between Macs)

    var body: some View {
        // The frame decides the size; the picture fills it and is cut to fit.
        Color.clear
            .overlay { Picture(image: image).aspectRatio(contentMode: .fill).opacity(look.gray ? 0.8 : 1) }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(minHeight: 50, maxHeight: height)
            .accessibilityHidden(true)
    }
}

struct Logo: View {
    @Environment(\.look) private var look
    let item: NewsItem
    let data: Data?
    private let size: CGFloat = 26

    var body: some View {
        let video = (item.logo ?? "").contains("ytimg")
        Group {
            if let data, let image = NSImage(data: data) {
                Picture(image: image)
                    .aspectRatio(contentMode: video ? .fill : .fit)
                    .padding(video || look.system ? 0 : size * 0.14)
                    .frame(width: size, height: size)
                    .background(look.system ? Color.white.opacity(0.3) : .white)
            } else {
                Text(String((item.logoName ?? item.source).prefix(1)).uppercased())
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(look.system ? .white : Color(hex: 0x444444))
                    .frame(width: size, height: size)
                    .background(look.system ? Color.white.opacity(0.2) : .white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct Headline: View {
    @Environment(\.look) private var look
    let text: String
    let size: CGFloat
    let lines: Int

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(look.ink)
            .lineLimit(lines)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Source and age.
struct Meta: View {
    @Environment(\.look) private var look
    let item: NewsItem
    let now: Date

    var body: some View {
        HStack(spacing: 5) {
            Text(item.source).fontWeight(.semibold)
            Text(shortAgo(item.publishedDate, now: now)).fixedSize()
        }
        .font(.system(size: 11))
        .foregroundStyle(look.ink2)
        .lineLimit(1)
    }
}

struct StoryLink<Content: View>: View {
    let item: NewsItem
    @ViewBuilder let content: Content

    var body: some View {
        if let link = item.link { Link(destination: link) { content } } else { content }
    }
}

struct StoryRow: View {
    let item: NewsItem
    let logo: Data?
    let lines: Int
    let now: Date

    var body: some View {
        StoryLink(item: item) {
            HStack(alignment: .top, spacing: 10) {
                Logo(item: item, data: logo).zIndex(1)
                VStack(alignment: .leading, spacing: 0) {
                    Headline(text: item.title, size: 12.5, lines: lines)
                    Meta(item: item, now: now)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
    }
}

struct Rule: View {
    @Environment(\.look) private var look
    var body: some View { look.line.frame(height: 0.5).frame(maxWidth: .infinity) }
}

struct TitleBar: View {
    @Environment(\.look) private var look
    let entry: NewsEntry
    var labels = false

    var body: some View {
        HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("Today in AI").font(.system(size: 15, weight: .bold)).foregroundStyle(look.ink)
                Group {
                    if entry.offline {
                        Label("Offline", systemImage: "wifi.slash").labelStyle(.titleAndIcon)
                    } else {
                        Text("\(entry.today) new")
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(look.ink2)
            }
            .fixedSize()
            Spacer(minLength: 0)
            ToggleBar(enabled: entry.enabled, labels: labels).fixedSize()
        }
    }
}

struct EmptyMessage: View {
    @Environment(\.look) private var look
    let entry: NewsEntry

    var body: some View {
        VStack(spacing: 14) {
            Text(message)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(look.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ToggleBar(enabled: entry.enabled)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var message: String {
        if entry.enabled.isEmpty { return "All categories are off.\nTurn one on." }
        return entry.updated == nil ? "Can’t reach the news server yet." : "No stories in these categories right now."
    }
}

/// The front page in each size: the lead story with its photo, then more stories when there is room.
struct FrontPage: View {
    let entry: NewsEntry
    let family: WidgetFamily

    var body: some View {
        if let lead = entry.items.first {
            switch family {
            case .systemSmall: small(lead)
            case .systemMedium: medium(lead)
            case .systemLarge: large(lead)
            default: extraLarge(lead)
            }
        } else {
            EmptyMessage(entry: entry)
        }
    }

    private var photo: NSImage? { entry.photo.flatMap(NSImage.init(data:)) }

    private func small(_ lead: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo {
                LeadPhoto(image: photo, height: 74).padding(.bottom, 7).zIndex(1).layoutPriority(1)
                Headline(text: lead.title, size: 12.5, lines: 2)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Meta(item: lead, now: entry.date)
                    Headline(text: lead.title, size: 13.5, lines: 5)
                }
            }
            Spacer(minLength: 4)
            ToggleBar(enabled: entry.enabled).zIndex(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(lead.link)  // small widgets open one link
    }

    private func medium(_ lead: NewsItem) -> some View {
        HStack(spacing: 14) {
            if let photo {
                StoryLink(item: lead) { LeadPhoto(image: photo).aspectRatio(1, contentMode: .fit) }.zIndex(1)
            }
            VStack(alignment: .leading, spacing: 0) {
                StoryLink(item: lead) {
                    VStack(alignment: .leading, spacing: 3) {
                        Meta(item: lead, now: entry.date)
                        Headline(text: lead.title, size: 15, lines: 4)
                    }
                }
                Spacer(minLength: 4)
                ToggleBar(enabled: entry.enabled).zIndex(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func large(_ lead: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TitleBar(entry: entry).padding(.bottom, 11)
            StoryLink(item: lead) {
                VStack(alignment: .leading, spacing: 0) {
                    if let photo { LeadPhoto(image: photo, height: 160).padding(.bottom, 9).zIndex(1).layoutPriority(1) }
                    VStack(alignment: .leading, spacing: 1) {
                        Headline(text: lead.title, size: photo == nil ? 19 : 15, lines: photo == nil ? 4 : 2)
                        Meta(item: lead, now: entry.date)
                    }
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 9)
            // Without a photo there is room for more stories.
            rows(photo == nil ? 3 : 2, lines: 1, ruleFirst: true)
        }
    }

    private func extraLarge(_ lead: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            TitleBar(entry: entry, labels: true)
            GeometryReader { box in
                HStack(alignment: .top, spacing: 24) {
                    StoryLink(item: lead) {
                        VStack(alignment: .leading, spacing: 0) {
                            if let photo { LeadPhoto(image: photo, height: 210).padding(.bottom, 10).zIndex(1).layoutPriority(1) }
                            VStack(alignment: .leading, spacing: 3) {
                                Headline(text: lead.title, size: photo == nil ? 26 : 19, lines: photo == nil ? 6 : 3)
                                Meta(item: lead, now: entry.date)
                            }
                        }
                    }
                    .frame(width: (box.size.width - 24) * 0.541, alignment: .topLeading)
                    // As many whole stories as fit: long headlines take two lines.
                    ViewThatFits(in: .vertical) {
                        rows(5, lines: 2)
                        rows(4, lines: 2)
                        rows(3, lines: 2)
                    }
                }
            }
        }
    }

    private func rows(_ count: Int, lines: Int, ruleFirst: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(entry.items.dropFirst().prefix(count).enumerated()), id: \.element.id) { index, item in
                if index > 0 || ruleFirst { Rule() }
                StoryRow(item: item, logo: item.logo.flatMap { entry.logos[$0] }, lines: lines, now: entry.date)
            }
        }
    }
}

/// The whole widget in one look: glass, gradient and front page.
struct WidgetPage: View {
    let entry: NewsEntry
    let family: WidgetFamily
    let look: Look

    var body: some View {
        FrontPage(entry: entry, family: family)
            .padding(14)
            .padding(.horizontal, family == .systemSmall ? 0 : 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background { MistBackground(phase: entry.phase) }
            .environment(\.look, look)
    }
}

struct EosynWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode
    let entry: NewsEntry

    var body: some View {
        let look = Look.pick(entry.appearance, scheme: scheme, mode: mode)
        WidgetPage(entry: entry, family: family, look: look)
            .containerBackground(for: .widget) { FrostedGlass(look: look, backdrop: entry.backdrop) }
    }
}

// MARK: - Widget

struct EosynWidget: Widget {
    // Renamed so macOS treats the redesigned widget as new (no old cached copies). It must change
    // again if the type of configuration below ever does: macOS remembers the type by this name.
    let kind = "EosynFrontPageWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: EosynWidgetSettings.self, provider: Provider()) { entry in
            EosynWidgetView(entry: entry)
        }
        .configurationDisplayName("Eosyn AI News")
        .description("Daily AI news from trusted sources. Click the category buttons to switch them on or off.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()  // the gradient reaches the edges; the page adds its own margins
    }
}
