import UIKit

/// 已加载的曲谱资源集合
struct ScoreBundle {
    let learningId: String
    let title: String
    let composer: String
    let doc: ScoreDoc
    let midi: MidiDoc
    let fingerArts: [String: [ScoreArt]]
    let phrases: [Phrase]
    let playDir: URL
    let accDir: URL?
    let singDir: URL?
    let item: OpernItem?
    let isImport: Bool
}

enum ScoreLoader {
    /// finger.json 与 score.json 同构，把指法收集成 elemId -> [ScoreArt]
    static func loadFinger(_ dir: URL) -> [String: [ScoreArt]] {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("finger.json")), let doc = ScoreParser.parse(jsonData: data) else { return [:] }
        var out: [String: [ScoreArt]] = [:]
        for part in doc.parts {
            for m in part {
                for n in m.notes where !n.arts.isEmpty {
                    for e in n.elems where !e.id.isEmpty {
                        out[e.id] = (out[e.id] ?? []) + n.arts
                    }
                }
            }
        }
        return out
    }

    /// 没有 midi.json 时（部分导入曲谱包）按 score.json 生成可播放的 MidiDoc
    static func fallbackMidi(from doc: ScoreDoc) -> MidiDoc {
        let m = MidiDoc()
        m.beats = doc.parts.first?.first?.time?.beats ?? 4
        m.beatsUnit = doc.parts.first?.first?.time?.beatUnit ?? 4
        m.tempos = [MidiTempo(tick: 0, tempo: 500000)]
        m.tracks = [MidiTrackInfo(channel: 0, name: "", program: 0)]
        var events: [MidiEvent] = []
        var maxTick = 0
        for (pi, part) in doc.parts.enumerated() {
            var base = 0
            for (mi, meas) in part.enumerated() {
                let dur = max(meas.ticks, 480)
                var mm = MidiMeasureExpanded()
                mm.startTick = base
                mm.duration = dur
                mm.measure = mi
                m.measures[base] = mm
                for n in meas.notes where !n.isRest && !n.elems.isEmpty {
                    let st = base + max(0, n.tick)
                    let dd = max(60, n.ticks > 0 ? n.ticks : 480)
                    for e in n.elems {
                        var ev = MidiEvent()
                        ev.tick = st
                        ev.status = 0x90
                        ev.d1 = e.midi
                        ev.d2 = 80
                        ev.track = 0
                        ev.part = pi
                        ev.hasPart = true
                        ev.staff = n.staff
                        ev.hasStaff = true
                        ev.duration = dd
                        ev.hasDuration = true
                        ev.id = e.id
                        ev.elemIds = [e.id]
                        ev.measure = mi
                        ev.hasMeasure = true
                        events.append(ev)
                    }
                }
                base += dur
                maxTick = max(maxTick, base)
            }
        }
        m.events = events
        m.measureInfos = (doc.parts.first ?? []).enumerated().map { (i, meas) in
            MidiMeasureInfo(beats: meas.time?.beats ?? 4, number: "\(i + 1)", fifths: meas.fifths ?? doc.fifths, beatUnit: meas.time?.beatUnit ?? 4)
        }
        m.totalTicks = maxTick
        m.buildNotes()
        return m
    }

    static func load(playDir: URL, accDir: URL?, singDir: URL?, learningId: String, item: OpernItem?, title fallbackTitle: String, composer fallbackComposer: String = "", isImport: Bool) -> ScoreBundle? {
        guard let sd = try? Data(contentsOf: playDir.appendingPathComponent("score.json")), let doc = ScoreParser.parse(jsonData: sd) else { return nil }
        var midi: MidiDoc? = nil
        if let md = try? Data(contentsOf: playDir.appendingPathComponent("midi.json")), !md.isEmpty {
            midi = MidiParser.parse(jsonData: md)
        }
        if midi == nil, let ad = accDir, let md = try? Data(contentsOf: ad.appendingPathComponent("midi.json")), !md.isEmpty {
            midi = MidiParser.parse(jsonData: md)
        }
        if midi == nil, let sgd = singDir, let md = try? Data(contentsOf: sgd.appendingPathComponent("midi.json")), !md.isEmpty {
            midi = MidiParser.parse(jsonData: md)
        }
        let mdoc = midi ?? fallbackMidi(from: doc)

        var phrases: [Phrase] = []
        for d in [accDir, playDir, singDir].compactMap({ $0 }) {
            if let pd = try? Data(contentsOf: d.appendingPathComponent("phrase.json")), !pd.isEmpty {
                let p = PhraseParser.parse(jsonData: pd)
                if !p.isEmpty { phrases = p; break }
            }
        }
        let arts = loadFinger(playDir)
        let t = doc.title.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = t.isEmpty ? (fallbackTitle.isEmpty ? "未命名曲谱" : fallbackTitle) : t
        let c = doc.title.composer.trimmingCharacters(in: .whitespacesAndNewlines)
        let composer = c.isEmpty ? fallbackComposer : c
        return ScoreBundle(learningId: learningId, title: title, composer: composer, doc: doc, midi: mdoc, fingerArts: arts, phrases: phrases, playDir: playDir, accDir: accDir, singDir: singDir, item: item, isImport: isImport)
    }
}

