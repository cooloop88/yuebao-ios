import Foundation
import UIKit

enum AppPaths {
    static let fm = FileManager.default
    static var documents: URL { fm.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var root: URL { documents.appendingPathComponent("YueBao", isDirectory: true) }
    static var raw: URL { root.appendingPathComponent("raw", isDirectory: true) }
    static var unpacked: URL { root.appendingPathComponent("unpacked", isDirectory: true) }
    static var imports: URL { root.appendingPathComponent("imports", isDirectory: true) }
    static var cache: URL { root.appendingPathComponent("cache", isDirectory: true) }
    static var images: URL { cache.appendingPathComponent("images", isDirectory: true) }

    static func ensure() {
        for u in [root, raw, unpacked, imports, cache, images] {
            try? fm.createDirectory(at: u, withIntermediateDirectories: true, attributes: nil)
        }
    }

    static func rawFile(id: String, kind: AssetKind) -> URL {
        return raw.appendingPathComponent(id, isDirectory: true).appendingPathComponent(kind.rawName)
    }
    static func unpackedDir(id: String, kind: AssetKind) -> URL {
        let name: String
        switch kind {
        case .play: name = "play"
        case .acc: name = "acc"
        case .sing: name = "sing"
        }
        return unpacked.appendingPathComponent(id, isDirectory: true).appendingPathComponent(name, isDirectory: true)
    }
}

enum AssetKind: String, CaseIterable {
    case play
    case acc
    case sing

    var title: String {
        switch self {
        case .play: return "主谱"
        case .acc: return "伴奏"
        case .sing: return "唱谱"
        }
    }
    var rawName: String {
        switch self {
        case .play: return "play.ccmz"
        case .acc: return "acc.ccmz"
        case .sing: return "sing.ccmz"
        }
    }
}

// MARK: - 用户设置
final class SettingsStore {
    static let shared = SettingsStore()
    private let d = UserDefaults.standard

    private func str(_ k: String, _ def: String = "") -> String { return d.string(forKey: "yb." + k) ?? def }
    private func setStr(_ k: String, _ v: String) { d.set(v, forKey: "yb." + k) }
    private func int(_ k: String, _ def: Int) -> Int { return d.object(forKey: "yb." + k) == nil ? def : d.integer(forKey: "yb." + k) }
    private func float(_ k: String, _ def: CGFloat) -> CGFloat { return d.object(forKey: "yb." + k) == nil ? def : CGFloat(d.double(forKey: "yb." + k)) }
    private func bool(_ k: String, _ def: Bool) -> Bool { return d.object(forKey: "yb." + k) == nil ? def : d.bool(forKey: "yb." + k) }

