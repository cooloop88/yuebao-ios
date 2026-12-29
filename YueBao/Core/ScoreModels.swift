import Foundation
import CoreGraphics

// MARK: - score.json 模型
struct ScorePair {
    var n2: Int = 0
    var m2: Int = 0
    var x1: Double = 0
    var y1: Double = 0
    var x2: Double = 0
    var y2: Double = 0
    var type: String = ""
    var up: Bool = false
    var value: Double = 0
}

struct ScoreArt {
    var type: String = ""
    var x: Double = 0
    var y: Double = 0
    var up: Bool = false
    var val: String = ""
}

struct ScoreElem {
    var step: Int = 1       // 1=C ... 7=B
    var octave: Int = 4
    var line: Int = 0       // 五线谱纵坐标（0 = 高音谱第三线 B4，每 ±1 一个自然音级）
    var alter: Int = 0
    var acc: String = ""
    var tied: String = ""
    var id: String = ""
    var pairs: [ScorePair] = []

    /// 记谱音高（MIDI 编号，C4=60）
    var midi: Int {
        let semis: [Int] = [0, 2, 4, 5, 7, 9, 11]
        let idx = max(1, min(7, step)) - 1
        return (octave + 1) * 12 + semis[idx] + alter
    }
}

struct ScoreBeam {
    var y1: Double = 0
    var y2: Double = 0
    var i: Int = 0
    var hasN2: Bool = false
    var n2: Int = 0
    var hasX2: Bool = false
    var x2: Double = 0
}

struct ScoreStem {
    var type: String = ""
    var y: Double = 0
    var up: Bool = false
}

struct ScoreLyric {
    var text: String = ""
    var num: Int = 1
    var x: Double = 0
    var y: Double = 0
    var fontSize: Double = 20
}

struct ScoreNote {
    var col: Int = 0
    var x: Double = 0
    var tick: Int = 0
    var ticks: Int = 0
    var type: Int = 4
    var staff: Int = 1
    var restNums: Int = 0
    var isRest: Bool = false
    var elems: [ScoreElem] = []
    var beams: [ScoreBeam] = []
    var stem: ScoreStem?
    var dots: Int = 0
    var inbeam: Bool = false
    var isGrace: Bool = false
    var graceSlash: Bool = false
    var slur: String = ""
    var lyrics: [ScoreLyric] = []
    var arts: [ScoreArt] = []
}

struct ScoreTimeSig {
    var beats: Int = 4
    var beatUnit: Int = 4
}

struct ScoreBarline {
    var type: String = ""
    var hasRepeat: Bool = false
    var repeatDir: String = ""
}

struct ScoreDirItem {
    var note: Int = 0
    var text: String = ""
}

struct ScoreDir {
    var type: String = ""
    var value: String = ""
    var tick: Int = 0
    var staff: Int = 1
    var x: Double = 0
    var y: Double = 0
    var fontSize: Double = 12
    var items: [ScoreDirItem] = []
}

struct ScoreClef {
    var x: Double = 0
    var staff: Int = 1
    var tick: Int = 0
    var clef: String = "Treble"
}

struct ScoreEnding {
    var m1: Int = 0
    var m2: Int = 0
    var num: String = ""
    var stop: Bool = false
}

struct ScoreMeasure {
    var num: String = ""
    var ticks: Int = 0
    var w: Double = 0
    var staves: Int = 1
    var notes: [ScoreNote] = []
    var time: ScoreTimeSig?
    var fifths: Int?
    var clefs: [ScoreClef] = []
    var dirs: [ScoreDir] = []
    var lbar: ScoreBarline?
    var rbar: ScoreBarline?
    var ending: ScoreEnding?
    var keyw: Double = 0
    var newline: Bool = false
}

struct ScoreLineStave {
    var y: Double = 0
    var parti: Int = 0
    var fifths: Int = 0
    var distances: [Double] = []
    var clefs: [Int: String] = [:]
    var time: ScoreTimeSig?
    var staves: Int = 1
    var height: Double = 0
    var name: String = ""
}

