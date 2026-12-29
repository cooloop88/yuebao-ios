import UIKit
import CoreGraphics

/// 按 score.json 的坐标用 CoreGraphics 直接绘制整份曲谱。
/// 支持五线谱（及唱谱底谱）与简谱；所有音乐符号来自 Bravura（SMuFL）矢量字形。
final class ScoreRenderer {
    let scene: ScoreScene
    let doc: ScoreDoc
    var fingerArts: [String: [ScoreArt]] = [:]

    private let h: CGFloat = 40          // 五线谱 5 条线总高（= 1 em）
    private let space: CGFloat = 10      // 谱线间距 = h/4
    private let halfStep: CGFloat = 5    // 半格 = h/8

    init(scene: ScoreScene) {
        self.scene = scene
        self.doc = scene.doc
    }

    // MARK: - 入口
    func draw(ctx: CGContext, size: CGSize, dirtyRect: CGRect? = nil) {
        let opts = scene.opts
        // 背景
        opts.bgColor.resolved().setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        if let bg = opts.bgImage {
            let s = bg.size
            if s.width > 0 && s.height > 0 {
                let scale = max(size.width / s.width, size.height / s.height)
                let w = s.width * scale, hh = s.height * scale
                let rect = CGRect(x: (size.width - w) / 2, y: (size.height - hh) / 2, width: w, height: hh)
                ctx.saveGState()
                ctx.setAlpha(0.35)
                bg.draw(in: rect)
                ctx.restoreGState()
            }
        }
        UIGraphicsPushContext(ctx)
        defer { UIGraphicsPopContext() }

        for li in scene.visibleLineIndices {
            guard li < doc.lines.count else { continue }
            if let dirty = dirtyRect {
                let g = scene.lines[li]
                // 每行上下扩展一些（歌词、指法、连线、速度标记可能超出谱表）
                if g.bottom + 150 < dirty.minY || g.top - 110 > dirty.maxY { continue }
            }
            if opts.mode == "jianpu" {
                drawJianpuLine(li, ctx: ctx)
            } else {
                drawStaffLine(li, ctx: ctx)
            }
        }
    }

    // MARK: - 公共坐标工具
    private func lineStaveTop(line: ScoreLine, ls: ScoreLineStave, staff: Int) -> CGFloat {
        if staff <= 1 { return line.y + ls.y }
        let gap = ls.height > 0 ? ls.height - 40 : 90
        return line.y + ls.y + gap
    }

    private func staffTopFor(line: ScoreLine, ls: ScoreLineStave, staff: Int) -> CGFloat {
        return lineStaveTop(line: line, ls: ls, staff: max(1, staff))
    }

    private func measureX(lineIdx: Int, m: Int) -> CGFloat? {
        return scene.lineMeasureXs[lineIdx]?[m]
    }