/// 打开曲谱的统一入口（在线曲谱需要先下载主谱；本地导入曲谱解包后打开）
enum PlayerLauncher {
    static func open(item: OpernItem, from vc: UIViewController) {
        let id = item.learningId
        guard !id.isEmpty else { vc.ybAlert("提示", "曲谱信息不完整"); return }
        LibraryStore.shared.addRecent(item)
        if let rec = LibraryStore.shared.record(id), rec.play.isDone, let dir = LibraryStore.shared.localDir(id: id, kind: .play) {
            push(item: item, playDir: dir, from: vc)
            return
        }
        let hud = YBHUD.show("正在下载曲谱…", in: vc.view, progress: 0)
        DownloadManager.shared.start(item: item, kind: .play)
        var token: NSObjectProtocol?
        var finished = false
        token = NotificationCenter.default.addObserver(forName: .ybDownloadChanged, object: nil, queue: .main) { _ in
            guard !finished, let rec = LibraryStore.shared.record(id) else { return }
            let s = rec.play
            if s.isDone, let dir = LibraryStore.shared.localDir(id: id, kind: .play) {
                finished = true
                if let t = token { NotificationCenter.default.removeObserver(t) }
                hud.hide()
                push(item: item, playDir: dir, from: vc)
            } else if s.state == "failed" {
                finished = true
                if let t = token { NotificationCenter.default.removeObserver(t) }
                hud.hide()
                vc.ybConfirm("曲谱下载失败", s.error.isEmpty ? "请检查网络后重试" : s.error, okTitle: "重试") {
                    open(item: item, from: vc)
                }
            } else {
                var p = s.progress
                if p <= 0 && s.total > 0 { p = Double(s.received) / Double(s.total) }
                if s.state == "downloading" && p > 0 {
                    hud.setProgress(p)
                    hud.setText("正在下载曲谱 \(Int(p * 100))%")
                } else if s.state == "paused" {
                    hud.setProgress(nil)
                    hud.setText("已暂停下载，请到「下载」页继续")
                } else {
                    hud.setProgress(nil)
                    hud.setText("正在连接资源…")
                }
            }
        }
    }

    static func push(item: OpernItem, playDir: URL, from vc: UIViewController) {
        let id = item.learningId
        let accDir = LibraryStore.shared.localDir(id: id, kind: .acc)
        let singDir = LibraryStore.shared.localDir(id: id, kind: .sing)
        let hud = YBHUD.show("正在加载曲谱…", in: vc.view)
        DispatchQueue.global(qos: .userInitiated).async {
            let bundle = ScoreLoader.load(playDir: playDir, accDir: accDir, singDir: singDir, learningId: id, item: item, title: item.name, composer: item.composer, isImport: false)
            DispatchQueue.main.async {
                hud.hide()
                guard let b = bundle else {
                    vc.ybAlert("打开失败", "曲谱文件解析失败，请尝试重新下载")
                    return
                }
                vc.ybPush(PlayerViewController(bundle: b))
            }
        }
    }

    /// 导入外部 .ccmz 文件
    static func importFile(url: URL, from vc: UIViewController) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard url.pathExtension.lowercased() == "ccmz" else {
            vc.ybAlert("不支持的格式", "请选择 .ccmz 格式的音悦宝曲谱包")
            return
        }
        let name = url.deletingPathExtension().lastPathComponent
        guard let id = LibraryStore.shared.addImport(url: url, name: name) else {
            vc.ybAlert("导入失败", "无法读取或复制该文件")
            return
        }
        openImport(id: id, name: name, from: vc)
    }

    static func openImport(id: String, name: String, from vc: UIViewController) {
        let src = LibraryStore.shared.importFileURL(id: id)
        let dstDir = src.deletingLastPathComponent().appendingPathComponent("unpacked", isDirectory: true)
        let hud = YBHUD.show("正在解包曲谱…", in: vc.view)
        DispatchQueue.global(qos: .userInitiated).async {
            var err: String? = nil
            let fm = FileManager.default
            if !fm.fileExists(atPath: dstDir.appendingPathComponent("score.json").path) {
                do {
                    let data = try Data(contentsOf: src)
                    let arch = try CcmzArchive(rawCcmz: data)
                    try? fm.removeItem(at: dstDir)
                    try fm.createDirectory(at: dstDir, withIntermediateDirectories: true, attributes: nil)
                    try arch.extractAll(to: dstDir)
                } catch {
                    err = (error as? CcmzError)?.errorDescription ?? error.localizedDescription
                }
            }
            var bundle: ScoreBundle? = nil
            if err == nil {
                bundle = ScoreLoader.load(playDir: dstDir, accDir: dstDir, singDir: nil, learningId: "import_" + id, item: nil, title: name, composer: "", isImport: true)
            }
            DispatchQueue.main.async {
                hud.hide()
                guard let b = bundle else {
                    vc.ybAlert("无法打开曲谱", err ?? "曲谱包内容不完整（缺少 score.json 或格式不受支持）")
                    return
                }
                vc.ybPush(PlayerViewController(bundle: b))
            }
        }
    }
}