struct ScoreLine {
    var m1: Int = 0      // 起始小节索引（0-based，包含）
    var m2: Int = 0      // 结束小节索引（不包含）
    var x: Double = 0
    var y: Double = 0
    var w: Double = 0
    var h: Double = 0
    var distance: Double = 0
    var newpage: Bool = false
    var hasLyrics: Bool = false
    var staves: [ScoreLineStave] = []
}

struct ScoreTitle {
    var title: String = ""
    var composer: String = ""
    var subtitle: String = ""
}

final class ScoreDoc {
    var ver: String = ""
    var title = ScoreTitle()
    var fifths: Int = 0
    var pageW: Double = 1200
    var pageH: Double = 1697
    var pageX: Double = 0
    var pageY: Double = 0
    var preludeMs: Int = 0
    var lines: [ScoreLine] = []
    var parts: [[ScoreMeasure]] = []
    var measInfo: [[Double]] = []
    var difficulty: Int = 0
    var version: String = ""
    var qrcodeLink: String = ""
    var footer: String = ""
    var hasLyrics: Bool = false
    var rawData: Data?

    /// 该曲谱在页面上实际占用的总高度（多页连续坐标）
    var totalHeight: Double {
        var maxBottom: Double = pageH
        for l in lines { maxBottom = max(maxBottom, l.y + l.h + l.distance) }
        // 按 newpage 重新从 0 起算（多页在连续画布上）
        var yOff: Double = 0
        var pageBottom: Double = 0
        var prevNewPage = false
        for (idx, l) in lines.enumerated() {
            if idx == 0 {
                pageBottom = max(pageBottom, l.y + l.h + max(l.distance, 40))
            } else if l.newpage {
                yOff += pageBottom + 30
                pageBottom = max(l.h + 40, l.y + l.h + max(l.distance, 40)) // 新页第一行 y 通常较大，按内容底计算
                pageBottom = l.h + max(l.distance, 40)
            } else {
                pageBottom = max(pageBottom, l.y + l.h + max(l.distance, 40))
            }
            prevNewPage = false
        }
        _ = prevNewPage
        return max(yOff + pageBottom, pageH)
    }

    /// 每一行在连续画布上的纵向偏移（分页时累加）
    lazy var lineYOffsets: [Double] = {
        var offsets: [Double] = []
        var acc: Double = 0
        var pageMaxBottom: Double = 0
        var pageStartY: Double = 0
        for (idx, l) in lines.enumerated() {
            if idx == 0 {
                offsets.append(0)
                pageStartY = 0
                pageMaxBottom = l.y + l.h + max(l.distance, 30)
                continue
            }
            if l.newpage {
                acc += max(pageMaxBottom - pageStartY, l.y + l.h + max(l.distance, 30)) + 24
                pageStartY = l.y
                pageMaxBottom = l.y + l.h + max(l.distance, 30)
                offsets.append(acc)
            } else {
                offsets.append(acc)
                pageMaxBottom = max(pageMaxBottom, l.y + l.h + max(l.distance, 30))
            }
        }
        return offsets
    }()

    var canvasHeight: Double {
        guard let last = lines.last, let off = lineYOffsets.last else { return pageH + 80 }
        let contentBottom = off + (last.y - (lines.last?.newpage == true ? last.y : 0)) + last.h + max(last.distance, 30)
        return max(contentBottom + 30, 400)
    }

    func measureCount() -> Int {
        return parts.first?.count ?? 0
    }
}

// MARK: - phrase.json
struct Phrase {
    var startMeasure: Int = 1   // 1-based，包含
    var endMeasure: Int = 1     // 1-based，包含
    var name: String = ""
}

// MARK: - 解析器
enum ScoreParser {