    private func drawText(_ text: String, ctx: CGContext, x: CGFloat, y: CGFloat, font: UIFont, color: UIColor, align: String = "center") {
        if text.isEmpty { return }
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color.resolved()]
        let ns = text as NSString
        let sz = ns.size(withAttributes: attrs)
        var dx = x - sz.width / 2
        if align == "left" { dx = x }
        if align == "right" { dx = x - sz.width }
        ns.draw(at: CGPoint(x: dx, y: y), withAttributes: attrs)
    }

    // MARK: - 五线谱行绘制
    private func drawStaffLine(_ li: Int, ctx: CGContext) {
        let g = scene.lines[li]
        let line = doc.lines[li]
        let oy = g.offsetY
        let opts = scene.opts
        let color = opts.noteColor
        let light = color.withAlphaComponent(0.62)
        let x0 = g.x
        let x1 = g.right
        if x1 <= x0 { return }

        // 本行的小节宽度表
        let parts0 = doc.parts.first ?? []
        let mFrom = max(0, min(line.m1, parts0.count))
        let mTo = max(mFrom, min(line.m2, parts0.count))

        // 行首小节线
        if mFrom < mTo {
            let topOfFirst = line.y + (line.staves.first?.y ?? 0) + oy
            let bottomOfLast = line.y + oy + 40 + ((line.staves.last?.staves ?? 1) > 1 ? ((line.staves.last?.height ?? 140) - 40) : 0)
            drawBarline(ctx: ctx, x: x0 - 1, top: topOfFirst, bottom: bottomOfLast, color: color, width: 1.2)
        }

        for ls in line.staves {
            if let pf = opts.partFilter, pf != ls.parti { continue }
            guard ls.parti >= 0 && ls.parti < doc.parts.count else { continue }
            let part = doc.parts[ls.parti]
            let staves = max(ls.staves, 1)
            let firstM = max(0, min(line.m1, part.measures.count))
            let lastM = max(firstM, min(line.m2, part.measures.count))
            if firstM >= lastM { continue }

            // 每小节先做基础元素，再单独做音符
            for m in firstM..<lastM {
                let measure = part.measures[m]
                guard let mx = measureX(lineIdx: li, m: m) else { continue }
                let mw = CGFloat(measure.w)

                for staff in 1...staves {
                    let ts = staffTopFor(line: line, ls: ls, staff: staff) + oy
                    let clefName = ls.clefs[staff] ?? ls.clefs[1] ?? "Treble"

                    // 谱线
                    let y0 = ts
                    ctx.setStrokeColor(light.resolved().cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.beginPath()
                    for k in 0..<5 {
                        let y = y0 + CGFloat(k) * space
                        ctx.move(to: CGPoint(x: mx, y: y))
                        ctx.addLine(to: CGPoint(x: mx + mw, y: y))
                    }
                    ctx.strokePath()

                    // 行首：谱号 / 调号 / 拍号
                    if m == firstM {
                        drawClef(ctx: ctx, x: mx + 4, staffTop: ts, clef: clefName, color: color)
                        // 调号
                        let fifths = measure.fifths ?? ls.fifths
                        let keyStart = mx + 0.80 * h
                        let kGlyphs = Smufl.keySignatureLines(fifths: fifths)
                        let kOff = Smufl.keyLineOffset(clef: clefName)
                        let middle = Smufl.clefMiddle(clef: clefName)
                        var ki = 0
                        while ki < kGlyphs.count {
                            let kg = kGlyphs[ki]
                            let kx = keyStart + CGFloat(ki) * 0.30 * h
                            let ky = ts + h / 2 - (CGFloat(kg.line + kOff) - middle) * halfStep
                            Smufl.draw(kg.code, ctx: ctx, x: kx, y: ky, size: h, color: color)
                            ki += 1
                        }
                        // 拍号
                        if let tm = (ls.time ?? measure.time) {
                            let keyw = max(CGFloat(measure.keyw), 30)
                            let timeX = mx + keyw + 3
                            drawTimeSignature(ctx: ctx, x: timeX, staffTop: ts, time: tm, color: color)
                        }
                    } else {
                        // 行中小节的变拍号
                        if let tm = measure.time {
                            drawTimeSignature(ctx: ctx, x: mx + 6, staffTop: ts, time: tm, color: color)
                        }
                        if let f = measure.fifths, f != ls.fifths {
                            // 行内调号变化（简化：显示在行首位置）
                            let kGlyphs = Smufl.keySignatureLines(fifths: f)
                            let kOff = Smufl.keyLineOffset(clef: clefName)
                            let middle = Smufl.clefMiddle(clef: clefName)
                            var ki = 0
                            while ki < kGlyphs.count {
                                let kg = kGlyphs[ki]
                                let kx = mx + 6 + CGFloat(ki) * 0.30 * h
                                let ky = ts + h / 2 - (CGFloat(kg.line + kOff) - middle) * halfStep
                                Smufl.draw(kg.code, ctx: ctx, x: kx, y: ky, size: h, color: color)
                                ki += 1
                            }
                        }
                    }

                    // 小节内音符
                    drawMeasureNotes(ctx: ctx, part: part, measure: measure, measureIdx: m, mx: mx, staffTop: ts, staff: staff, clefName: clefName, lineIdx: li, color: color)

                    // 小节线
                    let barX = mx + mw
                    if let rb = measure.rbar, rb.type == "light-heavy" || rb.type == "heavy-light" || rb.hasRepeat {
                        drawRepeatBarline(ctx: ctx, x: barX, staffTop: ts, barline: rb, isRight: true, color: color)
                    } else {
                        drawBarline(ctx: ctx, x: barX, top: ts, bottom: ts + h, color: color, width: 1.15)
                    }
                    if let lb = measure.lbar, (lb.hasRepeat || lb.type == "heavy-light" || lb.type == "light-heavy"), m == firstM {
                        drawRepeatBarline(ctx: ctx, x: mx - 1, staffTop: ts, barline: lb, isRight: false, color: color)
                    }
                }

                // 找有歌词的 staff（按音符自身 staff 绘制歌词统一在音符循环中处理）
                // 速度标记
                for d in measure.dirs where d.type == "metronome" {
                    let dx = mx + CGFloat(d.x)
                    let dy = tsBase(line: line, ls: ls, staff: max(1, d.staff)) + oy + CGFloat(d.y)
                    Smufl.draw(Smufl.metronomeQuarterUp, ctx: ctx, x: dx, y: dy, size: h * 0.85, color: color)
                    var val = d.value
                    if val.isEmpty {
                        var lastText = ""
                        for item in d.items {
                            if !item.text.isEmpty { lastText = item.text }
                        }
                        val = lastText
                    }
                    let mf = UIFont.systemFont(ofSize: h * 0.30, weight: .medium)
                    drawText("= \(val)", ctx: ctx, x: dx + 0.42 * h, y: dy - 0.74 * h, font: mf, color: color, align: "left")
                }
            }
        }

        // 小节号（每行第一个小节上方）
        if opts.showMeasureNum, mFrom < parts0.count {
            let numText = parts0[mFrom].num.isEmpty ? "\(mFrom + 1)" : parts0[mFrom].num
            var topMost = line.y
            if let firstStave = line.staves.first {
                topMost = line.y + firstStave.y
            }
            drawText(numText, ctx: ctx, x: x0, y: topMost + oy - 22, font: UIFont.systemFont(ofSize: 12, weight: .medium), color: color.withAlphaComponent(0.55), align: "left")
        }
    }

    private func tsBase(line: ScoreLine, ls: ScoreLineStave, staff: Int) -> CGFloat {
        return lineStaveTop(line: line, ls: ls, staff: staff)
    }
    private func tsTopForStaff0(line: ScoreLine, ls: ScoreLineStave) -> CGFloat {
        return line.y + ls.y
    }

    private func drawClef(ctx: CGContext, x: CGFloat, staffTop: CGFloat, clef: String, color: UIColor) {
        let info = Smufl.clefGlyph(clef)
        Smufl.draw(info.code, ctx: ctx, x: x, y: staffTop + info.originLines * space, size: h, color: color)
    }

    private func drawTimeSignature(ctx: CGContext, x: CGFloat, staffTop: CGFloat, time: ScoreTimeSig, color: UIColor) {
        let top = time.beats
        let bottom = time.beatUnit > 0 ? time.beatUnit : 4
        guard top > 0, top < 10, bottom > 0, bottom < 10 else { return }
        Smufl.draw(Smufl.timeDigit(top), ctx: ctx, x: x, y: staffTop + h * 0.25, size: h, color: color)
        Smufl.draw(Smufl.timeDigit(bottom), ctx: ctx, x: x, y: staffTop + h * 0.75, size: h, color: color)
    }

    private func drawBarline(ctx: CGContext, x: CGFloat, top: CGFloat, bottom: CGFloat, color: UIColor, width: CGFloat) {
        ctx.setStrokeColor(color.resolved().cgColor)
        ctx.setLineWidth(width)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x, y: top))
        ctx.addLine(to: CGPoint(x: x, y: bottom))
        ctx.strokePath()
    }

    private func drawRepeatBarline(ctx: CGContext, x: CGFloat, staffTop: CGFloat, barline: ScoreBarline, isRight: Bool, color: UIColor) {
        let top = staffTop
        let bottom = staffTop + h
        let thin: CGFloat = 1.2
        let thick: CGFloat = 4.0
        let isRepeat = barline.hasRepeat && (barline.repeatDir == "backward" || barline.repeatDir == "forward")
        if isRepeat {
            // 点
            let dotX = isRight ? x - 9 : x + 9
            ctx.setFillColor(color.resolved().cgColor)
            for k in 0..<2 {
                let cy = staffTop + space * (k == 0 ? 1.5 : 2.5)
                ctx.fillEllipse(in: CGRect(x: dotX - 2.1, y: cy - 2.1, width: 4.2, height: 4.2))
            }
        }
        if isRight {
            drawBarline(ctx: ctx, x: x - thick - 3, top: top, bottom: bottom, color: color, width: thin)
            drawBarline(ctx: ctx, x: x - thick / 2, top: top, bottom: bottom, color: color, width: thick)
        } else {
            drawBarline(ctx: ctx, x: x + thick / 2, top: top, bottom: bottom, color: color, width: thick)
            drawBarline(ctx: ctx, x: x + thick + 3, top: top, bottom: bottom, color: color, width: thin)
        }
    }

    // MARK: - 小节内音符
    private func drawMeasureNotes(ctx: CGContext, part: [ScoreMeasure], measure: ScoreMeasure, measureIdx: Int, mx: CGFloat, staffTop: CGFloat, staff: Int, clefName: String, lineIdx: Int, color: UIColor) {
        let opts = scene.opts
        let middle = Smufl.clefMiddle(clef: clefName)
        let notes = measure.notes

        func elemY(_ e: ScoreElem) -> CGFloat {
            return staffTop + h / 2 - (CGFloat(e.line) - middle) * halfStep
        }
        func noteBaseY(_ n: ScoreNote) -> CGFloat {
            if let e = n.elems.first { return elemY(e) }
            return staffTop + h / 2
        }

        // 1. 音符头、符干、符尾、临时记号、附点
        for n in notes where staff <= 1 || n.staff == staff {
            let nx = mx + CGFloat(n.x)
            if n.isRest {
                drawRest(ctx: ctx, n: n, x: nx, staffTop: staffTop, color: color)
                continue
            }
            guard let firstElem = n.elems.first else { continue }
            let baseY = elemY(firstElem)
            let headSize = n.isGrace ? h * 0.62 : h
            for e in n.elems {
                let ey = elemY(e)
                let code: UInt32
                switch n.type {
                case 1: code = Smufl.noteheadWhole
                case 2: code = Smufl.noteheadHalf
                default: code = Smufl.noteheadBlack
                }
                Smufl.drawCentered(code, ctx: ctx, cx: nx, cy: ey, size: headSize, color: color)
                if n.type == 1 && headSize < h {
                    // 倍全音符略
                }
            }
            // 临时记号
            var accOff: CGFloat = 0
            for e in n.elems {
                let accCode = accidentalCode(e.acc, alter: e.alter)
                if let ac = accCode {
                    let ay = elemY(e)
                    Smufl.draw(ac, ctx: ctx, x: nx - 0.46 * h - accOff, y: ay, size: h * 0.92, color: color)
                    accOff += 0.20 * h
                }
            }
            // 和弦：所有符头放在全部画完之后；符干
            if let stem = n.stem, !n.isGrace || true {
                let up = stem.up || stem.type == "up"
                let stemX = nx + (up ? 0.1475 * h : -0.1475 * h)
                let tipY = baseY + CGFloat(stem.y)
                var y0 = baseY
                var y1 = tipY
                for e in n.elems {
                    let ey = elemY(e)
                    y0 = min(y0, ey, tipY)
                    y1 = max(y1, ey, tipY)
                }
                ctx.setStrokeColor(color.resolved().cgColor)
                ctx.setLineWidth(max(1.1, 0.03 * h))
                ctx.beginPath()
                ctx.move(to: CGPoint(x: stemX, y: y0))
                ctx.addLine(to: CGPoint(x: stemX, y: y1))
                ctx.strokePath()

                // 符尾（不在符梁中）
                if n.type >= 8 && !n.inbeam {
                    var level = 1
                    switch n.type {
                    case 8: level = 1
                    case 16: level = 2
                    case 32: level = 3
                    case 64: level = 4
                    default: level = 1
                    }
                    let flagCodesUp: [UInt32] = [Smufl.flag8thUp, Smufl.flag16thUp, Smufl.flag32ndUp, Smufl.flag64thUp]
                    let flagCodesDown: [UInt32] = [Smufl.flag8thDown, Smufl.flag16thDown, Smufl.flag32ndDown, Smufl.flag64thDown]
                    let code = up ? flagCodesUp[min(level - 1, 3)] : flagCodesDown[min(level - 1, 3)]
                    Smufl.draw(code, ctx: ctx, x: stemX, y: tipY, size: h, color: color)
                }
            }
            // 附点
            if n.dots > 0 {
                var dotY = baseY
                if !n.isGrace {
                    // 在线上时上移半格
                    let rel = (dotY - staffTop) / space
                    if abs(rel - rel.rounded()) < 0.12 { dotY -= space / 2 }
                }
                for k in 0..<min(n.dots, 3) {
                    let dx = nx + 0.40 * h + CGFloat(k) * 0.20 * h
                    Smufl.drawCentered(Smufl.augmentationDot, ctx: ctx, cx: dx, cy: dotY, size: h * 0.9, color: color)
                }
            }
            // 装饰音斜线
            if n.isGrace && n.graceSlash {
                ctx.setStrokeColor(color.resolved().cgColor)
                ctx.setLineWidth(1.3)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: nx - 8, y: baseY + 8))
                ctx.addLine(to: CGPoint(x: nx + 10, y: baseY - 12))
                ctx.strokePath()
            }
        }

        // 2. 符梁
        for n in notes where staff <= 1 || n.staff == staff {
            guard let stem = n.stem, !n.beams.isEmpty else { continue }
            let up = stem.up || stem.type == "up"
            let nx = mx + CGFloat(n.x)
            let stemX = nx + (up ? 0.1475 * h : -0.1475 * h)
            let baseY = noteBaseY(n)
            for b in n.beams {
                let sy = baseY + CGFloat(b.y1)
                let ey = baseY + CGFloat(b.y2)
                var ex = stemX
                var tx = stemX
                if b.hasN2 {
                    let idx = b.n2
                    if idx >= 0 && idx < notes.count {
                        let tn = notes[idx]
                        tx = mx + CGFloat(tn.x)
                        if let ts = tn.stem {
                            let tup = ts.up || ts.type == "up"
                            tx += (tup ? 0.1475 * h : -0.1475 * h)
                        } else {
                            tx += (up ? 0.1475 * h : -0.1475 * h)
                        }
                        ex = tx
                    }
                } else if b.hasX2 {
                    ex = stemX + CGFloat(b.x2)
                } else {
                    continue
                }
                let thickness: CGFloat = 0.5 * space
                ctx.setFillColor(color.resolved().cgColor)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: stemX, y: sy - thickness / 2))
                ctx.addLine(to: CGPoint(x: ex, y: ey - thickness / 2))
                ctx.addLine(to: CGPoint(x: ex, y: ey + thickness / 2))
                ctx.addLine(to: CGPoint(x: stemX, y: sy + thickness / 2))
                ctx.closePath()
                ctx.fillPath()
            }
        }

        // 3. 连线 / 连音
        var drawnTuplets = Set<String>()
        for (ni, n) in notes.enumerated() where staff <= 1 || n.staff == staff {
            let baseY = noteBaseY(n)
            let nx = mx + CGFloat(n.x)
            for e in n.elems {
                for p in e.pairs {
                    let x1 = nx + CGFloat(p.x1)
                    let y1 = baseY + CGFloat(p.y1)
                    let x2 = nx + CGFloat(p.x2)
                    let y2 = baseY + CGFloat(p.y2)
                    if p.type == "tuplet" {
                        let key = "\(measureIdx)-\(p.n2)-\(Int(p.x2))-\(Int(p.y1))"
                        if drawnTuplets.contains(key) { continue }
                        drawnTuplets.insert(key)
                        drawTuplet(ctx: ctx, x1: x1, x2: x2, y: y1, value: p.value, color: color)
                        continue
                    }
                    // 跨行连线：裁剪到本行（找不到目标则画短弧）
                    let line = doc.lines[lineIdx]
                    let g = scene.lines[lineIdx]
                    var endX = x2
                    var endY = y2
                    let lineRight = g.right - 6
                    if endX > lineRight { endX = lineRight }
                    if endX <= x1 + 4 { continue }
                    if endY < g.top - 10 || endY > g.bottom + 100 {
                        // 目标不在本行视觉范围内，向本行右端画一截顺滑弧线
                        endY = y1
                    }
                    let up = p.up
                    let dx = endX - x1
                    let dy = endY - y1
                    let curveH = min(max(abs(dx) * 0.16, 14), 70) + abs(dy) * 0.22
                    let c1 = CGPoint(x: x1 + dx * 0.28, y: y1 + dy * 0.28 + (up ? -curveH : curveH))
                    let c2 = CGPoint(x: x1 + dx * 0.72, y: y1 + dy * 0.72 + (up ? -curveH : curveH))
                    ctx.setStrokeColor(color.resolved().cgColor)
                    ctx.setLineWidth(p.type == "tied" ? 1.7 : 1.5)
                    ctx.setLineCap(.round)
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: x1, y: y1))
                    ctx.addCurve(to: CGPoint(x: endX, y: endY), control1: c1, control2: c2)
                    ctx.strokePath()
                    _ = line
                }
            }
        }
        ctx.setLineCap(.butt)

        // 4. 歌词
        if opts.showLyrics {
            for n in notes {
                if n.lyrics.isEmpty { continue }
                let nStaffTop = staffTop + CGFloat(n.staff > 1 ? 0 : 0)   // 歌词属于本谱表
                for ly in n.lyrics {
                    let lx = mx + CGFloat(ly.x)
                    let lyY = nStaffTop + CGFloat(ly.y)
                    let fs = max(12, CGFloat(ly.fontSize))
                    drawText(ly.text, ctx: ctx, x: lx, y: lyY - fs * 0.92, font: UIFont.systemFont(ofSize: fs, weight: .medium), color: color.withAlphaComponent(0.92))
                }
            }
        }

        // 5. 装饰记号与指法
        for n in notes where staff <= 1 || n.staff == staff {
            let baseY = noteBaseY(n)
            let nx = mx + CGFloat(n.x)
            for a in n.arts {
                drawArt(ctx: ctx, art: a, x: nx, y: baseY, color: color)
            }
            if opts.showFinger {
                let ids = n.elems.map { $0.id }
                for id in ids {
                    if let fa = fingerArts[id] {
                        for a in fa {
                            let fx = nx + CGFloat(a.x)
                            let fy = baseY + CGFloat(a.y)
                            let fs = 0.32 * h
                            drawText(a.val, ctx: ctx, x: fx, y: fy - fs * 0.92, font: UIFont.systemFont(ofSize: fs, weight: .semibold), color: color.withAlphaComponent(0.78))
                        }
                    }
                }
            }
        }
    }

    private func accidentalCode(_ acc: String, alter: Int) -> UInt32? {
        switch acc.lowercased() {
        case "sharp": return Smufl.accidentalSharp
        case "flat": return Smufl.accidentalFlat
        case "natural": return Smufl.accidentalNatural
        case "doublesharp": return Smufl.accidentalDoubleSharp
        case "doubleflat": return Smufl.accidentalDoubleFlat
        default: return nil
        }
    }

    private func drawRest(ctx: CGContext, n: ScoreNote, x: CGFloat, staffTop: CGFloat, color: UIColor) {
        let code: UInt32
        var cy: CGFloat = staffTop + 2 * space
        if n.restNums >= 4 || n.type == 1 {
            code = Smufl.restWhole
            cy = staffTop + space + 0.063 * h
        } else if n.restNums == 2 || (n.type == 2 && n.restNums == 0) {
            code = Smufl.restHalf
            cy = staffTop + 2 * space - 0.070 * h
        } else {
            switch n.type {
            case 8: code = Smufl.rest8th
            case 16: code = Smufl.rest16th
            case 32: code = Smufl.rest32nd
            case 64: code = Smufl.rest64th
            default: code = Smufl.restQuarter
            }
        }
        Smufl.drawCentered(code, ctx: ctx, cx: x, cy: cy, size: h, color: color)
        if n.dots > 0 {
            for k in 0..<min(n.dots, 3) {
                let dx = x + 0.27 * h + CGFloat(k) * 0.18 * h
                Smufl.drawCentered(Smufl.augmentationDot, ctx: ctx, cx: dx, cy: cy, size: h * 0.9, color: color)
            }
        }
    }

    private func drawTuplet(ctx: CGContext, x1: CGFloat, x2: CGFloat, y: CGFloat, value: Double, color: UIColor) {
        let a = min(x1, x2), b = max(x1, x2)
        if b - a < 4 { return }
        ctx.setStrokeColor(color.resolved().cgColor)
        ctx.setLineWidth(1.2)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: a, y: y))
        ctx.addLine(to: CGPoint(x: b, y: y))
        ctx.move(to: CGPoint(x: a, y: y - 5))
        ctx.addLine(to: CGPoint(x: a, y: y + 5))
        ctx.move(to: CGPoint(x: b, y: y - 5))
        ctx.addLine(to: CGPoint(x: b, y: y + 5))
        ctx.strokePath()
        let v = value > 0 ? Int(value) : 3
        let fs = h * 0.30
        let mid = (a + b) / 2
        ctx.setFillColor(color.resolved().setAlpha(1).cgColor)
        _ = ctx
        // 数字底衬（遮住中间水平线）
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: fs, weight: .bold), .foregroundColor: color.resolved()]
        let text = "\(v)" as NSString
        let sz = text.size(withAttributes: attrs)
        // 用背景色清掉一小段线（简单用白色/透明无法确定，这里直接绘制数字加描边效果）
        text.draw(at: CGPoint(x: mid - sz.width / 2, y: y - sz.height / 2), withAttributes: attrs)
    }

    private func drawArt(ctx: CGContext, art: ScoreArt, x: CGFloat, y: CGFloat, color: UIColor) {
        let ax = x + CGFloat(art.x)
        let ay = y + CGFloat(art.y)
        switch art.type {
        case "fingering":
            let fs = 0.32 * h
            drawText(art.val, ctx: ctx, x: ax, y: ay - fs * 0.92, font: UIFont.systemFont(ofSize: fs, weight: .semibold), color: color.withAlphaComponent(0.78))
        case "T":
            Smufl.draw(Smufl.ornamentTrill, ctx: ctx, x: ax - 0.16 * h, y: ay, size: h * 0.80, color: color)
        case "h":
            Smufl.draw(Smufl.ornamentMordent, ctx: ctx, x: ax - 0.14 * h, y: ay, size: h * 0.72, color: color)
        case "inverted-mordent":
            Smufl.draw(Smufl.ornamentMordentInverted, ctx: ctx, x: ax - 0.14 * h, y: ay, size: h * 0.72, color: color)
        case "accent":
            Smufl.draw(Smufl.articulationAccentAbove, ctx: ctx, x: ax - 0.12 * h, y: art.up ? ay : ay + 0.5 * h, size: h * 0.55, color: color)
        case "V", "houwanyin", "qianwanyin", "dieyin":
            drawText("∨", ctx: ctx, x: ax, y: ay - 0.32 * h, font: UIFont.systemFont(ofSize: h * 0.32, weight: .medium), color: color.withAlphaComponent(0.8))
        case "arpeggiate":
            // 竖波浪线
            ctx.setStrokeColor(color.resolved().cgColor)
            ctx.setLineWidth(1.2)
            ctx.beginPath()
            let yTop = y - 12
            let yBot = y + 24
            var yy = yTop
            var flip = false
            ctx.move(to: CGPoint(x: ax, y: yTop))
            while yy < yBot {
                let ny = min(yy + 6, yBot)
                let cx = ax + (flip ? -2.5 : 2.5)
                ctx.addQuadCurve(to: CGPoint(x: ax, y: ny), control: CGPoint(x: cx, y: (yy + ny) / 2))
                yy = ny
                flip.toggle()
            }
            ctx.strokePath()
        default:
            break
        }
    }

    // MARK: - 简谱行绘制
    private func drawJianpuLine(_ li: Int, ctx: CGContext) {
        let g = scene.lines[li]
        let line = doc.lines[li]
        let oy = g.offsetY
        let opts = scene.opts
        let color = opts.noteColor
        let parts0 = doc.parts.first ?? []
        let mFrom = max(0, min(line.m1, parts0.count))
        let mTo = max(mFrom, min(line.m2, parts0.count))
        let fifths = opts.fixedDo ? 0 : (line.staves.first?.fifths ?? doc.fifths)
        let tonic = ((fifths * 7) % 12 + 12) % 12

        for ls in line.staves {
            if let pf = opts.partFilter, pf != ls.parti { continue }
            guard ls.parti >= 0 && ls.parti < doc.parts.count else { continue }
            let part = doc.parts[ls.parti]
            let staves = max(ls.staves, 1)
            let firstM = max(0, min(line.m1, part.measures.count))
            let lastM = max(firstM, min(line.m2, part.measures.count))
            for staff in 1...staves {
                let ts = staffTopFor(line: line, ls: ls, staff: staff) + oy
                let digitFontSize = h * 0.36 * max(0.8, opts.jianpuSize)
                let digitFont = UIFont.systemFont(ofSize: digitFontSize, weight: .semibold)
                let midY = ts + h / 2

                // 小节线（简谱用一条长竖线贯穿 5 线高度即可）
                for m in firstM..<lastM {
                    let measure = part.measures[m]
                    guard let mx = measureX(lineIdx: li, m: m) else { continue }
                    let mw = CGFloat(measure.w)
                    ctx.setStrokeColor(color.withAlphaComponent(0.28).resolved().cgColor)
                    ctx.setLineWidth(1.0)
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: mx, y: ts - 6))
                    ctx.addLine(to: CGPoint(x: mx, y: ts + h + 6))
                    if m == lastM - 1 {
                        ctx.move(to: CGPoint(x: mx + mw, y: ts - 6))
                        ctx.addLine(to: CGPoint(x: mx + mw, y: ts + h + 6))
                    }
                    ctx.strokePath()

                    for n in measure.notes where staff <= 1 || n.staff == staff {
                        let cx = mx + CGFloat(n.x)
                        if n.isRest {
                            let fs = digitFontSize
                            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: fs - 2, weight: .regular), .foregroundColor: color.withAlphaComponent(0.55).resolved()]
                            let t = "0" as NSString
                            let sz = t.size(withAttributes: attrs)
                            t.draw(at: CGPoint(x: cx - sz.width / 2, y: midY - sz.height / 2), withAttributes: attrs)
                            drawJianpuDuration(ctx: ctx, x: cx, y: midY + fs * 0.50, type: n.type, dots: n.dots, color: color.withAlphaComponent(0.6))
                            continue
                        }
                        guard let e = n.elems.first else { continue }
                        let midi = e.midi + opts.transposeDisplay + opts.audioOctaveShift * 12
                        let pc = ((midi % 12) + 12) % 12
                        let rel = opts.fixedDo ? pc : ((pc - tonic + 12) % 12)
                        let digits = [1, 1, 2, 2, 3, 4, 4, 5, 5, 6, 6, 7]
                        let accs = ["", "#", "", "#", "", "", "#", "", "#", "", "#", ""]
                        let digit = digits[rel]
                        let acc = accs[rel]
                        let octave = Int(floor(Double(midi) / 12.0)) - 1
                        let fs = digitFontSize
                        let text = "\(digit)" as NSString
                        let attrs: [NSAttributedString.Key: Any] = [.font: digitFont, .foregroundColor: color.resolved()]
                        let sz = text.size(withAttributes: attrs)
                        let baseY = midY - sz.height / 2
                        if !acc.isEmpty {
                            let aAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: fs * 0.55, weight: .bold), .foregroundColor: color.resolved()]
                            (acc as NSString).draw(at: CGPoint(x: cx - sz.width / 2 - fs * 0.36, y: midY - fs * 0.66), withAttributes: aAttrs)
                        }
                        text.draw(at: CGPoint(x: cx - sz.width / 2, y: baseY), withAttributes: attrs)
                        // 高低音点
                        ctx.setFillColor(color.resolved().cgColor)
                        if octave > 4 {
                            for k in 0..<min(octave - 4, 3) {
                                let dy = midY - fs * 0.62 - CGFloat(k) * 5.0
                                ctx.fillEllipse(in: CGRect(x: cx - 1.7, y: dy - 1.7, width: 3.4, height: 3.4))
                            }
                        } else if octave < 4 {
                            for k in 0..<min(4 - octave, 3) {
                                let dy = midY + fs * 0.62 + CGFloat(k) * 5.0 + 2
                                ctx.fillEllipse(in: CGRect(x: cx - 1.7, y: dy - 1.7, width: 3.4, height: 3.4))
                            }
                        }
                        drawJianpuDuration(ctx: ctx, x: cx, y: midY + fs * 0.52, type: n.type, dots: n.dots, color: color.withAlphaComponent(0.7))
                        // 歌词
                        if opts.showLyrics {
                            for ly in n.lyrics {
                                let lx = mx + CGFloat(ly.x)
                                let fs2 = max(12, CGFloat(ly.fontSize)) * 0.82
                                drawText(ly.text, ctx: ctx, x: lx, y: midY + 38, font: UIFont.systemFont(ofSize: fs2, weight: .medium), color: color.withAlphaComponent(0.85))
                            }
                        }
                    }
                }
            }
        }
        // 小节号
        if opts.showMeasureNum, mFrom < parts0.count {
            let numText = parts0[mFrom].num.isEmpty ? "\(mFrom + 1)" : parts0[mFrom].num
            var topMost = line.y + oy
            if let firstStave = line.staves.first {
                topMost = line.y + firstStave.y + oy
            }
            let nf = UIFont.systemFont(ofSize: 12, weight: .medium)
            drawText(numText, ctx: ctx, x: g.x, y: topMost - 26, font: nf, color: color.withAlphaComponent(0.55), align: "left")
        }
    }

    private func drawJianpuDuration(ctx: CGContext, x: CGFloat, y: CGFloat, type: Int, dots: Int, color: UIColor) {
        // 减时线
        var lines = 0
        switch type {
        case 8: lines = 1
        case 16: lines = 2
        case 32: lines = 3
        case 64: lines = 4
        default: lines = 0
        }
        if lines > 0 {
            let w: CGFloat = h * 0.30
            ctx.setStrokeColor(color.resolved().cgColor)
            ctx.setLineWidth(1.4)
            ctx.beginPath()
            for k in 0..<lines {
                let yy = y + CGFloat(k) * 3.6
                ctx.move(to: CGPoint(x: x - w / 2, y: yy))
                ctx.addLine(to: CGPoint(x: x + w / 2, y: yy))
            }
            ctx.strokePath()
        }
        if dots > 0 {
            ctx.setFillColor(color.resolved().cgColor)
            for k in 0..<min(dots, 2) {
                let dx = x + h * 0.26 + CGFloat(k) * 5
                ctx.fillEllipse(in: CGRect(x: dx - 1.7, y: y - 3.0, width: 3.4, height: 3.4))
            }
        }
    }
}
