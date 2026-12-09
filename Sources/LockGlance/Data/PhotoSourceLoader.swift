import Foundation
import Photos
import AppKit
import ImageIO

enum PhotoItem: Hashable {
    case asset(String)
    case file(URL)
}

/// Photos from Apple Photos (Favourites or an album) or from a folder. Images are only read, downscaled in memory.
enum PhotoLibrary {
    static var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    static var hasAccess: Bool { status == .authorized || status == .limited }

    static func requestAccess() async -> Bool {
        let s = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return s == .authorized || s == .limited
    }

    static func albums() -> [(id: String, name: String)] {
        guard hasAccess else { return [] }
        var out: [(String, String)] = []
        let res = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        res.enumerateObjects { c, _, _ in out.append((c.localIdentifier, c.localizedTitle ?? "Album")) }
        return out.sorted { $0.1.localizedCompare($1.1) == .orderedAscending }
    }

    static let imageExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp", "gif"]

    static func items(for source: PhotoSource) -> [PhotoItem] {
        switch source.kind {
        case .folder:
            guard let path = source.folderPath else { return [] }
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
            let files = (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            return files.filter { imageExtensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .map { .file($0) }
        case .favorites, .album:
            guard hasAccess else { return [] }
            let collection: PHAssetCollection?
            if source.kind == .favorites {
                collection = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumFavorites, options: nil).firstObject
            } else if let id = source.albumID {
                collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
            } else {
                collection = nil
            }
            guard let collection else { return [] }
            let opts = PHFetchOptions()
            opts.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
            opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            opts.fetchLimit = 500
            var ids: [PhotoItem] = []
            PHAsset.fetchAssets(in: collection, options: opts).enumerateObjects { a, _, _ in ids.append(.asset(a.localIdentifier)) }
            return ids
        }
    }

    static func image(_ item: PhotoItem, maxPixels: CGFloat = 1400) async -> NSImage? {
        switch item {
        case .file(let url):
            return await Task.detached(priority: .utility) { downsample(url, maxPixels: maxPixels) }.value
        case .asset(let id):
            guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .highQualityFormat
            opts.resizeMode = .fast
            opts.isNetworkAccessAllowed = true
            return await withCheckedContinuation { cont in
                PHImageManager.default().requestImage(
                    for: asset, targetSize: CGSize(width: maxPixels, height: maxPixels),
                    contentMode: .aspectFill, options: opts
                ) { img, _ in cont.resume(returning: img) }
            }
        }
    }

    private static func downsample(_ url: URL, maxPixels: CGFloat) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