    static func parse(jsonData: Data) -> ScoreDoc? {
        guard let obj = (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any] else { return nil }
        let doc = ScoreDoc()
        doc.rawData = jsonData
        doc.ver = obj.s("ver")
        let t = obj.dict("title") ?? [:]
        doc.title = ScoreTitle(title: t.s("title"), composer: t.s("composer"), subtitle: t.s("subtitle"))
        doc.fifths = obj.i("fifths")
        let pg = obj.dict("page") ?? [:]
        doc.pageW = pg.d("w") > 0 ? pg.d("w") : 1200
        doc.pageH = pg.d("h") > 0 ? pg.d("h") : 1697
        doc.pageX = pg.d("x")
        doc.pageY = pg.d("y")
        doc.preludeMs = obj.i("preludeMs")
        doc.difficulty = obj.i("difficulty")
        doc.version = obj.s("version")
        if let q = obj.dict("qrcode") { doc.qrcodeLink = q.s("link") }
        if let f = obj.dict("footer") { doc.footer = f.s("rights") }

        // lines
        for lo in obj.dictArr("lines") {
            var l = ScoreLine()
            l.m1 = lo.i("m1")
            l.m2 = lo.i("m2")
            l.x = lo.d("x")
            l.y = lo.d("y")
            l.w = lo.d("w")
            l.h = lo.d("h")
            l.distance = lo.d("distance")
            l.newpage = lo.b("newpage")
            l.hasLyrics = lo.i("lyrics") == 1
            for so in lo.dictArr("lineStaves") {
                var s = ScoreLineStave()
                s.y = so.d("y")
                s.parti = so.i("parti")
                s.fifths = so.i("fifths")
                s.distances = (so.arr("distances") ?? []).map { ($0 as? NSNumber)?.doubleValue ?? 0 }
                if let cl = so.dict("clef") {
                    for (k, v) in cl { if let ki = Int(k), let vs = v as? String { s.clefs[ki] = vs } }
                }
                if let tm = so.dict("time") { s.time = ScoreTimeSig(beats: tm.i("beats"), beatUnit: tm.i("beatu") > 0 ? tm.i("beatu") : tm.i("beatUnit")) }
                s.staves = max(so.i("staves"), s.clefs.count)
                if s.staves <= 0 { s.staves = 1 }
                s.height = so.d("height")
                s.name = so.s("name")
                l.staves.append(s)
            }
            doc.lines.append(l)
        }

        // parts
        for po in obj.dictArr("parts") {
            var measures: [ScoreMeasure] = []
            for mo in po.dictArr("measures") {
                var m = ScoreMeasure()
                m.num = mo.s("num")
                m.ticks = mo.i("ticks")
                m.w = mo.d("w")
                m.staves = max(mo.i("staves"), 1)
                m.keyw = mo.d("keyw")
                m.newline = mo.b("newline")
                if let tm = mo.dict("time"), tm.has("beats") {
                    m.time = ScoreTimeSig(beats: tm.i("beats"), beatUnit: tm.i("beatu") > 0 ? tm.i("beatu") : tm.i("beatUnit"))
                }
                if let f = mo.dict("fifths"), f.has("fifths") { m.fifths = f.i("fifths") }
                for co in mo.dictArr("clefs") {
                    m.clefs.append(ScoreClef(x: co.d("x"), staff: co.i("staff"), tick: co.i("tick"), clef: co.s("clef")))
                }
                for do_ in mo.dictArr("dirs") {
                    var d = ScoreDir()
                    d.type = do_.s("type")
                    d.value = do_.s("value")
                    d.tick = do_.i("tick")
                    d.staff = max(do_.i("staff"), 1)
                    if let p = do_.dict("param") {
                        d.x = p.d("x"); d.y = p.d("y"); d.fontSize = p.d("font-size") > 0 ? p.d("font-size") : 12
                    }
                    for it in do_.dictArr("items") {
                        var si = ScoreDirItem()
                        si.note = it.i("note")
                        si.text = it.s("text")
                        d.items.append(si)
                    }
                    m.dirs.append(d)
                }
                if let rb = mo.dict("rbar") { m.rbar = ScoreBarline(type: rb.s("type"), hasRepeat: rb.has("repeat"), repeatDir: rb.s("repeat")) }
                if let lb = mo.dict("lbar") { m.lbar = ScoreBarline(type: lb.s("type"), hasRepeat: lb.has("repeat"), repeatDir: lb.s("repeat")) }
                if let en = mo.dict("ends") {
                    m.ending = ScoreEnding(m1: en.i("m1"), m2: en.i("m2"), num: en.s("num"), stop: en.b("stop"))
                }
                for no in mo.dictArr("notes") {
                    var n = ScoreNote()
                    n.col = no.i("col")
                    n.x = no.d("x")
                    n.tick = no.i("tick")
                    n.ticks = no.i("ticks")
                    n.type = no.i("type")
                    n.staff = max(no.i("staff"), 1)
                    if let r = no.dict("rest") { n.isRest = true; n.restNums = r.i("nums") }
                    if let g = no.dict("grace") { n.isGrace = true; n.graceSlash = g.b("slash") }
                    n.dots = no.i("dots")
                    n.inbeam = no.b("inbeam")
                    n.slur = no.s("slur")
                    if let st = no.dict("stem") {
                        var s = ScoreStem()
                        s.type = st.s("type")
                        s.y = st.d("y")
                        s.up = st.b("up") || s.type == "up"
                        n.stem = s
                    }
                    for bo in no.dictArr("beams") {
                        var b = ScoreBeam()
                        b.y1 = bo.d("y1")
                        b.y2 = bo.d("y2")
                        b.i = bo.i("i")
                        if bo.has("n2") { b.hasN2 = true; b.n2 = bo.i("n2") }
                        if bo.has("x2") { b.hasX2 = true; b.x2 = bo.d("x2") }
                        n.beams.append(b)
                    }
                    for eo in no.dictArr("elems") {
                        var e = ScoreElem()
                        e.step = eo.i("step")
                        e.octave = eo.i("octave")
                        e.line = eo.i("line")
                        e.alter = eo.i("alter")
                        e.id = eo.s("id")
                        e.tied = eo.s("tied")
                        if let acc = eo.dict("acc") { e.acc = acc.s("acc") }
                        for po_ in eo.dictArr("pairs") {
                            var p = ScorePair()
                            p.n2 = po_.i("n2")
                            p.m2 = po_.i("m2")
                            p.x1 = po_.d("x1")
                            p.y1 = po_.d("y1")
                            p.x2 = po_.d("x2")
                            p.y2 = po_.d("y2")
                            p.type = po_.s("type")
                            p.up = po_.b("up")
                            p.value = po_.d("value")
                            e.pairs.append(p)
                        }
                        n.elems.append(e)
                    }
                    for lo in no.dictArr("lyrics") {
                        var ly = ScoreLyric()
                        ly.text = lo.s("text")
                        ly.num = max(lo.i("num"), 1)
                        if let p = lo.dict("param") {
                            ly.x = p.d("x"); ly.y = p.d("y"); ly.fontSize = p.d("font-size") > 0 ? p.d("font-size") : 20
                        }
                        n.lyrics.append(ly)
                        doc.hasLyrics = true
                    }
                    for ao in no.dictArr("arts") {
                        var a = ScoreArt()
                        a.type = ao.s("type")
                        a.x = ao.d("x")
                        a.y = ao.d("y")
                        a.up = ao.b("up")
                        if let v = ao["val"] { a.val = "\(v)" }
                        n.arts.append(a)
                    }
                    m.notes.append(n)
                }
                measures.append(m)
            }
            doc.parts.append(measures)
        }
        for arr in obj.dictArr("measInfo") {
            _ = arr
        }
        if let mi = obj.arr("measInfo") {
            for item in mi {
                if let a = item as? [Any] {
                    doc.measInfo.append(a.map { ($0 as? NSNumber)?.doubleValue ?? 0 })
                } else { doc.measInfo.append([]) }
            }
        }
        return doc
    }
}

