import UIKit

/// 播放器谱面渲染参数
struct RenderOptions {
    var mode: String = "staff"        // staff / jianpu / sing
    var fixedDo: Bool = false
    var singleLine: Bool = false
    var currentLine: Int = 0
    var showFinger: Bool = true
    var showLyrics: Bool = true
    var showMeasureNum: Bool = true
    var noteColor: UIColor = YBTheme.ink
    var cursorColor: UIColor = YBTheme.signal
    var bgColor: UIColor = YBTheme.overlay
    var bgImage: UIImage? = nil
    var jianpuSize: CGFloat = 1.6
    var partFilter: Int? = nil        // 仅显示某个声部（parti），nil = 全部
    var handFilter: String = "both"   // both / right / left（仅用于钢琴双谱表显隐强调）
    var transposeDisplay: Int = 0     // 谱面移调半音（显示用）
    var audioOctaveShift: Int = 0     // 仅参与简谱八度点显示调整
    var zoom: CGFloat = 1.0
    var showCursor: Bool = true
    var cursorTick: Double? = nil      // nil 时不显示播放光标
    var selection: (start: Double, end: Double)? = nil  // 选段循环范围（tick）
    var activeSetPoint: String? = nil  // "A" / "B" 设置提示
    var dimNonActivePart: Bool = false
}

/// 一行在画布上的几何
struct LineGeom {
    var index: Int
    var offsetY: CGFloat   // 加到该行原始 y 坐标上的偏移
    var x: CGFloat         // 行起点 line.x
    var width: CGFloat     // 小节宽度合计
    var height: CGFloat    // 行内容高度
    var rawTop: CGFloat    // 原始顶部（line.y 或 lineStaves 最小 y）
    var rawBottom: CGFloat // 原始底部
    var staffTops: [CGFloat]  // 每个 lineStave 的原始顶部
    var top: CGFloat { rawTop + offsetY }
    var bottom: CGFloat { rawBottom + offsetY }
    var right: CGFloat { x + width }
}

/// 根据 ScoreDoc + MidiDoc 预计算绘制所需几何与时间映射
final class ScoreScene {
    let doc: ScoreDoc
    let midi: MidiDoc?
    var opts: RenderOptions

    var lines: [LineGeom] = []
    var visibleLineIndices: [Int] = []
    var canvasWidth: CGFloat = 1200
    var canvasHeight: CGFloat = 800

    /// 小节原始索引 -> (行索引, 小节左边界 x, 小节宽)
    var measureGeom: [Int: (line: Int, mx: CGFloat, w: CGFloat)] = [:]
    /// 行索引 -> 小节起始 x（按小节顺序）
    var lineMeasureXs: [Int: [Int: CGFloat]] = [:]

    // 时间映射（来自 midi.json）
    var expanded: [(start: Int, end: Int, orig: Int)] = []
    var origToExp: [Int: (start: Int, end: Int)] = [:]