    var darkMode: Bool {
        get { return d.bool(forKey: "yb.darkMode") }
        set { d.set(newValue, forKey: "yb.darkMode") }
    }
    var noteColorHex: String { get { str("noteColor") } set { setStr("noteColor", newValue) } }
    var cursorColorHex: String { get { str("cursorColor") } set { setStr("cursorColor", newValue) } }
    var bgColorHex: String { get { str("bgColor") } set { setStr("bgColor", newValue) } }
    var useBgImage: Bool { get { bool("useBgImage", false) } set { d.set(newValue, forKey: "yb.useBgImage") } }
    var displayMode: String { get { str("displayMode", "staff") } set { setStr("displayMode", newValue) } }   // staff / jianpu / sing
    var fixedDo: Bool { get { bool("fixedDo", false) } set { d.set(newValue, forKey: "yb.fixedDo") } }
    var singleLine: Bool { get { bool("singleLine", false) } set { d.set(newValue, forKey: "yb.singleLine") } }
    var showFinger: Bool { get { bool("showFinger", true) } set { d.set(newValue, forKey: "yb.showFinger") } }
    var showLyrics: Bool { get { bool("showLyrics", true) } set { d.set(newValue, forKey: "yb.showLyrics") } }
    var showMeasureNum: Bool { get { bool("showMeasureNum", true) } set { d.set(newValue, forKey: "yb.showMeasureNum") } }
    var metronomeOn: Bool { get { bool("metronomeOn", false) } set { d.set(newValue, forKey: "yb.metronomeOn") } }
    var metronomeSound: Int { get { int("metronomeSound", 0) } set { d.set(newValue, forKey: "yb.metronomeSound") } }
    var metronomeVolume: CGFloat { get { float("metronomeVolume", 0.8) } set { d.set(Double(newValue), forKey: "yb.metronomeVolume") } }
    var countIn: Bool { get { bool("countIn", true) } set { d.set(newValue, forKey: "yb.countIn") } }
    var soundfont: Int { get { int("soundfont", 0) } set { d.set(newValue, forKey: "yb.soundfont") } }   // 0=Yamaha 1=TimGM_CN
    var tapSound: Bool { get { bool("tapSound", true) } set { d.set(newValue, forKey: "yb.tapSound") } }
    var speedRate: CGFloat { get { float("speedRate", 1.0) } set { d.set(Double(newValue), forKey: "yb.speedRate") } }
    var transpose: Int { get { int("transpose", 0) } set { d.set(newValue, forKey: "yb.transpose") } }
    var octaveShift: Int { get { int("octaveShift", 0) } set { d.set(newValue, forKey: "yb.octaveShift") } }
    var showTitle: Bool { get { bool("showTitle", true) } set { d.set(newValue, forKey: "yb.showTitle") } }
    var lastAccompanimentType: Int { get { int("accType", 0) } set { d.set(newValue, forKey: "yb.accType") } } // 0=伴奏 1=原唱
    var autoLoopPhrase: Bool { get { bool("autoLoopPhrase", false) } set { d.set(newValue, forKey: "yb.autoLoopPhrase") } }
    var handMode: String { get { str("handMode", "both") } set { setStr("handMode", newValue) } }                 // both / right / left
    var backingMode: String { get { str("backingMode", "accompaniment") } set { setStr("backingMode", newValue) } } // none / accompaniment / vocal / sing
    var bgImageName: String { get { str("bgImageName", "main_bg") } set { setStr("bgImageName", newValue) } }       // main_bg / img / img_1
}

// MARK: - 下载记录
struct AssetState {
    var state: String = "none"   // none / queued / downloading / paused / done / failed
    var progress: Double = 0     // 0...1
    var received: Int64 = 0
    var total: Int64 = 0
    var dir: String = ""
    var error: String = ""

    var isDone: Bool { state == "done" }
    var isActive: Bool { state == "downloading" || state == "queued" }
}

struct DownloadRecord {
    var item: [String: Any]
    var play = AssetState()
    var acc = AssetState()
    var sing = AssetState()
    var updatedAt: TimeInterval = Date().timeIntervalSince1970

    var learningId: String { (item["learning_id"] as? String) ?? "\((item["learning_id"] as? NSNumber)?.stringValue ?? "")" }
    func asset(_ k: AssetKind) -> AssetState {
        switch k { case .play: return play; case .acc: return acc; case .sing: return sing }
    }
    mutating func setAsset(_ k: AssetKind, _ s: AssetState) {
        switch k { case .play: play = s; case .acc: acc = s; case .sing: sing = s }
    }
}

// MARK: - 本地数据仓库
final class LibraryStore {
    static let shared = LibraryStore()

    var homeConfig = HomeConfig()
    private(set) var tabs: [OpernTab] = []
    private var opernCache: [String: [String: Any]] = [:]
    private(set) var favorites: [String] = []
    private(set) var recents: [[String: Any]] = []
    private(set) var imports: [[String: Any]] = []
    private(set) var downloads: [String: DownloadRecord] = [:]
    private(set) var searchHistory: [String] = []

    private var cacheQueue = DispatchQueue(label: "yb.library.io")
    private let lock = NSRecursiveLock()

    private init() {
        AppPaths.ensure()
        loadAll()
    }

