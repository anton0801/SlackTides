import Foundation
import UIKit

/// Everything lives on the device. One JSON document, photos beside it, weather cache
/// in its own folder so it can be cleared without touching the user's records.
final class Persistence {
    static let shared = Persistence()

    private let fileManager = FileManager.default

    private(set) lazy var root: URL = {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("SlackTide", isDirectory: true)
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    private(set) lazy var photosDirectory: URL = {
        let dir = root.appendingPathComponent("Photos", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private(set) lazy var cacheDirectory: URL = {
        let dir = root.appendingPathComponent("ConditionsCache", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    var storeURL: URL { root.appendingPathComponent("store.json") }

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    // MARK: Document

    func load() -> AppData {
        guard let data = try? Data(contentsOf: storeURL) else { return AppData() }
        do {
            return try decoder.decode(AppData.self, from: data)
        } catch {
            // A corrupt document must not take the app down. Keep the bad file for
            // a support request and start clean.
            let broken = root.appendingPathComponent("store-unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? fileManager.moveItem(at: storeURL, to: broken)
            return AppData()
        }
    }

    func save(_ appData: AppData) {
        do {
            let encoded = try encoder.encode(appData)
            try encoded.write(to: storeURL, options: .atomic)
        } catch {
            NSLog("SlackTide: could not save the store — \(error.localizedDescription)")
        }
    }

    // MARK: Photos

    @discardableResult
    func writePhoto(_ data: Data) -> String? {
        guard let image = UIImage(data: data) else { return nil }
        let resized = Persistence.downscale(image, maxEdge: 1600)
        guard let jpeg = resized.jpegData(compressionQuality: 0.82) else { return nil }
        let id = UUID().uuidString + ".jpg"
        do {
            try jpeg.write(to: photosDirectory.appendingPathComponent(id), options: .atomic)
            return id
        } catch {
            return nil
        }
    }

    func photoURL(_ id: String) -> URL {
        photosDirectory.appendingPathComponent(id)
    }

    func loadPhoto(_ id: String) -> UIImage? {
        UIImage(contentsOfFile: photoURL(id).path)
    }

    func deletePhoto(_ id: String) {
        try? fileManager.removeItem(at: photoURL(id))
    }

    private static func downscale(_ image: UIImage, maxEdge: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxEdge else { return image }
        let scale = maxEdge / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    // MARK: Conditions cache

    func cacheURL(named name: String) -> URL {
        cacheDirectory.appendingPathComponent(name + ".json")
    }

    func readCache<T: Decodable>(_ type: T.Type, named name: String) -> T? {
        guard let data = try? Data(contentsOf: cacheURL(named: name)) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    func writeCache<T: Encodable>(_ value: T, named name: String) {
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: cacheURL(named: name), options: .atomic)
    }

    func clearConditionsCache() {
        try? fileManager.removeItem(at: cacheDirectory)
        _ = cacheDirectory
    }

    // MARK: Wiping

    func deleteEverything() {
        try? fileManager.removeItem(at: root)
    }

    func diskUsageBytes() -> Int64 {
        guard let enumerator = fileManager.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += Int64(size)
        }
        return total
    }
}
