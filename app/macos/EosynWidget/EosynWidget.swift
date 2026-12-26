//  EosynWidget.swift
//  Eosyn — daily AI news on the macOS desktop.
//
//  The widget downloads news.json (published by the GitHub Actions pipeline)
//  by itself, so it stays fresh even when the Eosyn app is closed.
//  The five category buttons on the widget switch categories on and off with one click.
//  The lead story is a slide: arrows move through the news, and it moves on by itself.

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
private let slideInterval: TimeInterval = 5 * 60   // how often the widget slides to the next story by itself
private let maxSlides = 8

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

    /// The start of the summary on one line, or nil when the story has none. No widget shows more than this.
    var brief: String? {
        let words = (summary ?? "").prefix(400).split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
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
    DateReader.plain.date(from: s) ?? DateReader.withFraction.date(from: s)
}

/// Kept for reuse: making a date formatter is slow, and every redraw reads many dates.
private enum DateReader {
    static let plain = make([.withInternetDateTime])
    static let withFraction = make([.withInternetDateTime, .withFractionalSeconds])

    private static func make(_ options: ISO8601DateFormatter.Options) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = options
        return formatter
    }
}

func shortAgo(_ date: Date, now: Date = Date()) -> String {
    let minutes = Int(now.timeIntervalSince(date) / 60)
    if minutes < 1 { return "now" }
    if minutes < 60 { return "\(minutes)m" }
    let hours = minutes / 60
    if hours < 48 { return "\(hours)h" }
    return "\(hours / 24)d"
}

// MARK: - Fast clicks

/// After a click macOS redraws every size of the widget, one after another, and the click shows only
/// when its turn is done. So right after a click each size draws just the slide it is on, from what is
/// already saved; the later slides and any downloads follow a little later.
enum LastClick {
    private static let key = "eosyn.widget.lastClick"
    private static let window: TimeInterval = 6

    static func save() { UserDefaults.standard.set(Date(), forKey: key) }

    static var isRecent: Bool {
        guard let last = UserDefaults.standard.object(forKey: key) as? Date else { return false }
        return (0..<window).contains(Date().timeIntervalSince(last))
    }

    /// When to fetch what a fast redraw left out.
    static var followUp: Date { Date().addingTimeInterval(window + 2) }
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
        LastClick.save()
        return .result()  // WidgetKit redraws the widget after this
    }
}

// MARK: - Slides

/// Where one widget size is in the slides, saved so that a refresh doesn't lose the place.
struct SlidePlace: Codable, Equatable {
    var lead: String      // the first slide's story; when the news brings a new one, start again
    var story: String     // the story `steps` counts from
    var steps = 0
    var since: Date       // when it got there; it moves on every `slideInterval` after this
    var forward = true    // which way the last click went

    private static func key(_ size: String) -> String { "eosyn.widget.slide." + size }

    static func saved(for size: String) -> SlidePlace? {
        UserDefaults.standard.data(forKey: key(size)).flatMap { try? JSONDecoder().decode(SlidePlace.self, from: $0) }
    }

    func save(for size: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key(size))
    }

    /// The saved place, or the first slide when that story is gone or there is newer top news.
    static func current(for size: String, deck: [NewsItem], now: Date) -> SlidePlace? {
        guard let first = deck.first else { return nil }
        if let place = saved(for: size), place.lead == first.id, deck.contains(where: { $0.id == place.story }) { return place }
        let start = SlidePlace(lead: first.id, story: first.id, since: now)
        start.save(for: size)
        return start
    }

    /// How many times it has moved on by itself.
    func ticks(at date: Date) -> Int { max(0, Int(floor(date.timeIntervalSince(since) / slideInterval))) }

    func index(in deck: [NewsItem], at date: Date) -> Int {
        let from = deck.firstIndex { $0.id == story } ?? 0
        let raw = (from + steps + ticks(at: date)) % deck.count
        return raw < 0 ? raw + deck.count : raw
    }

    mutating func move(forward: Bool, now: Date) {
        steps += ticks(at: now) + (forward ? 1 : -1)
        since = now
        self.forward = forward
    }
}