    private var root: URL { AppPaths.root }
    private func file(_ name: String) -> URL { root.appendingPathComponent(name) }

    private func loadAll() {
        if let d = try? Data(contentsOf: file("operens.json")), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] {
            for (k, v) in o { if let dd = v as? [String: Any] { opernCache[k] = dd } }
        }
        if let d = try? Data(contentsOf: file("tabs.json")), let a = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] {
            tabs = a.map { OpernTab(id: $0.i("id"), name: $0.s("name"), img: $0.s("img")) }
        }
        if let d = try? Data(contentsOf: file("favorites.json")), let a = (try? JSONSerialization.jsonObject(with: d)) as? [String] { favorites = a }
        if let d = try? Data(contentsOf: file("recents.json")), let a = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] { recents = a }
        if let d = try? Data(contentsOf: file("imports.json")), let a = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] { imports = a }
        if let d = try? Data(contentsOf: file("downloads.json")), let a = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] {
            for o in a {
                var rec = DownloadRecord(item: o.dict("item") ?? [:])
                rec.play = parseAsset(o.dict("play") ?? [:])
                rec.acc = parseAsset(o.dict("acc") ?? [:])
                rec.sing = parseAsset(o.dict("sing") ?? [:])
                rec.updatedAt = o.d("updatedAt")
                // 上次退出时未完成的任务重置为暂停
                for k in AssetKind.allCases {
                    var s = rec.asset(k)
                    if s.isActive { s.state = "paused"; rec.setAsset(k, s) }
                }
                if !rec.learningId.isEmpty { downloads[rec.learningId] = rec }
            }
        }
        if let a = UserDefaults.standard.stringArray(forKey: "yb.searchHistory") { searchHistory = a }
    }

    private func parseAsset(_ o: [String: Any]) -> AssetState {
        var s = AssetState()
        s.state = o.s("state")
        if s.state.isEmpty { s.state = "none" }
        s.progress = o.d("progress")
        s.received = Int64(o.d("received"))
        s.total = Int64(o.d("total"))
        s.dir = o.s("dir")
        s.error = o.s("error")
        return s
    }

    private func assetDict(_ s: AssetState) -> [String: Any] {
        return ["state": s.state, "progress": s.progress, "received": Double(s.received), "total": Double(s.total), "dir": s.dir, "error": s.error]
    }

    private func save(_ name: String, _ obj: Any) {
        let url = file(name)
        cacheQueue.async {
            if let data = try? JSONSerialization.data(withJSONObject: obj, options: []) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private func saveDownloads() {
        let arr: [[String: Any]] = downloads.values.map { rec in
            return ["item": rec.item, "play": assetDict(rec.play), "acc": assetDict(rec.acc), "sing": assetDict(rec.sing), "updatedAt": rec.updatedAt]
        }
        save("downloads.json", arr)
    }

    // MARK: 曲谱缓存
    func cacheOperns(_ items: [OpernItem]) {
        lock.lock()
        for it in items where !it.learningId.isEmpty {
            opernCache[it.learningId] = it.raw
        }
        if opernCache.count > 800 {
            // 保留仍有下载记录/收藏的条目，其余按插入顺序裁剪（字典无序，简单保留前 600 个）
            let keep = Set(downloads.keys).union(favorites)
            var kept: [String: [String: Any]] = [:]
            for (k, v) in opernCache { if keep.contains(k) || kept.count < 600 { kept[k] = v } }
            opernCache = kept
        }
        let snapshot = opernCache
        lock.unlock()
        save("operens.json", snapshot)
    }

    func cacheOpern(_ item: OpernItem) { cacheOperns([item]) }

    func cachedOpern(_ id: String) -> OpernItem? {
        lock.lock(); defer { lock.unlock() }
        if let raw = opernCache[id] { return OpernItem(raw: raw) }
        return nil
    }

    /// 全部已缓存曲目（搜索用）
    func allCachedOperns() -> [OpernItem] {
        lock.lock(); defer { lock.unlock() }
        return opernCache.values.map { OpernItem(raw: $0) }
    }

    func cacheTabs(_ t: [OpernTab]) {
        tabs = t
        save("tabs.json", t.map { ["id": $0.id, "name": $0.name, "img": $0.img] })
    }

    var cachedTabs: [OpernTab] { return tabs }

    // MARK: 收藏
    func isFavorite(_ id: String) -> Bool { lock.lock(); defer { lock.unlock() }; return favorites.contains(id) }

    func toggleFavorite(_ item: OpernItem) -> Bool {
        let id = item.learningId
        guard !id.isEmpty else { return false }
        lock.lock()
        var added = false
        if let idx = favorites.firstIndex(of: id) { favorites.remove(at: idx) } else { favorites.insert(id, at: 0); added = true; opernCache[id] = item.raw }
        let fav = favorites
        let snap = opernCache
        lock.unlock()
        save("favorites.json", fav)
        save("operens.json", snap)
        NotificationCenter.default.post(name: .ybLibraryChanged, object: nil)
        return added
    }

    func favoriteItems() -> [OpernItem] {
        lock.lock(); defer { lock.unlock() }
        return favorites.compactMap { id in
            if let raw = opernCache[id] { return OpernItem(raw: raw) }
            if let rec = downloads[id] { return OpernItem(raw: rec.item) }
            return nil
        }
    }

    // MARK: 最近打开
    func addRecent(_ item: OpernItem) {
        guard !item.learningId.isEmpty else { return }
        lock.lock()
        recents.removeAll { (($0["learning_id"] as? String) ?? "") == item.learningId || "\(($0["learning_id"] as? NSNumber)?.stringValue ?? "")" == item.learningId }
        recents.insert(item.raw, at: 0)
        if recents.count > 30 { recents = Array(recents.prefix(30)) }
        opernCache[item.learningId] = item.raw
        let snap = recents
        let cacheSnap = opernCache
        lock.unlock()
        save("recents.json", snap)
        save("operens.json", cacheSnap)
        NotificationCenter.default.post(name: .ybLibraryChanged, object: nil)
    }

    func recentItems() -> [OpernItem] {
        lock.lock(); defer { lock.unlock() }
        return recents.map { OpernItem(raw: $0) }
    }

    // MARK: 下载记录
    func record(_ id: String) -> DownloadRecord? {
        lock.lock(); defer { lock.unlock() }
        return downloads[id]
    }

    var allRecords: [DownloadRecord] {
        lock.lock(); defer { lock.unlock() }
        return downloads.values.sorted { $0.updatedAt > $1.updatedAt }
    }

    func downloadedRecords() -> [DownloadRecord] {
        return allRecords.filter { $0.play.isDone || $0.acc.isDone || $0.sing.isDone }
    }

    @discardableResult
    func ensureRecord(_ item: OpernItem) -> DownloadRecord {
        lock.lock(); defer { lock.unlock() }
        let id = item.learningId
        if var r = downloads[id] {
            // 更新条目 raw
            r.item = item.raw
            downloads[id] = r
            opernCache[id] = item.raw
            return r
        }
        var r = DownloadRecord(item: item.raw)
        downloads[id] = r
        opernCache[id] = item.raw
        return r
    }

    func updateAsset(_ id: String, kind: AssetKind, item: OpernItem?, _ mutate: (inout AssetState) -> Void) {
        lock.lock()
        if downloads[id] == nil, let it = item {
            downloads[id] = DownloadRecord(item: it.raw)
            opernCache[id] = it.raw
        }
        guard var rec = downloads[id] else { lock.unlock(); return }
        if let it = item { rec.item = it.raw }
        var s = rec.asset(kind)
        mutate(&s)
        rec.setAsset(kind, s)
        rec.updatedAt = Date().timeIntervalSince1970
        downloads[id] = rec
        let snap = downloads
        lock.unlock()
        saveDownloads()
        let _ = snap
        DispatchQueue.main.async { NotificationCenter.default.post(name: .ybDownloadChanged, object: nil) }
    }

    func removeRecord(_ id: String) {
        lock.lock()
        downloads[id] = nil
        lock.unlock()
        saveDownloads()
        try? AppPaths.fm.removeItem(at: AppPaths.raw.appendingPathComponent(id, isDirectory: true))
        try? AppPaths.fm.removeItem(at: AppPaths.unpacked.appendingPathComponent(id, isDirectory: true))
        DispatchQueue.main.async { NotificationCenter.default.post(name: .ybDownloadChanged, object: nil) }
    }

    /// 下载完成后的解包目录是否存在可用文件
    func localDir(id: String, kind: AssetKind) -> URL? {
        guard let rec = record(id), rec.asset(kind).isDone else { return nil }
        var dir = AppPaths.unpackedDir(id: id, kind: kind)
        if !rec.asset(kind).dir.isEmpty { dir = URL(fileURLWithPath: rec.asset(kind).dir) }
        return AppPaths.fm.fileExists(atPath: dir.path) ? dir : nil
    }

    // MARK: 本地导入（.ccmz / 上传资源）
    func addImport(url: URL, name: String? = nil) -> String? {
        AppPaths.ensure()
        let id = UUID().uuidString
        let dstDir = AppPaths.imports.appendingPathComponent(id, isDirectory: true)
        do {
            try AppPaths.fm.createDirectory(at: dstDir, withIntermediateDirectories: true, attributes: nil)
            let dst = dstDir.appendingPathComponent("score.ccmz")
            try AppPaths.fm.copyItem(at: url, to: dst)
            let display = name ?? url.deletingPathExtension().lastPathComponent
            let entry: [String: Any] = ["id": id, "name": display, "date": Date().timeIntervalSince1970]
            lock.lock(); imports.insert(entry, at: 0); let snap = imports; lock.unlock()
            save("imports.json", snap)
            NotificationCenter.default.post(name: .ybLibraryChanged, object: nil)
            return id
        } catch {
            return nil
        }
    }

    func importFileURL(id: String) -> URL {
        return AppPaths.imports.appendingPathComponent(id, isDirectory: true).appendingPathComponent("score.ccmz")
    }

    func removeImport(id: String) {
        lock.lock(); imports.removeAll { ($0["id"] as? String) == id }; let snap = imports; lock.unlock()
        save("imports.json", snap)
        try? AppPaths.fm.removeItem(at: AppPaths.imports.appendingPathComponent(id, isDirectory: true))
        NotificationCenter.default.post(name: .ybLibraryChanged, object: nil)
    }

    // MARK: 搜索历史
    func addSearch(_ kw: String) {
        let k = kw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { return }
        lock.lock()
        searchHistory.removeAll { $0 == k }
        searchHistory.insert(k, at: 0)
        if searchHistory.count > 20 { searchHistory = Array(searchHistory.prefix(20)) }
        let snap = searchHistory
        lock.unlock()
        UserDefaults.standard.set(snap, forKey: "yb.searchHistory")
    }

    func clearSearchHistory() {
        lock.lock(); searchHistory = []; lock.unlock()
        UserDefaults.standard.removeObject(forKey: "yb.searchHistory")
    }
}

// MARK: - 下载管理器
final class DownloadManager: NSObject, URLSessionDownloadDelegate {
    static let shared = DownloadManager()

    private var session: URLSession!
    private var tasks: [Int: (id: String, kind: AssetKind)] = [:]
    private var active: [String: URLSessionDownloadTask] = [:]
    private var resumeData: [String: Data] = [:]
    private var extracting: Set<String> = []

    private override init() {
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 1800
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 1
        q.name = "yb.download.delegate"
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: q)
    }

    private func key(_ id: String, _ kind: AssetKind) -> String { return id + "_" + kind.rawValue }

    func url(for item: OpernItem, kind: AssetKind) -> String {
        switch kind {
        case .play: return item.playUrl
        case .acc: return item.accUrl
        case .sing: return item.singUrl
        }
    }

    func start(item: OpernItem, kind: AssetKind) {
        let id = item.learningId
        guard !id.isEmpty else { return }
        let k = key(id, kind)
        if extracting.contains(k) { return }
        if let rec = LibraryStore.shared.record(id) {
            let s = rec.asset(kind)
            if s.state == "downloading" || s.state == "queued" || s.state == "done" { return }
        }
        let urlStr = url(for: item, kind: kind)
        guard !urlStr.isEmpty, let u = URL(string: urlStr) else {
            LibraryStore.shared.updateAsset(id, kind: kind, item: item) { $0.state = "failed"; $0.error = "资源地址为空" }
            return
        }
        LibraryStore.shared.ensureRecord(item)
        LibraryStore.shared.updateAsset(id, kind: kind, item: item) { s in
            s.state = "queued"; s.progress = 0; s.received = 0; s.total = 0; s.error = ""
        }
        let tk = k
        if let d = resumeData[tk] {
            resumeData[tk] = nil
            let t = session.downloadTask(withResumeData: d)
            register(t, id: id, kind: kind)
            t.resume()
        } else {
            var req = URLRequest(url: u)
            req.setValue("okhttp/3.12.0", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 1800
            let t = session.downloadTask(with: req)
            register(t, id: id, kind: kind)
            t.resume()
        }
    }

    private func register(_ t: URLSessionDownloadTask, id: String, kind: AssetKind) {
        tasks[t.taskIdentifier] = (id, kind)
        active[key(id, kind)] = t
        LibraryStore.shared.updateAsset(id, kind: kind, item: nil) { $0.state = "downloading" }
    }

    func pause(id: String, kind: AssetKind) {
        let k = key(id, kind)
        guard let t = active[k] else {
            if let rec = LibraryStore.shared.record(id), rec.asset(kind).state == "queued" {
                LibraryStore.shared.updateAsset(id, kind: kind, item: nil) { if !$0.isDone { $0.state = "paused" } }
            }
            return
        }
        t.cancel { [weak self] data in
            if let d = data { self?.resumeData[k] = d }
        }
        active[k] = nil
        if let rec = LibraryStore.shared.record(id), !rec.asset(kind).isDone {
            LibraryStore.shared.updateAsset(id, kind: kind, item: nil) { $0.state = "paused" }
        }
    }

    func cancel(id: String, kind: AssetKind) {
        let k = key(id, kind)
        active[k]?.cancel()
        active[k] = nil
        resumeData[k] = nil
        extracting.remove(k)
        if let rec = LibraryStore.shared.record(id), !rec.asset(kind).isDone {
            LibraryStore.shared.updateAsset(id, kind: kind, item: nil) { s in
                s.state = "none"; s.progress = 0; s.received = 0; s.total = 0; s.error = ""
            }
        }
    }

    func deleteDownloaded(id: String, kind: AssetKind) {
        cancel(id: id, kind: kind)
        try? AppPaths.fm.removeItem(at: AppPaths.rawFile(id: id, kind: kind))
        try? AppPaths.fm.removeItem(at: AppPaths.unpackedDir(id: id, kind: kind))
        LibraryStore.shared.updateAsset(id, kind: kind, item: nil) { s in
            s = AssetState()
        }
    }

    func isBusy() -> Bool { return !active.isEmpty || !extracting.isEmpty }

    // MARK: URLSessionDownloadDelegate
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let info = tasks[downloadTask.taskIdentifier], let rec = LibraryStore.shared.record(info.id) else { return }
        if rec.asset(info.kind).isDone { return }
        var prog = 0.0
        if totalBytesExpectedToWrite > 0 { prog = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) }
        LibraryStore.shared.updateAsset(info.id, kind: info.kind, item: nil) { s in
            s.state = "downloading"
            s.received = totalBytesWritten
            s.total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : s.total
            if totalBytesExpectedToWrite > 0 { s.progress = min(1.0, prog) }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let info = tasks[downloadTask.taskIdentifier] else { return }
        let http = downloadTask.response as? HTTPURLResponse
        if let code = http?.statusCode, code >= 400 || code < 200 {
            LibraryStore.shared.updateAsset(info.id, kind: info.kind, item: nil) { s in
                s.state = "failed"; s.error = "HTTP \(code)"
            }
            return
        }
        let k = key(info.id, info.kind)
        active[k] = nil
        tasks[downloadTask.taskIdentifier] = nil
        // 把临时文件移动到 raw 目录
        let dst = AppPaths.rawFile(id: info.id, kind: info.kind)
        do {
            try? AppPaths.fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: nil)
            try? AppPaths.fm.removeItem(at: dst)
            try AppPaths.fm.moveItem(at: location, to: dst)
        } catch {
            LibraryStore.shared.updateAsset(info.id, kind: info.kind, item: nil) { s in
                s.state = "failed"; s.error = "保存文件失败"
            }
            return
        }
        extracting.insert(k)
        LibraryStore.shared.updateAsset(info.id, kind: info.kind, item: nil) { s in
            s.state = "downloading"; s.progress = 1.0; s.total = max(s.total, 0)
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = DownloadManager.extract(learningId: info.id, kind: info.kind, rawFile: dst)
            DispatchQueue.main.async {
                self?.extracting.remove(k)
                LibraryStore.shared.updateAsset(info.id, kind: info.kind, item: nil) { s in
                    switch result {
                    case .success(let dir):
                        s.state = "done"; s.progress = 1.0; s.dir = dir; s.error = ""
                    case .failure(let msg):
                        s.state = "failed"; s.error = msg
                    }
                }
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let err = error as NSError?, let info = tasks[task.taskIdentifier] else { return }
        if err.domain == NSURLErrorDomain && err.code == NSURLErrorCancelled { return } // 由 pause/cancel 处理
        tasks[task.taskIdentifier] = nil
        let k = key(info.id, info.kind)
        active[k] = nil
        if let rec = LibraryStore.shared.record(info.id), rec.asset(info.kind).isDone { return }
        LibraryStore.shared.updateAsset(info.id, kind: info.kind, item: nil) { s in
            s.state = "failed"; s.error = err.localizedDescription
        }
    }

    enum ExtractResult { case success(String); case failure(String) }

    private static func extract(learningId: String, kind: AssetKind, rawFile: URL) -> ExtractResult {
        do {
            let data = try Data(contentsOf: rawFile)
            let archive = try CcmzArchive(rawCcmz: data)
            let dir = AppPaths.unpackedDir(id: learningId, kind: kind)
            try? AppPaths.fm.removeItem(at: dir)
            try AppPaths.fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            switch kind {
            case .play:
                try archive.extractAll(to: dir)
                if !AppPaths.fm.fileExists(atPath: dir.appendingPathComponent("score.json").path) {
                    return .failure("主谱包缺少 score.json")
                }
            case .acc:
                try archive.extract(names: ["accompaniment.mp3", "accompanimentVocal.mp3", "accompaniment.json", "score.json", "midi.json", "phrase.json", "info.json"], to: dir)
                if !AppPaths.fm.fileExists(atPath: dir.appendingPathComponent("accompaniment.mp3").path) {
                    return .failure("伴奏包缺少音频文件")
                }
            case .sing:
                try archive.extract(names: ["singRight.mp3", "score.json", "midi.json", "phrase.json", "info.json"], to: dir)
                if !AppPaths.fm.fileExists(atPath: dir.appendingPathComponent("singRight.mp3").path) {
                    return .failure("唱谱包缺少音频文件")
                }
            }
            return .success(dir.path)
        } catch {
            return .failure((error as? CcmzError)?.errorDescription ?? error.localizedDescription)
        }
    }
}
