import Foundation
import ImageIO
import UIKit












final class CoverImageCache: @unchecked Sendable {

    static let shared = CoverImageCache()

    private let cache = NSCache<NSURL, UIImage>()
    private let lock = NSLock()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]


    private let diskDirectory: URL

    private let diskLimit = 600

    private init() {




        cache.countLimit = 120
        cache.totalCostLimit = 40 * 1024 * 1024

        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        diskDirectory = caches.appendingPathComponent("cover-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)


        let dir = diskDirectory
        let limit = diskLimit
        Task.detached(priority: .utility) {
            CoverImageCache.trimDisk(directory: dir, limit: limit)
        }


        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil, queue: .main) { [weak self] _ in
            self?.clearMemory()
        }
    }


    func cached(_ url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }





    func invalidate(url: URL) {
        cache.removeObject(forKey: url as NSURL)
        lock.lock()
        inFlight[url]?.cancel()
        inFlight[url] = nil
        lock.unlock()
    }



    func image(forFile url: URL) async -> UIImage? {
        if let hit = cached(url) { return hit }


        let decoded: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return await Self.decode(data, maxPixel: Self.maxDisplayPixel,
                                     tag: url.lastPathComponent)
        }.value
        guard let img = decoded else { return nil }
        store(img, for: url)
        return img
    }








    func image(for url: URL, maxPixel: Int = CoverImageCache.maxDisplayPixel) async -> UIImage? {
        let key = Self.keyURL(url, maxPixel: maxPixel)
        if let hit = cached(key) { return hit }

        lock.lock()
        if let task = inFlight[key] {
            lock.unlock()
            return await task.value
        }
        let task = Task<UIImage?, Never> { [weak self] in
            guard let self else { return nil }


            if let onDisk = await Self.loadFromDisk(url, directory: diskDirectory,
                                                    maxPixel: maxPixel) {
                self.store(onDisk, for: key)
                return onDisk
            }






            let fetchDeadline = Date().addingTimeInterval(10)
            var acquiredSlot = false
            while !acquiredSlot {
                if Task.isCancelled { return nil }
                acquiredSlot = CoverFetchGate.shared.tryAcquire()
                if acquiredSlot { break }
                if Date() >= fetchDeadline {
                    LaunchBreadcrumbs.event("封面", "排队超时 \(url.host ?? "")")
                    return nil
                }
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
            defer { CoverFetchGate.shared.release() }

            var request = URLRequest(url: url)
            request.timeoutInterval = NetTimeouts.media
            request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
            request.setValue("https://music.qq.com/", forHTTPHeaderField: "Referer")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let image = await Self.decode(data, maxPixel: maxPixel,
                                                tag: url.host ?? "网络") else {
                return nil
            }
            self.store(image, for: key)
            Self.saveToDisk(data, url: url, directory: diskDirectory)
            return image
        }
        inFlight[key] = task
        lock.unlock()

        let result = await task.value
        lock.lock()
        inFlight[key] = nil
        lock.unlock()
        return result
    }




    private static func keyURL(_ url: URL, maxPixel: Int) -> URL {
        guard maxPixel != maxDisplayPixel else { return url }
        return URL(string: url.absoluteString + "#px\(maxPixel)") ?? url
    }


    static let maxDisplayPixel = 300






    private static let maxFallbackPixels = 16_000_000

    func store(_ image: UIImage, for url: URL) {
        cache.setObject(image, forKey: url as NSURL, cost: Self.decodedBytes(of: image))
    }


    static func decodedBytes(of image: UIImage) -> Int {
        guard let cg = image.cgImage else {
            return Int(image.size.width * image.size.height * 4)
        }
        return cg.bytesPerRow * cg.height
    }









    static func downsample(_ data: Data, maxPixel: Int = 300) -> UIImage? {
        if let fast = thumbnail(data, maxPixel: maxPixel) { return fast }

        if let sub = thumbnail(data, maxPixel: maxPixel, subsample: 4) { return sub }
        return nil
    }






    static func decode(_ data: Data, maxPixel: Int, tag: String) async -> UIImage? {
        if let fast = downsample(data, maxPixel: maxPixel) { return fast }



        guard let size = pixelSize(data), size.width > 0, size.height > 0,
              size.width * size.height <= maxFallbackPixels else {
            LaunchBreadcrumbs.event("解码", "跳过 \(tag) \(pixelLabel(data)) \(data.count)B")
            return nil
        }

        DecodeGauge.shared.addWaiting(1)
        defer { DecodeGauge.shared.addWaiting(-1) }




        var acquired = false
        for _ in 0..<600 {
            if await ImageDecodeGate.shared.tryAcquire() {
                acquired = true
                break
            }
            if Task.isCancelled { return nil }
            try? await Task.sleep(nanoseconds: 50_000_000)
            if Task.isCancelled { return nil }
        }
        guard acquired else {
            LaunchBreadcrumbs.event("解码", "排队超时 \(tag) \(pixelLabel(data)) \(data.count)B")
            return nil
        }
        let image = shrinkFullImage(data, maxPixel: maxPixel, tag: tag)
        await ImageDecodeGate.shared.release()
        return image
    }



    private static func shrinkFullImage(_ data: Data, maxPixel: Int, tag: String) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else {
            LaunchBreadcrumbs.event("解码", "坏数据 \(tag) \(data.count)B")
            return nil
        }

        let before = CrashReporter.residentMB()
        let options: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
        guard let cg = CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary) else {
            LaunchBreadcrumbs.event("解码", "失败 \(tag) \(w)x\(h) \(data.count)B")
            return nil
        }

        let scale = min(1, CGFloat(maxPixel) / CGFloat(max(w, h)))
        let tw = max(1, Int(CGFloat(w) * scale))
        let th = max(1, Int(CGFloat(h) * scale))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: tw, height: th),
                                            format: format).image { _ in
            UIImage(cgImage: cg).draw(in: CGRect(x: 0, y: 0, width: tw, height: th))
        }
        LaunchBreadcrumbs.event("解码",
            "兜底 \(tag) \(w)x\(h)→\(tw)x\(th) data=\(data.count)B "
            + "内存 \(Int(before))MB→\(Int(CrashReporter.residentMB()))MB")
        return image
    }


    private static func thumbnail(_ data: Data, maxPixel: Int, subsample: Int? = nil) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        if let subsample { options[kCGImageSourceSubsampleFactor] = subsample }
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }


    private static func pixelSize(_ data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }

    private static func pixelLabel(_ data: Data) -> String {
        guard let size = pixelSize(data) else { return "?x?" }
        return "\(size.width)x\(size.height)"
    }







    static func compressedCoverData(_ data: Data, maxPixel: Int = 600) -> Data {
        guard let image = downsample(data, maxPixel: maxPixel) else { return data }
        return image.jpegData(compressionQuality: 0.85) ?? data
    }


    func clearMemory() {
        cache.removeAllObjects()
    }








    func image(for song: Song) async -> UIImage? {
        let local: URL? = await MainActor.run {
            DownloadManager.shared.localCoverURL(for: song)
        }
        if let local, let img = await image(forFile: local) {
            return img
        }

        let resolved = await CoverResolver.shared.coverURL(for: song)
        if let raw = resolved, let url = URL(string: raw), let image = await loadWithRetry(url) {
            return image
        }


        if let raw = resolved {
            await CoverResolver.shared.markDead(raw, for: song)
        }

        let fallback = await CoverResolver.shared.coverURLIgnoringOriginal(for: song)
        if let raw = fallback, let url = URL(string: raw), let image = await loadWithRetry(url) {
            return image
        }
        if let raw = fallback {
            await CoverResolver.shared.markDead(raw, for: song)
        }




        let direct = song.picURL ?? ""
        if !direct.isEmpty, direct != resolved, direct != fallback,
           let url = URL(string: direct), let image = await loadWithRetry(url) {
            return image
        }
        return nil
    }



    private func loadWithRetry(_ url: URL) async -> UIImage? {
        if let image = await image(for: url) { return image }
        try? await Task.sleep(nanoseconds: 400_000_000)
        guard !Task.isCancelled else { return nil }
        return await image(for: url)
    }

    func clear() {
        cache.removeAllObjects()
        try? FileManager.default.removeItem(at: diskDirectory)
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
    }



    private static func fileURL(for url: URL, directory: URL) -> URL {


        let name = Digest.md5Hex(url.absoluteString)
        return directory.appendingPathComponent(name).appendingPathExtension("img")
    }

    private static func loadFromDisk(_ url: URL, directory: URL,
                                     maxPixel: Int = 300) async -> UIImage? {
        let file = fileURL(for: url, directory: directory)
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }

        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return await decode(data, maxPixel: maxPixel, tag: "磁盘")
    }

    private static func saveToDisk(_ data: Data, url: URL, directory: URL) {
        let file = fileURL(for: url, directory: directory)
        try? data.write(to: file, options: .atomic)
    }


    private static func trimDisk(directory: URL, limit: Int) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]) else { return }
        guard files.count > limit else { return }
        let sorted = files.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        }
        for file in sorted.prefix(files.count - limit) {
            try? fm.removeItem(at: file)
        }
    }
}