/// Runs when an arrow on the widget is clicked.
struct SlideIntent: AppIntent {
    static var title: LocalizedStringResource { "Show another story" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Forward") var forward: Bool
    @Parameter(title: "Size") var size: String

    init() {}
    init(forward: Bool, size: String) {
        self.forward = forward
        self.size = size
    }

    func perform() async throws -> some IntentResult {
        if var place = SlidePlace.saved(for: size) {
            place.move(forward: forward, now: Date())
            place.save(for: size)
        }
        LastClick.save()
        return .result()  // WidgetKit redraws the widget after this
    }
}

// MARK: - Loading (with an offline copy)

/// Pictures that failed to download are left alone for a while, so clicking an arrow never waits for them.
enum FailedPictures {
    private static let key = "eosyn.widget.failedPictures"
    private static let pause: TimeInterval = 25 * 60

    private static var recent: [String: Date] {
        let all = (UserDefaults.standard.dictionary(forKey: key) as? [String: Date]) ?? [:]
        return all.filter { (0..<pause).contains(Date().timeIntervalSince($0.value)) }
    }

    static func includes(_ address: String) -> Bool { recent[address] != nil }

    static func add(_ addresses: [String]) {
        guard !addresses.isEmpty else { return }
        UserDefaults.standard.set(recent.merging(addresses.map { ($0, Date()) }) { _, new in new }, forKey: key)
    }
}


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