enum PhraseParser {
    static func parse(jsonData: Data) -> [Phrase] {
        guard let arr = (try? JSONSerialization.jsonObject(with: jsonData)) as? [[String: Any]] else { return [] }
        return arr.map { Phrase(startMeasure: $0.i("startMeasure"), endMeasure: $0.i("endMeasure"), name: $0.s("name")) }
    }
}

// MARK: - midi.json
struct MidiTempo {
    var tick: Int = 0
    var tempo: Int = 500000
}

struct MidiTrackInfo {
    var channel: Int = 0
    var name: String = ""
    var program: Int = 0
}

struct MidiMeasureInfo {
    var beats: Int = 4
    var number: String = ""
    var fifths: Int = 0
    var beatUnit: Int = 4
}

struct MidiMeasureExpanded {
    var startTick: Int = 0
    var duration: Int = 0
    var measure: Int = 0
    var noteTicks: [Int] = []
}

struct MidiBeatInfo {
    var tick: Int = 0
    var beats: Int = 4
    var beatsUnit: Int = 4
}

struct MidiEvent {
    var tick: Int = 0
    var status: Int = 0
    var d1: Int = 0
    var d2: Int = 0
    var track: Int = 0
    var repeatIndex: Int = 0
    var id: String = ""
    var duration: Int = 0
    var hasDuration: Bool = false
    var measure: Int = 0
    var hasMeasure: Bool = false
    var staff: Int = 0
    var part: Int = 0
    var hasPart: Bool = false
    var finger: Int = 0
    var hasFinger: Bool = false
    var alter: Int = 0
    var elemIds: [String] = []
    var measStartTick: Int = 0
    var hasStaff: Bool = false
}

