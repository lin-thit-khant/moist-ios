//
//  RawdeaAvatarImage.swift
//  Rawdea
//

import SwiftUI
import UIKit

/// Where profile photos live, and how a stored address is read.
enum RawdeaAvatar {

    static let bucket = "avatars"
    nonisolated static let maximumSide: CGFloat = 512
    private static let publicPath = "/storage/v1/object/public/avatars/"

    /// The one file an account may write. Storage compares lowercase ids.
    static func path(for userId: UUID) -> String {
        "\(userId.uuidString.lowercased())/avatar.jpg"
    }

    /// The public address with a version, so a new photo is not
    /// served from an old cache.
    static func versioned(_ url: URL, at date: Date) -> String {
        url.appending(queryItems: [
            URLQueryItem(name: "v", value: String(Int(date.timeIntervalSince1970 * 1000)))
        ]).absoluteString
    }

    /// Only the app's own avatar files load, always from the configured
    /// server. Anything else falls back to the initial.
    static func url(from stored: String?, server: URL) -> URL? {
        guard let stored,
              let source = URLComponents(string: stored),
              source.path.hasPrefix(publicPath),
              !source.path.contains(".."),
              var result = URLComponents(url: server, resolvingAgainstBaseURL: false) else {
            return nil
        }
        result.path = source.path
        result.query = source.query
        return result.url
    }

    static let server = (Bundle.main.object(forInfoDictionaryKey: "SUPABASE_URL") as? String)
        .flatMap(URL.init(string:))

    /// Decodes and resizes away from the main thread.
    @concurrent
    nonisolated static func prepared(_ data: Data) async -> Data? {
        UIImage(data: data).flatMap(jpegData(from:))
    }

    @concurrent
    nonisolated static func prepared(_ image: UIImage) async -> Data? {
        jpegData(from: image)
    }

    /// A centred square of at most 512 pixels, as JPEG. Redrawing
    /// applies the rotation and drops location and other metadata.
    nonisolated static func jpegData(from image: UIImage) -> Data? {
        let width = image.size.width * image.scale
        let height = image.size.height * image.scale
        let shortest = min(width, height)
        guard shortest >= 1 else { return nil }

        let side = min(shortest, maximumSide).rounded(.down)
        let ratio = side / shortest
        let drawn = CGSize(width: width * ratio, height: height * ratio)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            .jpegData(withCompressionQuality: 0.8) { context in
                UIColor.white.setFill()
                context.fill(CGRect(x: 0, y: 0, width: side, height: side))
                image.draw(in: CGRect(
                    x: (side - drawn.width) / 2,
                    y: (side - drawn.height) / 2,
                    width: drawn.width,
                    height: drawn.height
                ))
            }
    }
}

/// Downloads each photo once and keeps it in memory, so rows
/// scrolling back into view show it at once.
final class RawdeaAvatarCache {

    static let shared = RawdeaAvatarCache()

    private let images = NSCache<NSURL, UIImage>()
    private var loading: [URL: Task<UIImage?, Never>] = [:]

    func cached(_ url: URL) -> UIImage? {
        images.object(forKey: url as NSURL)
    }

    func image(for url: URL) async -> UIImage? {
        if let image = cached(url) { return image }

        let task = loading[url] ?? Task {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200 else {
                return nil
            }
            return UIImage(data: data)
        }
        loading[url] = task

        let image = await task.value
        loading[url] = nil
        if let image {
            images.setObject(image, forKey: url as NSURL)
        }
        return image
    }
}