    static func images(for urls: [String], download: Bool = true) async -> [String: Data] {
        var cache = (UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Data]) ?? [:]
        let missing = Array(Set(urls.filter { cache[$0] == nil && !FailedPictures.includes($0) }))
        if download, !missing.isEmpty {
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
            FailedPictures.add(missing.filter { fetched[$0] == nil })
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

/// The slides' photos, shrunk and cropped to the size they are shown at, because
/// widgets have little memory. The last ones are kept on disk for offline use.
enum PhotoStore {
    private static let maxCached = 24
    private static let maxPixels = 1000

    private static var folder: URL {
        URL.cachesDirectory.appending(path: "eosyn.widget.photos", directoryHint: .isDirectory)
    }

    private static func file(for address: String) -> URL {
        let name = SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: name + ".jpg")
    }

    /// The photos that still have to be downloaded.
    static func missing(_ addresses: [String]) -> Set<String> {
        Set(addresses).filter { !FileManager.default.fileExists(atPath: file(for: $0).path) && !FailedPictures.includes($0) }
    }

    /// Downloads the photos that are not on disk yet, all at the same time.
    static func fetch(_ addresses: [String]) async {
        let missing = missing(addresses)
        guard !missing.isEmpty else { return }
        await withTaskGroup(of: Void.self) { group in
            for address in missing {
                guard let url = URL(string: address), url.scheme == "https" else { continue }
                group.addTask { await download(url, to: file(for: address)) }
            }
        }
        FailedPictures.add(missing.filter { !FileManager.default.fileExists(atPath: file(for: $0).path) })
        removeOldPhotos()
    }

    /// JPEG data filling `size` (in points, drawn at 2x), or nil when there is no usable photo. Call `fetch` first.
    static func photo(for address: String, filling size: CGSize, gray: Bool = false) -> Data? {
        let file = file(for: address)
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
        for file in [url, pictures.appending(path: url.lastPathComponent)] {
            let changed = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
            let key = "\(file.path) \(changed?.timeIntervalSince1970 ?? 0) \(gray) \(aspect)" as NSString
            if let ready = made.object(forKey: key) { return ready.backdrop }
            guard let picture = read(file) else { continue }
            let backdrop = make(from: picture, gray: gray, aspect: aspect)
            if let backdrop { made.setObject(Made(backdrop), forKey: key) }
            return backdrop
        }
        log.notice("Wallpaper can't be read; using a plain background")
        return nil
    }

    /// Glass already made for this wallpaper, so a redraw doesn't blur it again.
    private static let made: NSCache<NSString, Made> = {
        let cache = NSCache<NSString, Made>()
        cache.countLimit = 6
        return cache
    }()

    private final class Made {
        let backdrop: Backdrop
        init(_ backdrop: Backdrop) { self.backdrop = backdrop }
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
        let scale = 180 / CGFloat(cut.width)  // small is enough for a blur, and quicker to draw
        let small = CIImage(cgImage: cut).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let blurred = small.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 11])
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
        // Small steps with written-out types: older Xcode versions give up on this as one expression.
        let values: [Double] = stride(from: 0, to: pixels.count, by: 4).map { (i: Int) -> Double in
            let red: Double = 0.2126 * Double(pixels[i])
            let green: Double = 0.7152 * Double(pixels[i + 1])
            let blue: Double = 0.0722 * Double(pixels[i + 2])
            let sum: Double = red + green + blue
            return sum / 255
        }
        return stride(from: 0, to: values.count, by: side).map { (start: Int) -> ClosedRange<Double> in
            let row: ArraySlice<Double> = values[start..<(start + side)]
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

/// The widget's colours: headlines in full ink, summaries a soft shade lighter, so the two are easy to tell apart.
struct Look: Equatable {
    var ink, ink2, soft, onInk, line: Color   // headlines, small labels, summaries, on dark buttons, thin lines
    var tintTop = Color.clear, tintBottom = Color.clear   // the glass tint over the blurred wallpaper
    var plateTop = 0.0, plateBottom = 0.0   // brightness of that tint, 0 to 1
    var limit = 0.0             // text stays readable while the glass is darker (dark) or lighter (light) than this
    var shine = 0.0             // strength of the highlight along the top
    var lightA = Color.clear, lightB = Color.clear   // the two soft lights of the Mist gradient
    var isDark = false
    var gray = false            // Faded: the photo (already made grey) is also softened
    var system = false          // macOS is recolouring the widget itself, so draw only shapes and text

    static let light = Look(ink: Color(hex: 0x0E0E10), ink2: Color(hex: 0x26262A), soft: Color(hex: 0x3E4048), onInk: .white, line: .black.opacity(0.14),
                            tintTop: Color(hex: 0xF9F9FB), tintBottom: Color(hex: 0xEAEAEE), plateTop: 0.976, plateBottom: 0.918, limit: 0.69, shine: 0.3,
                            lightA: .white.opacity(0.35), lightB: Color(hex: 0x969EAE).opacity(0.16))
    static let dark = Look(ink: .white, ink2: Color(hex: 0xEFEFF2), soft: Color(hex: 0xD0D2D8), onInk: Color(hex: 0x1D1D1F), line: .white.opacity(0.16),
                           tintTop: Color(hex: 0x28282C), tintBottom: Color(hex: 0x141417), plateTop: 0.158, plateBottom: 0.08, limit: 0.325, shine: 0.1,
                           lightA: Color(hex: 0x969EAC).opacity(0.14), lightB: .black.opacity(0.2), isDark: true)
    static let faded = Look(ink: Color(hex: 0x0A0A0C), ink2: Color(hex: 0x1C1C20), soft: Color(hex: 0x3C3C40), onInk: .white, line: .black.opacity(0.18),
                            tintTop: Color(hex: 0xE6E6E8), tintBottom: Color(hex: 0xD6D6DA), plateTop: 0.902, plateBottom: 0.84, limit: 0.67, shine: 0.2,
                            lightA: .white.opacity(0.3), lightB: Color(hex: 0x9E9E9E).opacity(0.16), gray: true)
    /// When macOS tints desktop widgets it supplies real glass and keeps only brightness, so everything is white.
    static let systemTinted = Look(ink: .white, ink2: .white.opacity(0.85), soft: .white.opacity(0.78), onInk: .white, line: .white.opacity(0.25), system: true)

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
/// so the lights glide to their next place with every slide and every click.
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
    var items: [NewsItem]      // the story on the slide first, then the ones that follow
    let updated: Date?
    let enabled: Set<String>
    let offline: Bool
    let logos: [String: Data]
    let today: Int             // stories in the last 24 hours (switched-on categories)
    var photo: Data?           // that story's photo
    var appearance = WidgetAppearance.automatic
    var backdrop: Backdrop?    // the blurred wallpaper
    var phase = 0              // where the gradient's lights are
    var slides = 1             // how many slides there are
    var slide = 0              // which one this is
    var forward = true         // which way it slides in

    static let sample: NewsEntry = {
        func hoursAgo(_ h: Double) -> String { ISO8601DateFormatter().string(from: Date().addingTimeInterval(-h * 3600)) }
        func story(_ id: String, _ title: String, _ source: String, _ hours: Double, _ summary: String) -> NewsItem {
            NewsItem(id: id, title: title, url: "https://github.com/yaheshmaheshwaran/Eosyn", source: source, trust: "press",
                     published: hoursAgo(hours), categories: ["updates"], summary: summary, logo: nil, logoName: source)
        }
        return NewsEntry(date: Date(), items: [
            story("1", "Your daily AI news, gathered from trusted sources", "Eosyn", 1, "The biggest AI stories of the day in one place, each with a short summary. Click a story to read all of it."),
            story("2", "New models and what they can do", "Models", 2, "New releases from the AI labs, explained in a line or two."),
            story("3", "What AI leaders are saying today", "Leaders", 3, "Interviews, posts and talks from the people building AI."),
            story("4", "Start-ups, funding and launches", "Startups", 5, "Who raised money, who launched and what they are making."),
            story("5", "The latest AI podcast episodes", "Podcasts", 8, "Fresh conversations to listen to on the way to work."),
            story("6", "Updates from the big AI labs", "Updates", 9, "Product news and research from the biggest companies."),
        ], updated: Date(), enabled: Set(NewsCategory.allCases.map(\.rawValue)), offline: false, logos: [:], today: 6, slides: 6)
    }()
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> NewsEntry { .sample }

    func snapshot(for settings: EosynWidgetSettings, in context: Context) async -> NewsEntry {
        if context.isPreview, !NewsStore.hasCopy { return .sample }
        return await makeEntries(settings, context.family, until: nil).entries[0]
    }

    func timeline(for settings: EosynWidgetSettings, in context: Context) async -> Timeline<NewsEntry> {
        let end = Date().addingTimeInterval(refreshInterval)
        let (entries, refresh) = await makeEntries(settings, context.family, until: end, fast: LastClick.isRecent)
        return Timeline(entries: entries, policy: .after(refresh ?? end))
    }

    /// One entry for now, then one for each time the widget slides on by itself before `end`.
    /// `fast` makes only the first, without waiting for the internet; `refresh` says when to make the rest.
    private func makeEntries(_ settings: EosynWidgetSettings, _ family: WidgetFamily, until end: Date?, fast: Bool = false) async -> (entries: [NewsEntry], refresh: Date?) {
        let enabled = WidgetToggles.enabled
        let (feed, offline) = await NewsStore.load(preferCacheYoungerThan: fast ? 24 * 3600 : quickCacheAge)
        let items = Self.leadFirst((feed?.items ?? []).filter { !Set($0.categories).isDisjoint(with: enabled) })
        let deck = Array(items.prefix(maxSlides))
        let gray = settings.look == .faded
        let photos = deck.compactMap(\.image)
        async let fetched: Void = fast ? () : PhotoStore.fetch(photos)
        var logos = await LogoStore.images(for: deck.compactMap(\.logo), download: !fast)
        let incomplete = fast && (!PhotoStore.missing(photos).isEmpty
            || deck.compactMap(\.logo).contains { logos[$0] == nil && !FailedPictures.includes($0) })
        if gray { logos = logos.mapValues(PhotoStore.gray) }
        await fetched
        let backdrop = await Backdrop.current(gray: gray, aspect: family.aspect)
        let now = Date()
        let today = items.filter { (0..<(24 * 3600)).contains(now.timeIntervalSince($0.publishedDate)) }.count
        var entry = NewsEntry(date: now, items: items, updated: feed.flatMap { parseISODate($0.generatedAt) },
                              enabled: enabled, offline: offline, logos: logos, today: today,
                              appearance: settings.look, backdrop: backdrop, phase: WidgetToggles.clicks)
        guard let place = SlidePlace.current(for: family.description, deck: deck, now: now) else { return ([entry], nil) }

        var dates = [now]
        var next = place.since.addingTimeInterval(Double(place.ticks(at: now) + 1) * slideInterval)
        let refresh = fast ? (incomplete ? min(next, LastClick.followUp) : next) : nil
        if !fast, let end, deck.count > 1 {
            while next < end {
                dates.append(next)
                next += slideInterval
            }
        }
        let entries = dates.map { date in
            // Half a second later, so rounding can't leave an entry on the slide before.
            let index = place.index(in: deck, at: date.addingTimeInterval(0.5))
            entry.date = date
            entry.items = Array(deck[index...] + deck[..<index])
            entry.photo = deck[index].image.flatMap { PhotoStore.photo(for: $0, filling: family.photoSize, gray: gray) }
            entry.phase = index + WidgetToggles.clicks
            entry.slides = deck.count
            entry.slide = index
            entry.forward = place.ticks(at: date.addingTimeInterval(0.5)) > 0 || place.forward
            return entry
        }
        return (entries, refresh)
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
    /// Width compared with height.
    var aspect: CGFloat { self == .systemSmall || self == .systemLarge ? 1 : 2.07 }

    /// The slide's size in points.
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
                Toggle(isOn: on, intent: ToggleCategoryIntent(category: cat.rawValue)) { Text(cat.label) }
                    .toggleStyle(CategoryStyle(category: cat, label: labels))
                    .help(on ? "Hide \(cat.label)" : "Show \(cat.label)")
            }
        }
    }
}

