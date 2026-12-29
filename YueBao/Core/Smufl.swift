import UIKit
import CoreText

/// Bravura（SMuFL）音乐字体渲染辅助：从字体中取出矢量字形路径并用 CoreGraphics 绘制。
/// 这样谱号、符头、休止符、升降号等音乐符号都是任意缩放的干净矢量，且不依赖第三方库。
enum Smufl {
    // 谱号
    static let gClef: UInt32 = 0xE050
    static let gClef8vb: UInt32 = 0xE052
    static let fClef: UInt32 = 0xE062
    static let cClef: UInt32 = 0xE05C
    // 符头
    static let noteheadWhole: UInt32 = 0xE0A2
    static let noteheadHalf: UInt32 = 0xE0A3
    static let noteheadBlack: UInt32 = 0xE0A4
    // 符尾
    static let flag8thUp: UInt32 = 0xE240
    static let flag8thDown: UInt32 = 0xE241
    static let flag16thUp: UInt32 = 0xE242
    static let flag16thDown: UInt32 = 0xE243
    static let flag32ndUp: UInt32 = 0xE244
    static let flag32ndDown: UInt32 = 0xE245
    static let flag64thUp: UInt32 = 0xE246
    static let flag64thDown: UInt32 = 0xE247
    // 休止符
    static let restWhole: UInt32 = 0xE4E3
    static let restHalf: UInt32 = 0xE4E4
    static let restQuarter: UInt32 = 0xE4E5
    static let rest8th: UInt32 = 0xE4E6
    static let rest16th: UInt32 = 0xE4E7
    static let rest32nd: UInt32 = 0xE4E8
    static let rest64th: UInt32 = 0xE4E9
    // 临时记号与附点
    static let accidentalFlat: UInt32 = 0xE260
    static let accidentalNatural: UInt32 = 0xE261
    static let accidentalSharp: UInt32 = 0xE262
    static let accidentalDoubleSharp: UInt32 = 0xE263
    static let accidentalDoubleFlat: UInt32 = 0xE264
    static let augmentationDot: UInt32 = 0xE1E7
    // 装饰音
    static let ornamentTrill: UInt32 = 0xE566
    static let ornamentTurn: UInt32 = 0xE567
    static let ornamentMordent: UInt32 = 0xE56D
    static let ornamentMordentInverted: UInt32 = 0xE56C
    static let arpeggiato: UInt32 = 0xEAA9
    static let fermataAbove: UInt32 = 0xE4C0
    static let articulationAccentAbove: UInt32 = 0xE4A0
    static let articulationAccentBelow: UInt32 = 0xE4A1
    // 节拍器音符
    static let metronomeQuarterUp: UInt32 = 0xECA5

    /// 时间数字：0-9 => 0xE080...0xE089
    static func timeDigit(_ d: Int) -> UInt32 {
        return UInt32(0xE080 + max(0, min(9, d)))
    }

    private static var pathCache: [UInt32: CGPath] = [:]
    private static let lock = NSLock()
    private static let font: CTFont? = CTFontCreateWithName("Bravura" as CFString, 1000, nil)

    static func glyphPath(_ code: UInt32) -> CGPath? {
        lock.lock(); defer { lock.unlock() }
        if let p = pathCache[code] { return p }
        guard let f = font else { return nil }
        var chars: [UniChar] = [UniChar(code & 0xFFFF)]
        var glyphs: [CGGlyph] = [0]
        guard CTFontGetGlyphsForCharacters(f, &chars, &glyphs, 1), glyphs[0] != 0 else { return nil }
        guard let path = CTFontCreatePathForGlyph(f, glyphs[0], nil) else { return nil }
        pathCache[code] = path
        return path
    }

    /// 以 (x, y) 为字形原点（基线）绘制，size = 1 em 的像素数（1 em = 4 个谱线间距，即 h）。
    static func draw(_ code: UInt32, ctx: CGContext, x: CGFloat, y: CGFloat, size: CGFloat, color: UIColor) {
        guard let path = glyphPath(code) else { return }
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.scaleBy(x: size / 1000.0, y: -size / 1000.0)
        ctx.addPath(path)
        ctx.setFillColor(color.resolved().cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// 以 (cx, cy) 为字形外接矩形中心绘制（用于符头、附点、休止符等）
    static func drawCentered(_ code: UInt32, ctx: CGContext, cx: CGFloat, cy: CGFloat, size: CGFloat, color: UIColor) {
        guard let path = glyphPath(code) else { return }
        let bb = path.boundingBoxOfPath
        let sx = size / 1000.0
        // 目标：字形 bbox 中心对齐到 (cx, cy)
        let bx = bb.midX * sx
        let by = bb.midY * sx
        ctx.saveGState()
        ctx.translateBy(x: cx - bx, y: cy + by)
        ctx.scaleBy(x: sx, y: -sx)
        ctx.addPath(path)
        ctx.setFillColor(color.resolved().cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func glyphSize(_ code: UInt32) -> CGSize {
        guard let p = glyphPath(code) else { return .zero }
        let bb = p.boundingBoxOfPath
        return CGSize(width: bb.width / 1000.0, height: bb.height / 1000.0)
    }

    /// 谱号名称 -> 字形与相对谱表顶的纵坐标（以谱线间距 space = h/4 为单位，标准五线 0=顶线, 4=底线）
    /// SMuFL 字形原点位于对应基准线：gClef 在 G 线(2)，fClef 在 F 线(3)，cClef 在 C 线(2)。
    static func clefGlyph(_ name: String) -> (code: UInt32, originLines: CGFloat) {
        switch name {
        case "Bass": return (fClef, 3.0)
        case "Alto": return (cClef, 2.0)
        case "Tenor": return (cClef, 2.0)
        case "Treble8vb": return (gClef8vb, 2.0)
        default: return (gClef, 2.0)
        }
    }

    /// 调号升降号在五线谱上的纵向位置（以 treble 谱的 "line" 值表示，line 单位见 ScoreElem.line；
    /// 0 = 高音谱第三线 B4，每 +1 向上一个自然音级）。
    static func keySignatureLines(fifths: Int) -> [(code: UInt32, line: Int)] {
        let sharpOrder = [4, 1, 5, 2, -1, 3, 0]      // F C G D A E B（treble）
        let flatOrder = [0, 3, -1, 2, -2, 1, -3]     // B E A D G C F（treble）
        var out: [(UInt32, Int)] = []
        if fifths > 0 {
            for i in 0..<min(fifths, 7) { out.append((accidentalSharp, sharpOrder[i])) }
        } else if fifths < 0 {
            for i in 0..<min(-fifths, 7) { out.append((accidentalFlat, flatOrder[i])) }
        }
        return out
    }

    /// 谱号相对 treble 表的 line 偏移
    static func keyLineOffset(clef: String) -> Int {
        switch clef {
        case "Bass": return -14
        case "Alto": return -7
        case "Tenor": return -7
        default: return 0
        }
    }

    static func clefMiddle(clef: String) -> CGFloat {
        switch clef {
        case "Bass": return -12
        case "Alto": return -6
        case "Tenor": return -6
        default: return 0
        }
    }
}