struct MidiLyricWPos {
    var idx: Int = 0
    var len: Int = 0
    var off: Int = 0
}

struct MidiLyric {
    var start: Int = 0
    var end: Int = 0
    var text: String = ""
    var wPos: [MidiLyricWPos] = []
}

struct PlaybackNote {
    var tick: Int
    var duration: Int
    var midi: Int
    var velocity: Int
    var track: Int
    var staff: Int
    var part: Int
    var finger: Int
    var elemId: String
    var measure: Int
    var repeatIndex: Int
    var startSec: Double = 0
    var endSec: Double = 0
}

final class MidiDoc {
    var beats: Int = 4
    var beatsUnit: Int = 4
    var rightHandTrack: Int = 0
    var leftHandTrack: Int = 0
    var tempos: [MidiTempo] = []
    var tracks: [MidiTrackInfo] = []
    var measures: [Int: MidiMeasureExpanded] = [:]
    var measureInfos: [MidiMeasureInfo] = []
    var beatInfos: [MidiBeatInfo] = []
    var lyrics: [MidiLyric] = []
    var events: [MidiEvent] = []
    var notes: [PlaybackNote] = []
    var totalTicks: Int = 0
    var tempoMap = TempoMap()

    var lastEventTick: Int { events.last?.tick ?? 0 }

    func buildNotes() {
        var out: [PlaybackNote] = []
        for e in events where e.status == 0x90 && e.d2 > 0 {
            var dur = e.hasDuration ? e.duration : 120
            if dur <= 0 { dur = 120 }
            let elem = e.elemIds.first ?? e.id
            out.append(PlaybackNote(tick: e.tick, duration: dur, midi: e.d1, velocity: max(1, min(127, e.d2)), track: e.track, staff: e.staff, part: e.part, finger: e.finger, elemId: elem, measure: e.measure, repeatIndex: e.repeatIndex))
        }
        out.sort { $0.tick < $1.tick }
        self.notes = out
        var maxTick = lastEventTick
        for n in out { maxTick = max(maxTick, n.tick + n.duration) }
        for (_, m) in measures { maxTick = max(maxTick, m.startTick + m.duration) }
        self.totalTicks = maxTick
        tempoMap = TempoMap(tempos: tempos)
        for i in notes.indices {
            notes[i].startSec = tempoMap.seconds(atTick: Double(notes[i].tick))
            notes[i].endSec = tempoMap.seconds(atTick: Double(notes[i].tick + notes[i].duration))
        }
    }

    /// 原谱小节索引（0-based）首次出现在时间轴上的起始 tick。解析顺序依赖 note-on 事件 id（n_{part}_{measure}_{col} 或 n_{measure}_{col}）
    lazy var timelineByOrigMeasure: [Int: (start: Int, end: Int)] = {
        var expandedToOrig: [Int: Int] = [:]
        for e in events where e.status == 0x90 && e.hasMeasure {
            let orig = MidiDoc.origMeasure(fromElemId: e.elemIds.first ?? e.id, part: e.part)
            if let m = orig, expandedToOrig[e.measure] == nil { expandedToOrig[e.measure] = m }
        }
        var result: [Int: (start: Int, end: Int)] = [:]
        for (exp, mo) in expandedToOrig {
            guard let em = measures[exp] else { continue }
            if result[mo] == nil { result[mo] = (em.startTick, em.startTick + em.duration) }
        }
        return result
    }()