/// A category button. It is a toggle because macOS switches those at once, before the widget is redrawn.
struct CategoryStyle: ToggleStyle {
    @Environment(\.look) private var look
    let category: NewsCategory
    let label: Bool

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        HStack(spacing: 4) {
            Image(systemName: category.symbol).font(.system(size: 9.5, weight: .bold)).accessibilityHidden(true)
            if label { configuration.label.font(.system(size: 11, weight: .semibold)).fixedSize() }
        }
        .padding(.horizontal, label ? 9 : 0)
        .frame(width: label ? nil : 22, height: 22)
        .foregroundStyle(on ? look.onInk : look.ink2)
        .background(Capsule().fill(fill(on)))
        .overlay(RoundedRectangle(cornerRadius: 10.5).inset(by: 0.5).stroke(on ? Color.clear : look.ink2.opacity(0.35), lineWidth: 1))
        .contentShape(Capsule())
        .accessibilityLabel(category.label)
        .accessibilityValue(on ? "On" : "Off")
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

/// The arrows and dots, drawn as pictures so they keep their see-through dark backing
/// when macOS recolours widgets (it would turn a dark shape white).
enum SlideArt {
    static func arrow(forward: Bool, clicked: Bool) -> NSImage {
        draw(CGSize(width: 22, height: 22)) { c in
            c.setFillColor(clicked ? CGColor(gray: 1, alpha: 0.9) : CGColor(gray: 0.06, alpha: 0.4))
            c.fillEllipse(in: CGRect(x: 0, y: 0, width: 22, height: 22))
            let tip: CGFloat = forward ? 13 : 9, back: CGFloat = forward ? 9.4 : 12.6
            c.setStrokeColor(CGColor(gray: clicked ? 0.1 : 1, alpha: 0.95))
            c.setLineWidth(1.9)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.addLines(between: [CGPoint(x: back, y: 7), CGPoint(x: tip, y: 11), CGPoint(x: back, y: 15)])
            c.strokePath()
        }
    }