    init(doc: ScoreDoc, midi: MidiDoc?, opts: RenderOptions) {
        self.doc = doc
        self.midi = midi
        self.opts = opts

        let parts0 = doc.parts.first ?? []
        let mc = parts0.count
        let totalW: CGFloat = 1200

        // 1. 计算每一行几何
        var geoms: [LineGeom] = []
        var maxRight: CGFloat = 0
        for (li, line) in doc.lines.enumerated() {
            var wSum: CGFloat = 0
            var xs: [Int: CGFloat] = [:]
            let from = max(0, min(line.m1, mc))
            let to = max(from, min(line.m2, mc))
            for mi in from..<to {
                xs[mi] = line.x + wSum
                wSum += CGFloat(parts0[mi].w)
            }
            var top = line.y
            var bottom = line.y + 40
            var staffTops: [CGFloat] = []
            for ls in line.staves {
                let t = line.y + ls.y
                let st = max(ls.staves, 1)
                var b = t + 40
                if st > 1 { b = t + (ls.height > 0 ? ls.height : 40 + CGFloat(st - 1) * 90) }
                staffTops.append(t)
                top = min(top, t)
                bottom = max(bottom, b)
            }
            if line.h > 0 { bottom = max(bottom, line.y + line.h) }
            let g = LineGeom(index: li, offsetY: 0, x: line.x, width: wSum, height: bottom - top, rawTop: top, rawBottom: bottom, staffTops: staffTops)
            geoms.append(g)
            maxRight = max(maxRight, line.x + wSum)
        }
        self.canvasWidth = max(totalW, maxRight + 40)

        // 2. 计算纵向偏移
        let showAll = !opts.singleLine
        let curLine = max(0, min(opts.currentLine, max(0, geoms.count - 1)))
        let pageOffsets = doc.lineYOffsets
        if showAll {
            if let first = geoms.first {
                let base = 36 - first.rawTop
                for i in 0..<geoms.count {
                    let pOff = (i < pageOffsets.count) ? CGFloat(pageOffsets[i]) : 0
                    geoms[i].offsetY = base + pOff
                }
            }
            visibleLineIndices = Array(0..<geoms.count)
            if let last = geoms.last {
                let extra = CGFloat(min(max(last.rawBottom - last.rawTop + 60, 90), 220))
                canvasHeight = last.bottom + extra
            } else {
                canvasHeight = 400
            }
        } else {
            if curLine < geoms.count {
                var g = geoms[curLine]
                g.offsetY = 78 - g.rawTop
                geoms[curLine] = g
                visibleLineIndices = [curLine]
                let line = doc.lines[curLine]
                let below = CGFloat(max(line.distance, 70))
                canvasHeight = 78 + g.height + below + 30
            } else {
                visibleLineIndices = []
                canvasHeight = 400
            }
        }
        self.lines = geoms

        // 3. 小节几何
        for g in geoms {
            let line = doc.lines[g.index]
            var xs: [Int: CGFloat] = [:]
            var x = line.x
            let from = max(0, min(line.m1, mc))
            let to = max(from, min(line.m2, mc))
            for mi in from..<to {
                xs[mi] = x
                measureGeom[mi] = (line: g.index, mx: CGFloat(x), w: CGFloat(parts0[mi].w))
                x += CGFloat(parts0[mi].w)
            }
            lineMeasureXs[g.index] = xs
        }

        // 4. 时间映射
        guard let midi = midi else { return }
        var expToOrig: [Int: Int] = [:]
        for e in midi.events where e.status == 0x90 && e.hasMeasure {
            let id = e.elemIds.first ?? e.id
            let o = MidiDoc.origMeasure(fromElemId: id, part: e.part) ?? id.parseElemId()?.measure
            if let o = o, expToOrig[e.measure] == nil { expToOrig[e.measure] = o }
        }
        let sorted = midi.measures.values.sorted { $0.startTick < $1.startTick }
        for (i, m) in sorted.enumerated() {
            var orig = expToOrig[m.measure] ?? m.measure
            if orig < 0 || orig >= mc {
                if i < midi.measureInfos.count, let n = Int(midi.measureInfos[i].number), n > 0 { orig = n - 1 } else { orig = m.measure }
            }
            orig = max(0, min(orig, max(mc - 1, 0)))
            let start = m.startTick
            let end = m.startTick + max(1, m.duration)
            expanded.append((start, end, orig))
            if origToExp[orig] == nil { origToExp[orig] = (start, end) }
        }
        if expanded.isEmpty && mc > 0 {
            // 没有伴奏/音符数据时退化为按拍均匀估算
            let total = max(1920 * mc, 1)
            for mi in 0..<mc {
                let s = mi * 1920
                expanded.append((s, s + 1920, mi))
                origToExp[mi] = (s, s + 1920)
            }
        }
    }

    func lineGeom(_ idx: Int) -> LineGeom? {
        guard idx >= 0 && idx < lines.count else { return nil }
        return lines[idx]
    }