actor ImageDecodeGate {

    static let shared = ImageDecodeGate()

    private let limit = 2
    private var running = 0


    func tryAcquire() -> Bool {
        guard running < limit else { return false }
        running += 1
        DecodeGauge.shared.set(running: running, waiting: DecodeGauge.shared.waiting)
        return true
    }

    func release() {
        running = max(0, running - 1)
        DecodeGauge.shared.set(running: running, waiting: DecodeGauge.shared.waiting)
    }
}


final class DecodeGauge: @unchecked Sendable {

    static let shared = DecodeGauge()

    private let lock = NSLock()
    private var _running = 0
    private var _waiting = 0

    var running: Int { lock.lock(); defer { lock.unlock() }; return _running }
    var waiting: Int { lock.lock(); defer { lock.unlock() }; return _waiting }

    func set(running: Int, waiting: Int) {
        lock.lock()
        _running = running
        _waiting = waiting
        lock.unlock()
    }


    func addWaiting(_ delta: Int) {
        lock.lock()
        _waiting = max(0, _waiting + delta)
        lock.unlock()
    }


    var text: String { "\(running)跑/\(waiting)等" }
}

















final class CoverFetchGate: @unchecked Sendable {

    static let shared = CoverFetchGate()


    static let limit = 4

    private let lock = NSLock()
    private var running = 0

    func tryAcquire() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard running < Self.limit else { return false }
        running += 1
        return true
    }

    func release() {
        lock.lock()
        running = max(0, running - 1)
        lock.unlock()
    }


    var current: Int {
        lock.lock(); defer { lock.unlock() }
        return running
    }
}