    static func dots(_ count: Int, on: Int) -> NSImage {
        draw(CGSize(width: CGFloat(count) * 9 + 7, height: 12)) { c in
            let area = CGRect(x: 0, y: 0, width: CGFloat(count) * 9 + 7, height: 12)
            c.setFillColor(CGColor(gray: 0.06, alpha: 0.28))
            c.addPath(CGPath(roundedRect: area, cornerWidth: 6, cornerHeight: 6, transform: nil))
            c.fillPath()
            for n in 0..<count {
                c.setFillColor(CGColor(gray: 1, alpha: n == on ? 1 : 0.5))
                c.fillEllipse(in: CGRect(x: 5.5 + CGFloat(n) * 9, y: 3.5, width: 5, height: 5))
            }
        }
    }

    private static func draw(_ size: CGSize, _ paint: (CGContext) -> Void) -> NSImage {
        let scale: CGFloat = 3
        guard let c = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return NSImage(size: size) }
        c.scaleBy(x: scale, y: scale)
        paint(c)
        return c.makeImage().map { NSImage(cgImage: $0, size: size) } ?? NSImage(size: size)
    }
}

/// The story's picture, sliding sideways to the next one, with see-through arrows and dots on top.
/// A story without a photo shows its company's logo on a soft panel.
struct SlidePicture: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let entry: NewsEntry
    let item: NewsItem
    let family: WidgetFamily
    var height: CGFloat = .infinity  // at most; it shrinks when the words need the room (sizes differ between Macs)

    var body: some View {
        // The frame decides the size; the picture fills it and is cut to fit.
        Color.clear
            .overlay {
                ZStack {
                    page
                        .id(item.id)
                        .transition(reduceMotion ? .opacity : .push(from: entry.forward ? .trailing : .leading))
                }
                .animation(.smooth(duration: 0.3), value: item.id)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .bottom) {
                if entry.slides > 1 {
                    Picture(image: SlideArt.dots(entry.slides, on: entry.slide))
                        .frame(width: CGFloat(entry.slides) * 9 + 7, height: 12)
                        .padding(.bottom, 5)
                        .allowsHitTesting(false)
                        .accessibilityLabel("Story \(entry.slide + 1) of \(entry.slides)")
                }
            }
            .overlay {
                if entry.slides > 1 {
                    HStack(spacing: 0) {
                        arrow(forward: false)
                        Spacer(minLength: 0)
                        arrow(forward: true)
                    }
                }
            }
            .frame(minHeight: 50, maxHeight: height)
    }

    @ViewBuilder private var page: some View {
        if family == .systemSmall { picture } else { StoryLink(item: item) { picture } }  // small widgets open one link
    }

    private var picture: some View {
        Color.clear
            .overlay {
                if let image = entry.photo.flatMap(NSImage.init(data:)) {
                    Picture(image: image).aspectRatio(contentMode: .fill).opacity(look.gray ? 0.8 : 1)
                } else {
                    ZStack {
                        look.ink.opacity(0.1)
                        Logo(item: item, data: item.logo.flatMap { entry.logos[$0] }, size: family == .systemSmall ? 26 : 48)
                            .padding(.bottom, family == .systemSmall ? 14 : 0)  // clear of the dots
                    }
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityHidden(true)
    }

    private func arrow(forward: Bool) -> some View {
        Toggle(isOn: false, intent: SlideIntent(forward: forward, size: family.description)) {
            Text(forward ? "Next story" : "Previous story")
        }
        .toggleStyle(ArrowStyle(forward: forward))
        .help(forward ? "Next story" : "Previous story")
    }
}

/// An arrow. It is a toggle so that it lights up at once when clicked; the redrawn widget has it off again.
struct ArrowStyle: ToggleStyle {
    let forward: Bool

    func makeBody(configuration: Configuration) -> some View {
        Picture(image: SlideArt.arrow(forward: forward, clicked: configuration.isOn))
            .frame(width: 22, height: 22)
            .padding(.horizontal, 6)
            .frame(width: 44, alignment: forward ? .trailing : .leading)
            .frame(maxHeight: .infinity)  // the whole edge of the picture can be clicked, not only the circle
            .contentShape(Rectangle())
            .accessibilityLabel(forward ? "Next story" : "Previous story")
    }
}

struct Logo: View {
    @Environment(\.look) private var look
    let item: NewsItem
    let data: Data?
    var size: CGFloat = 26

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
                    .font(.system(size: size * 0.46, weight: .bold))
                    .foregroundStyle(look.system ? .white : Color(hex: 0x444444))
                    .frame(width: size, height: size)
                    .background(look.system ? Color.white.opacity(0.2) : .white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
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
            .contentTransition(.opacity)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Source, and its age in the softer shade.
struct Meta: View {
    @Environment(\.look) private var look
    let item: NewsItem
    let now: Date

    var body: some View {
        HStack(spacing: 5) {
            Text(item.source).fontWeight(.semibold).foregroundStyle(look.ink)
            Text(shortAgo(item.publishedDate, now: now)).foregroundStyle(look.soft).fixedSize()
        }
        .font(.system(size: 11))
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

/// The first lines of the story, in smaller text under the headline.
struct Summary: View {
    @Environment(\.look) private var look
    let item: NewsItem
    let size: CGFloat
    let lines: Int

    var body: some View {
        if let brief = item.brief {
            Text(brief)
                .font(.system(size: size))
                .foregroundStyle(look.soft)
                .lineLimit(lines)
                .multilineTextAlignment(.leading)
                .contentTransition(.opacity)
        }
    }
}

/// A story in a list: its headline, then the source, age and start of the summary on one line.
struct StoryRow: View {
    @Environment(\.look) private var look
    let item: NewsItem
    let logo: Data?
    let now: Date

    var body: some View {
        StoryLink(item: item) {
            HStack(alignment: .top, spacing: 10) {
                Logo(item: item, data: logo).zIndex(1)
                VStack(alignment: .leading, spacing: 1) {
                    Headline(text: item.title, size: 12.5, lines: 1)
                    Text(details)
                        .font(.system(size: 11))
                        .foregroundStyle(look.soft)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
    }

    private var details: AttributedString {
        var source = AttributedString(item.source)
        source.font = .system(size: 11, weight: .semibold)
        source.foregroundColor = look.ink2
        return source + AttributedString(" " + shortAgo(item.publishedDate, now: now) + (item.brief.map { " · " + $0 } ?? ""))
    }
}

/// One line naming the story after this one.
struct NextLabel: View {
    @Environment(\.look) private var look
    let title: String

    var body: some View {
        HStack(spacing: 5) {
            Text("Next").foregroundStyle(look.soft)
            Text(title).fontWeight(.semibold).foregroundStyle(look.ink).contentTransition(.opacity)
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .contentShape(Rectangle())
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

/// The front page in each size: the slide with its headline, then the stories that follow when there is room.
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

    private func small(_ lead: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SlidePicture(entry: entry, item: lead, family: family, height: 59).padding(.bottom, 6).zIndex(1).layoutPriority(1)
            VStack(alignment: .leading, spacing: 1) {
                Headline(text: lead.title, size: 12, lines: 2).layoutPriority(1)
                Summary(item: lead, size: 10.5, lines: 2)  // one line under a two-line headline
            }
            Spacer(minLength: 4)
            ToggleBar(enabled: entry.enabled).zIndex(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(lead.link)  // small widgets open one link
    }

    private func medium(_ lead: NewsItem) -> some View {
        HStack(spacing: 14) {
            SlidePicture(entry: entry, item: lead, family: family).aspectRatio(1, contentMode: .fit).zIndex(1)
            VStack(alignment: .leading, spacing: 0) {
                // A short story leaves room for the next one; a long one uses it for more of its summary.
                ViewThatFits(in: .vertical) {
                    VStack(alignment: .leading, spacing: 3) {
                        mediumStory(lead).fixedSize(horizontal: false, vertical: true)
                        if entry.items.count > 1 { nextLine(entry.items[1]) }
                    }
                    mediumStory(lead)
                }
                Spacer(minLength: 5)
                ToggleBar(enabled: entry.enabled).zIndex(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func mediumStory(_ lead: NewsItem) -> some View {
        StoryLink(item: lead) {
            VStack(alignment: .leading, spacing: 1) {
                Meta(item: lead, now: entry.date).layoutPriority(1)
                Headline(text: lead.title, size: 13, lines: 3).layoutPriority(1)
                Summary(item: lead, size: 11, lines: 4).padding(.top, 1)
            }
        }
    }

    private func nextLine(_ item: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Rule()
            StoryLink(item: item) { NextLabel(title: item.title) }
        }
    }

    private func large(_ lead: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TitleBar(entry: entry).padding(.bottom, 11)
            VStack(alignment: .leading, spacing: 0) {
                SlidePicture(entry: entry, item: lead, family: family, height: 160).padding(.bottom, 9).zIndex(1).layoutPriority(1)
                StoryLink(item: lead) {
                    VStack(alignment: .leading, spacing: 1) {
                        Meta(item: lead, now: entry.date)
                        Headline(text: lead.title, size: 14, lines: 2)
                        Summary(item: lead, size: 11.5, lines: 2).fixedSize(horizontal: false, vertical: true).padding(.top, 1)
                    }
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 9)
            rows(2, spacing: 8, ruleFirst: true)
        }
    }

    private func extraLarge(_ lead: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            TitleBar(entry: entry, labels: true)
            GeometryReader { box in
                HStack(alignment: .top, spacing: 24) {
                    VStack(alignment: .leading, spacing: 0) {
                        SlidePicture(entry: entry, item: lead, family: family, height: 210).padding(.bottom, 10).zIndex(1).layoutPriority(1)
                        StoryLink(item: lead) {
                            VStack(alignment: .leading, spacing: 1) {
                                Meta(item: lead, now: entry.date)
                                Headline(text: lead.title, size: 16, lines: 2)
                                Summary(item: lead, size: 12.5, lines: 2).fixedSize(horizontal: false, vertical: true).padding(.top, 1)
                            }
                        }
                    }
                    .frame(width: (box.size.width - 24) * 0.541, alignment: .topLeading)
                    // As many whole stories as fit (sizes differ between Macs).
                    ViewThatFits(in: .vertical) {
                        rows(5, spacing: 11)
                        rows(4, spacing: 11)
                    }
                }
            }
        }
    }

    private func rows(_ count: Int, spacing: CGFloat, ruleFirst: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(entry.items.dropFirst().prefix(count).enumerated()), id: \.element.id) { index, item in
                if index > 0 || ruleFirst { Rule() }
                StoryRow(item: item, logo: item.logo.flatMap { entry.logos[$0] }, now: entry.date)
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
        .description("Daily AI news from trusted sources. Click the arrows for the next story and the category buttons to switch them on or off.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()  // the gradient reaches the edges; the page adds its own margins
    }
}
