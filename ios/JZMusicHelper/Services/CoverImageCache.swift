import Foundation
import ImageIO
import UIKit

// MARK: - 封面内存缓存 + 磁盘缓存
//
// 为什么要有内存缓存：列表滚动时 `AsyncImage` 会把同一张封面反复下载/解码（离开屏幕再回来就重来一次），
// 一屏 20 行滚起来流量和 CPU 都在抖。NSCache 系统管淘汰，只留在内存里。
//
// 为什么后来又加了磁盘缓存（老板 r84："打开软件需要加载的东西都特别慢，能不能加载一次以后长时间不用再加载"）：
// 内存缓存一杀进程就没了。实测一首歌的封面 20~50 KB，一屏 20 行、几十上百首常用歌也就几 MB ——
// 落在 Caches 目录里，**下次冷启动直接读盘**（本地 IO，几十毫秒），不用等网络、也不用再求一次 rid_pic。
// 目录用 `Caches`（系统在空间紧张时可以自己清），最多 600 张 / 约 40 MB，超出按最后访问时间淘汰。
//
// 取图顺序：内存 → 磁盘 → 网络（网络成功后同时写内存和磁盘）。
final class CoverImageCache: @unchecked Sendable {

    static let shared = CoverImageCache()

    private let cache = NSCache<NSURL, UIImage>()
    private let lock = NSLock()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]

    /// 磁盘缓存目录（Caches/cover-images）
    private let diskDirectory: URL
    /// 磁盘上限（张）。一套常用曲库的封面远小于这个数
    private let diskLimit = 600

    private init() {
        // 2026-11-21（老板："播放中翻搜索结果，90 秒后 App 直接回桌面"）：
        // 原来 cost 写死 16KB/张，60MB 上限形同虚设，真正生效的只有"300 张"这一个张数上限；
        // 一张 1080 的封面解码就是 4.6MB，300 张 = 1.4GB → jetsam 杀进程。
        // 现在：按**真实解码字节**计费 + 张数/字节双上限 + 内存警告立即清空。
        cache.countLimit = 120
        cache.totalCostLimit = 40 * 1024 * 1024   // 40MB（按真实字节算）

        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        diskDirectory = caches.appendingPathComponent("cover-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)

        // 淘汰放到后台，别拖慢启动
        let dir = diskDirectory
        let limit = diskLimit
        Task.detached(priority: .utility) {
            CoverImageCache.trimDisk(directory: dir, limit: limit)
        }

        // 内存警告：清空内存缓存（必须放在 init 末尾 —— 所有存储属性初始化完之后才能捕获 self）
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil, queue: .main) { [weak self] _ in
            self?.clearMemory()
        }
    }

    /// 只读缓存（同步、不触发下载）
    func cached(_ url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    /// 作废某个 URL 的内存缓存（第 44 轮：用户换了封面 / 重新匹配换了图）。
    ///
    /// 为什么必须有：本地旁车封面是以 `file://…/Cover/<基名>.jpg` 为 key 的，
    /// 同一个基名换了字节、**key 却没变** —— 不清掉就会一直显示旧图（"改了没反应"）。
    func invalidate(url: URL) {
        cache.removeObject(forKey: url as NSURL)
        lock.lock()
        inFlight[url]?.cancel()
        inFlight[url] = nil
        lock.unlock()
    }

    /// 本地文件封面（`Download/Cover/<基名>.jpg`）：已下载/导入的歌离线也要有图。
    /// 走同一套内存缓存，key 用文件 URL，互不干扰。
    func image(forFile url: URL) async -> UIImage? {
        if let hit = cached(url) { return hit }
        // 读盘 + 降采样都放到后台：这个方法是列表每一行的 `.task`（主线程）里调的，
        // 在主线程读几 MB 的 jpg 再降采样，就是"打开下载页 / 刚导入完卡一下"的直接来源。
        let decoded: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return await Self.decode(data, maxPixel: Self.maxDisplayPixel,
                                     tag: url.lastPathComponent)
        }.value
        guard let img = decoded else { return nil }
        store(img, for: url)
        return img
    }

    /// 取图：内存 → 磁盘 → 网络（同一 URL 并发只下一次）
    ///
    /// - Parameter maxPixel: 解码后最长边。默认 `maxDisplayPixel`（列表封面够用）。
    ///   **整屏大的图（Banner）必须传更大的值**：老板 2026-12-10「BANNER 的图片为什么也这么模糊」——
    ///   全 App 都在 300px 上解码，而 Banner 光显示宽度就要 1179px（393pt × @3x），
    ///   等于把 300px 的图拉大四倍，当然糊。
    ///   不同尺寸走不同的缓存键（`#px` 后缀），互不覆盖；磁盘与网络仍用原始 URL，原图只存一份。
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

            // ① 磁盘：冷启动就能命中，不用等网络（读出来也降采样，磁盘上可能是原图）
            if let onDisk = await Self.loadFromDisk(url, directory: diskDirectory,
                                                    maxPixel: maxPixel) {
                self.store(onDisk, for: key)
                return onDisk
            }

            // ② 网络：整条取图链过**全局并发闸**（一次最多 `CoverFetchGate.limit` 张）
            //
            // 老板 2026-12-09：广场改三列后一屏可见封面从约 5 张变 9 张，怕别的机型内存吃不住。
            // 拿不到名额就 30ms 后再问，最多等 10 秒；等不到本次放弃（显示占位，下次出现会重试），
            // **不会**把这封面标成"永久失败"。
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

    /// 同一张远程图、不同解码尺寸 → 不同的本地缓存键。
    /// 用 `#` 片段做后缀：**HTTP 请求不会带 fragment**，所以服务器收到的 URL 不变，
    /// 只有本地的内存缓存/inFlight 会被区分开。
    private static func keyURL(_ url: URL, maxPixel: Int) -> URL {
        guard maxPixel != maxDisplayPixel else { return url }
        return URL(string: url.absoluteString + "#px\(maxPixel)") ?? url
    }

    /// 列表/播放页真正显示的最大边长。所有封面解码到这个尺寸就够，多出来的全是浪费内存。
    static let maxDisplayPixel = 300

    /// 单张兜底全图解码允许的最大像素数（1600 万 ≈ 4000×4000）。
    ///
    /// 为什么要有这个数：兜底走的是"解全图再缩"，一张 4000×4000 的图解码就是 64MB。
    /// 超过这个数的图不让它走全图路径 —— 不是放弃封面，而是先换更省内存的
    /// `subsample` 重试；真解不出来才算坏图（那时显示占位是事实，不是降级）。
    private static let maxFallbackPixels = 16_000_000

    func store(_ image: UIImage, for url: URL) {
        cache.setObject(image, forKey: url as NSURL, cost: Self.decodedBytes(of: image))
    }

    /// 一张图真正占多少内存（CGImage 的 bytesPerRow × height），而不是拍脑袋的常数
    static func decodedBytes(of image: UIImage) -> Int {
        guard let cg = image.cgImage else {
            return Int(image.size.width * image.size.height * 4)
        }
        return cg.bytesPerRow * cg.height
    }

    /// 降采样解码（**快路径**）：ImageIO 直接按目标边长解码，内存峰值最低
    /// （1500×1500 的专辑图解码成 300 只要 1/25 的内存）。
    ///
    /// 2026-12-07 改：这里**不再退 `UIImage(data:)` 全尺寸解码**。
    /// 原来那一行是"缩略图生成失败就整张解出来"，一张 3000×3000 就是 36MB，
    /// 歌单广场一屏 30 张、下滑时同时解，几张就能把峰值顶到 GB 级被系统秒杀。
    /// 现在失败先换 `subsample` 再试一次（更省内存的另一条 ImageIO 路径），
    /// 还不行就返回 nil —— 真解不出来的坏图不算"降级"。
    static func downsample(_ data: Data, maxPixel: Int = 300) -> UIImage? {
        if let fast = thumbnail(data, maxPixel: maxPixel) { return fast }
        // 第二条 ImageIO 路径：先按 1/4 下采样再解，峰值只有整图的 1/16
        if let sub = thumbnail(data, maxPixel: maxPixel, subsample: 4) { return sub }
        return nil
    }

    /// 取图专用解码：快路径 → subsample 重试 → **限并发的全图兜底**。
    ///
    /// 兜底那一步是唯一会解整张原图的地方，所以它必须过 `ImageDecodeGate`
    /// （默认同时最多 2 张在解，其余排队等）。**排队 ≠ 丢弃**：
    /// 30 张封面会按顺序全部解出来，只是不会 30 张同时挤在内存里。
    static func decode(_ data: Data, maxPixel: Int, tag: String) async -> UIImage? {
        if let fast = downsample(data, maxPixel: maxPixel) { return fast }

        // 尺寸读不出来 / 超过上限：连「解全图再缩」都不做（一张 64MB，风险大于收益）。
        // 注意这不是"降级"——缩小图那两条 ImageIO 路径已经都试过了，这种数据本身就解不出来。
        guard let size = pixelSize(data), size.width > 0, size.height > 0,
              size.width * size.height <= maxFallbackPixels else {
            LaunchBreadcrumbs.event("解码", "跳过 \(tag) \(pixelLabel(data)) \(data.count)B")
            return nil
        }

        DecodeGauge.shared.addWaiting(1)
        defer { DecodeGauge.shared.addWaiting(-1) }

        // 排队最多 30 秒（600 × 50ms）。**不是丢弃**，只是不 30 张同时解。
        // 用轮询而不是 continuation：后者在调用方 Task 被取消时不会自动 resume，
        // Swift 会按 "leaked its continuation" 直接崩——比这里省的那点开销严重得多。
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

    /// 兜底：解整张原图 → **立刻**画到 maxPixel 的位图上 → 全图当场释放。
    /// 返回的是小图（约 300×300），所以进 NSCache 后 cost 也只有几百 KB。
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

    /// ImageIO 缩略图（可带 subsample）。失败返回 nil，**绝不**退回全尺寸解码。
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

    /// 原图像素尺寸（不解码，只读头部）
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

    /// 把封面数据压到合适边长再落盘（写 `Cover/` 旁车用）：
    /// 原图 1500–3000px 的专辑图解码一次就是 9–36MB，既占磁盘也占内存。
    ///
    /// 这里走的是**同步**快路径（缩略图 + subsample），不排队也不解全图 ——
    /// 调用点都在下载/导入链路（并发低、单张），不值得为它引入等待。
    /// 真解不出来时返回原 data（封面字节仍然完整，只是没压小）。
    static func compressedCoverData(_ data: Data, maxPixel: Int = 600) -> Data {
        guard let image = downsample(data, maxPixel: maxPixel) else { return data }
        return image.jpegData(compressionQuality: 0.85) ?? data
    }

    /// 内存警告 / 后台时清空（缓存本来就可重建）
    func clearMemory() {
        cache.removeAllObjects()
    }

    /// 按**歌曲**取封面（列表行与播放页共用同一条链，r65 老板反馈 ① 就修在这里）：
    ///   1. 已下载 → 下载时一起存的本地封面（无网络也有图）
    ///   2. 歌曲自带的 `picURL`（若没有/已失效，`CoverResolver` 会用「歌名 + 歌手」去 QQ 兜底）
    ///   3. 兜底解析出来的 URL 也加载失败 → 忽略原图，强制再兜底一次
    ///
    /// 旧版播放页只读 `song.picURL`，所以"列表里有封面、进播放页却是空占位"
    /// （网易/酷我大量歌曲 picURL 为空，全靠 CoverResolver 才有图）。
    func image(for song: Song) async -> UIImage? {
        if let local = DownloadManager.shared.localCoverURL(for: song),
           let img = await image(forFile: local) {
            return img
        }

        let resolved = await CoverResolver.shared.coverURL(for: song)
        if let raw = resolved, let url = URL(string: raw), let image = await loadWithRetry(url) {
            return image
        }
        // 这个地址加载不出来（404 / CDN 拒绝 / 解码失败）：拉黑它，再走下一级兜底。
        // 不拉黑的话，缓存里那个坏地址会被反复返回，固定几首歌就永远没有封面（老板 r90 的截图）。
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

        // 最后一道：直接用歌曲自带的 picURL。
        // 2026-12-10（录屏："切歌不换封面"）：有些歌 resolver 兜不下来，但地址本身是好的，
        // 少了这一道就永久停在占位图。
        let direct = song.picURL ?? ""
        if !direct.isEmpty, direct != resolved, direct != fallback,
           let url = URL(string: direct), let image = await loadWithRetry(url) {
            return image
        }
        return nil
    }

    /// 单张封面：失败后 400ms 再试一次。
    /// 弱网 / CDN 抖动时第一次经常空手而归，而封面加载失败会一直停在占位图（录屏里的现象）。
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

    // MARK: 磁盘读写（全部在后台任务里调用）

    private static func fileURL(for url: URL, directory: URL) -> URL {
        // 文件名用 URL 的 MD5：`Digest.md5Hex`（APIClient.swift 里那个，酷狗签名同款）。
        // 不能用 `hashValue`——Swift 的字符串哈希每次启动都换种子，重启后文件名全变，缓存等于没有。
        let name = Digest.md5Hex(url.absoluteString)
        return directory.appendingPathComponent(name).appendingPathExtension("img")
    }

    private static func loadFromDisk(_ url: URL, directory: URL,
                                     maxPixel: Int = 300) async -> UIImage? {
        let file = fileURL(for: url, directory: directory)
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        // 顺手刷一下修改时间：淘汰按"最后访问"排序，常用的封面不会被清掉
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return await decode(data, maxPixel: maxPixel, tag: "磁盘")
    }

    private static func saveToDisk(_ data: Data, url: URL, directory: URL) {
        let file = fileURL(for: url, directory: directory)
        try? data.write(to: file, options: .atomic)
    }

    /// 超出上限时删掉最久没被访问的那些（按修改时间升序）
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

// MARK: - 解码并发闸（2026-12-07）

/// 同时最多几张**全图兜底**在解。
///
/// 为什么只闸兜底、不闸正常路径：正常路径是 ImageIO 流式缩略图，一张 300px 只有 360KB，
/// 30 张一起跑也就 10MB；兜底那条会解整张原图（4000×4000 = 64MB），
/// 不限并发的话 30 张同时解就是 2GB 起步 —— 那就是 jetsam。
///
/// **排队不丢弃**：每一张都会轮到，只是不会同时挤在内存里。
/// 上限 2 是实测的折中：1 张会让首次下滑的封面出得偏慢，3 张以上峰值又开始接近危险区。
///
/// 为什么是 `tryAcquire` 轮询而不是 continuation 排队：见 `decode` 里的注释
/// （调用方 Task 被取消时 continuation 不会 resume，会按泄露直接崩）。
actor ImageDecodeGate {

    static let shared = ImageDecodeGate()

    private let limit = 2
    private var running = 0

    /// 尝试占一个名额。**不挂起**，占不到返回 false，由调用方隔一会儿再问。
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

/// 给 `state.log` 快照读的闸门水位（不加锁会跟 actor 抢线程，这里只要一个近似值）。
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

    /// 排队人数（进 / 出兜底路径时 ±1）
    func addWaiting(_ delta: Int) {
        lock.lock()
        _waiting = max(0, _waiting + delta)
        lock.unlock()
    }

    /// 快照里的一格：`2跑/27等`
    var text: String { "\(running)跑/\(waiting)等" }
}

// MARK: - 封面取图并发闸（2026-12-09）

/// 全 App 同时最多几张封面在「网络 + 解码」。
///
/// 老板 2026-12-09：「写死一个请求封面的并发数量限制，一次最多请求 n 个封面，
/// 这样就不会导致爆栈闪退，以后再修改兼容性也会非常好」。
///
/// 与 `ImageDecodeGate` 的分工（两道闸，别合并）：
/// - `ImageDecodeGate`（上限 2）只闸**全图兜底解码**——一张 4000×4000 就是 64MB；
/// - 这里闸**整条取图链**：一屏 9 张封面不会同时起 9 个请求 + 9 次解码。
///
/// **上限 4**：广场三列时一屏最多 9 张，4 路并发能在半屏内把可见封面填满，
/// 峰值内存约 4×360KB。要调只改 `limit` 这一个数，别在调用点散着改。
///
/// 排队纪律与 `decode` 一致：**轮询，不用 continuation**——
/// 调用方 Task 被取消时 continuation 不会 resume，Swift 会按泄露直接崩（v2.4.194 的教训）。
final class CoverFetchGate: @unchecked Sendable {

    static let shared = CoverFetchGate()

    /// 全 App 封面取图并发上限（写死）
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

    /// 当前在途张数（诊断用；不参与判断）
    var current: Int {
        lock.lock(); defer { lock.unlock() }
        return running
    }
}