    static func origMeasure(fromElemId id: String, part: Int) -> Int? {
        // 格式：n_{measure}_{col}（part 0，单 part 谱）或 n_{part}_{measure}_{col}
        let parts = id.split(separator: "_").map(String.init)
        guard parts.count >= 3, parts[0] == "n" else { return nil }
        if parts.count == 3 { return Int(parts[1]) }
        // 4 段及以上：第一段是 part 索引
        if parts.count >= 4 { return Int(parts[2]) }
        return nil
    }
}

/// 速度映射：480 tick = 1 个四分音符；tempo 为每四分音符微秒数
struct TempoMap {
    struct Change { var tick: Int; var tempo: Double }
    var changes: [Change] = [Change(tick: 0, tempo: 500000)]

    init() {}

    init(tempos: [MidiTempo]) {
        var list = tempos.sorted { $0.tick < $1.tick }.map { Change(tick: $0.tick, tempo: Double(max(1000, $0.tempo))) }
        if list.isEmpty { list = [Change(tick: 0, tempo: 500000)] }
        if list[0].tick > 0 { list.insert(Change(tick: 0, tempo: list[0].tempo), at: 0) }
        changes = list
    }

    func bpm(atTick tick: Double) -> Double {
        var t = changes[0].tempo
        for c in changes { if Double(c.tick) <= tick { t = c.tempo } else { break } }
        return 60_000_000.0 / t
    }

    func seconds(atTick tick: Double) -> Double {
        if tick <= 0 { return tick * changes[0].tempo / 480.0 / 1_000_000.0 }
        var sec: Double = 0
        for i in 0..<changes.count {
            let c = changes[i]
            let nextTick = (i + 1 < changes.count) ? Double(changes[i + 1].tick) : Double.greatestFiniteMagnitude
            if tick <= Double(c.tick) { break }
            let end = min(tick, nextTick)
            sec += (end - Double(c.tick)) * c.tempo / 480.0 / 1_000_000.0
            if tick <= nextTick { break }
        }
        return sec
    }

    func tick(atSeconds sec: Double) -> Double {
        if sec <= 0 { return sec * 480.0 * 1_000_000.0 / changes[0].tempo }
        var remain = sec
        for i in 0..<changes.count {
            let c = changes[i]
            let nextTick = (i + 1 < changes.count) ? Double(changes[i + 1].tick) : Double.greatestFiniteMagnitude
            let durSec = (nextTick - Double(c.tick)) * c.tempo / 480.0 / 1_000_000.0
            if remain <= durSec || i == changes.count - 1 {
                return Double(c.tick) + remain * 480.0 * 1_000_000.0 / c.tempo
            }
            remain -= durSec
        }
        return 0
    }
}