    /// 找到 t（tick）所在的展开小节
    func expandedIndex(at tick: Double) -> Int {
        guard !expanded.isEmpty else { return 0 }
        var lo = 0, hi = expanded.count - 1, ans = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if Double(expanded[mid].start) <= tick { ans = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return ans
    }

    /// 当前 tick 在谱面上的位置（行与 x）
    func location(atTick tick: Double) -> (line: Int, x: CGFloat, origMeasure: Int)? {
        guard !expanded.isEmpty, !lines.isEmpty else { return nil }
        let ei = expandedIndex(at: tick)
        let item = expanded[ei]
        let frac: CGFloat = max(0, min(1, CGFloat((tick - Double(item.start)) / Double(max(1, item.end - item.start)))))
        if let mg = measureGeom[item.orig] {
            return (mg.line, mg.mx + frac * mg.w, item.orig)
        }
        // 退化：使用行起点
        let l = lines[0]
        return (l.index, l.x + frac * l.width, item.orig)
    }

    /// 原始小节（0-based）的 tick 区间（首次出现）
    func tickRange(forMeasure m: Int) -> (start: Double, end: Double)? {
        guard let r = origToExp[m] else { return nil }
        return (Double(r.start), Double(r.end))
    }

    func seconds(forTick tick: Double) -> Double {
        return midi?.tempoMap.seconds(atTick: tick) ?? (tick / 960000.0)
    }

    func tick(forSeconds sec: Double) -> Double {
        return midi?.tempoMap.tick(atSeconds: sec) ?? (sec * 960000.0)
    }

    /// 点击测试：逻辑坐标 (x, y) -> 小节原始索引（0-based）
    func measure(atX x: CGFloat, y: CGFloat) -> Int? {
        var bestLine: LineGeom?
        for g in lines where visibleLineIndices.contains(g.index) {
            let top = g.top - 46
            let bottom = g.bottom + 90
            if y >= top && y <= bottom {
                if bestLine == nil || abs((g.top + g.bottom) / 2 - y) < abs((bestLine!.top + bestLine!.bottom) / 2 - y) {
                    bestLine = g
                }
            }
        }
        guard let g = bestLine, let xs = lineMeasureXs[g.index] else { return nil }
        let line = doc.lines[g.index]
        let parts0 = doc.parts.first ?? []
        let from = max(0, min(line.m1, parts0.count))
        let to = max(from, min(line.m2, parts0.count))
        if from >= to { return nil }
        if x < g.x - 10 { return from }
        for mi in from..<to {
            guard let mx = xs[mi] else { continue }
            let w = CGFloat(parts0[mi].w)
            if x >= mx && x <= mx + w { return mi }
        }
        if x >= g.right { return to - 1 }
        return from
    }

    /// 小节索引 -> 该小节起点的 tick
    func startTick(forOrigMeasure m: Int) -> Double {
        if let r = origToExp[m] { return Double(r.start) }
        // 找最近的
        var best: (Int, (start: Int, end: Int))?
        for (o, r) in origToExp {
            if o <= m && (best == nil || o > best!.0) { best = (o, r) }
        }
        if let b = best { return Double(b.1.start) }
        return 0
    }
}

// MARK: - RenderOptions 从设置读取
extension RenderOptions {
    static func fromSettings(segment: String? = nil) -> RenderOptions {
        var o = RenderOptions()
        let s = SettingsStore.shared
        o.mode = segment ?? s.displayMode
        o.fixedDo = s.fixedDo
        o.singleLine = s.singleLine
        o.showFinger = s.showFinger
        o.showLyrics = s.showLyrics
        o.showMeasureNum = s.showMeasureNum
        o.jianpuSize = CGFloat(LibraryStore.shared.homeConfig.jianpuSize > 0 ? LibraryStore.shared.homeConfig.jianpuSize : 1.6)
        let dark = Skin.dark
        // 音符颜色
        if !s.noteColorHex.isEmpty {
            o.noteColor = UIColor(hex: s.noteColorHex)
        } else {
            o.noteColor = dark ? UIColor.hexValue(0xE6E8EC) : UIColor.hexValue(0x1B1B1B)
        }
        // 光标颜色
        if !s.cursorColorHex.isEmpty {
            o.cursorColor = UIColor(hex: s.cursorColorHex)
        } else {
            o.cursorColor = dark ? UIColor.hexValue(0xFB923C) : UIColor.hexValue(0xC2410C)
        }
        // 背景颜色
        if !s.bgColorHex.isEmpty {
            o.bgColor = UIColor(hex: s.bgColorHex)
        } else {
            o.bgColor = dark ? UIColor.hexValue(0x18191B) : UIColor.hexValue(0xFFFFFF)
        }
        return o
    }
}
