//
//  PhotoStore.swift
//  inventory app
//
//  Product photos are stored as JPEGs on disk (Documents/Photos/<id>.jpg)
//  rather than inside the main JSON — so saving inventory stays cheap even
//  when quantities change constantly.
//

import SwiftUI

enum PhotoStore {
    private static let cache = NSCache<NSString, UIImage>()

    static let directory: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Photos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }()

    static func url(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).jpg")
    }

    /// Load a product photo. `version` busts the in-memory cache after an edit.
    static func image(for id: UUID, version: Int) -> UIImage? {
        let key = "\(id.uuidString)-\(version)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let data = try? Data(contentsOf: url(for: id)),
              let img = UIImage(data: data) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    /// Resize + compress and write to disk. Returns true on success.
    @discardableResult
    static func save(_ image: UIImage, for id: UUID) -> Bool {
        let resized = image.resized(maxDimension: 1000)
        guard let data = resized.jpegData(compressionQuality: 0.75) else { return false }
        do {
            try data.write(to: url(for: id), options: .atomic)
            cache.removeAllObjects()        // next load reads the fresh file
            return true
        } catch { return false }
    }

    static func delete(for id: UUID) {
        try? FileManager.default.removeItem(at: url(for: id))
        cache.removeAllObjects()
    }
}

extension UIImage {
    /// Downscale so the longest side is at most `maxDimension` (keeps photos small).
    func resized(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