enum MidiParser {
    static func parse(jsonData: Data) -> MidiDoc? {
        guard let obj = (try? JSONSerialization.jsonObject(with: jsonData)) as? [String: Any] else { return nil }
        let doc = MidiDoc()
        doc.beats = obj.i("beats") > 0 ? obj.i("beats") : 4
        doc.beatsUnit = obj.i("beatsUnit") > 0 ? obj.i("beatsUnit") : 4
        doc.rightHandTrack = obj.i("rightHandTrack")
        doc.leftHandTrack = obj.i("leftHandTrack")
        for to in obj.dictArr("tempos") {
            doc.tempos.append(MidiTempo(tick: to.i("tick"), tempo: to.i("tempo") > 0 ? to.i("tempo") : 500000))
        }
        for tro in obj.dictArr("tracks") {
            doc.tracks.append(MidiTrackInfo(channel: tro.i("channel"), name: tro.s("name"), program: tro.i("program")))
        }
        if let ms = obj.dict("measures") {
            for (k, v) in ms {
                guard let tick = Int(k), let mo = v as? [String: Any] else { continue }
                var m = MidiMeasureExpanded()
                m.startTick = tick
                m.duration = mo.i("duration")
                m.measure = mo.i("measure")
                m.noteTicks = (mo.arr("note_ticks") ?? []).map { ($0 as? NSNumber)?.intValue ?? 0 }
                doc.measures[tick] = m
            }
        }
        for mo in obj.dictArr("measureInfos") {
            doc.measureInfos.append(MidiMeasureInfo(beats: mo.i("beats") > 0 ? mo.i("beats") : 4, number: mo.s("number"), fifths: mo.i("fifths"), beatUnit: mo.i("beatUnit") > 0 ? mo.i("beatUnit") : mo.i("beatsUnit") > 0 ? mo.i("beatsUnit") : 4))
        }
        for bo in obj.dictArr("beatInfos") {
            doc.beatInfos.append(MidiBeatInfo(tick: bo.i("tick"), beats: bo.i("beats"), beatsUnit: bo.i("beatsUnit")))
        }
        for lo in obj.dictArr("lyrics") {
            var ly = MidiLyric()
            ly.start = lo.i("start")
            ly.end = lo.i("end")
            ly.text = lo.s("str")
            for wo in lo.dictArr("wPos") {
                ly.wPos.append(MidiLyricWPos(idx: wo.i("idx"), len: wo.i("len"), off: wo.i("off")))
            }
            doc.lyrics.append(ly)
        }
        for eo in obj.dictArr("events") {
            var e = MidiEvent()
            let ev = (eo.arr("event") ?? []).map { ($0 as? NSNumber)?.intValue ?? 0 }
            if ev.count >= 3 {
                e.status = ev[0] & 0xF0
                e.d1 = ev[1]
                e.d2 = ev[2]
                // 部分事件带通道号（status 低 4 位），忽略
                if e.status == 0x00 { e.status = ev[0] }
            } else if ev.count == 2 {
                e.status = ev[0] & 0xF0
                e.d1 = ev[1]
            }
            e.tick = eo.i("tick")
            e.track = eo.i("track")
            e.repeatIndex = eo.i("repeatIndex")
            e.id = eo.s("id")
            if eo.has("duration") { e.hasDuration = true; e.duration = eo.i("duration") }
            if eo.has("measure") { e.hasMeasure = true; e.measure = eo.i("measure") }
            if eo.has("staff") { e.hasStaff = true; e.staff = eo.i("staff") }
            if eo.has("part") { e.hasPart = true; e.part = eo.i("part") }
            if eo.has("finger") { e.hasFinger = true; e.finger = eo.i("finger") }
            e.alter = eo.i("alter")
            e.elemIds = (eo.arr("elem_ids") ?? []).compactMap { $0 as? String }
            e.measStartTick = eo.i("meas_start_tick")
            doc.events.append(e)
        }
        doc.events.sort { $0.tick < $1.tick }
        doc.buildNotes()
        return doc
    }
}

struct AccompanimentConfig {
    var prelude: Double = 0        // 秒
    var preludeVocal: Double = 0   // 秒
    var audioFiles: [String] = []
    var vocalName: String = ""

    static func parse(_ data: Data?) -> AccompanimentConfig {
        var c = AccompanimentConfig()
        guard let d = data, let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return c }
        c.prelude = obj.d("prelude") / 1000.0
        c.preludeVocal = obj.d("preludeVocal") / 1000.0
        c.audioFiles = obj.dictArr("audioFiles").compactMap { $0["file"] as? String }
        return c
    }
}

extension String {
    /// 解析形如 n_0_3 / n_4_45_0 的音符 id，返回 (part, measure, col)
    func parseElemId() -> (part: Int, measure: Int, col: Int)? {
        let parts = self.split(separator: "_").map(String.init)
        guard parts.count >= 3, parts[0] == "n" else { return nil }
        if parts.count == 3 {
            guard let m = Int(parts[1]), let c = Int(parts[2]) else { return nil }
            return (0, m, c)
        }
        if parts.count >= 4 {
            guard let p = Int(parts[1]), let m = Int(parts[2]), let c = Int(parts[3]) else { return nil }
            return (p, m, c)
        }
        return nil
    }
}
