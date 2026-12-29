import UIKit
import QuartzCore

// MARK: - AI 陪练数据模型

/// AI 陪练模式：进阶挑战（跟奏）、全曲测评、基础练习（分段）
enum AIPracticeMode: Int, CaseIterable {
    case follow = 0
    case free = 1
    case stuck = 2

    var title: String {
        switch self {
        case .follow: return "进阶挑战"
        case .free: return "全曲测评"
        case .stuck: return "基础练习"
        }
    }

    var shortTitle: String {
        switch self {
        case .follow: return "跟奏整曲"
        case .free: return "完整测评"
        case .stuck: return "分段练习"
        }
    }

    var explain: String {
        switch self {
        case .follow:
            return "跟随伴奏从头演奏到尾，连续命中可累积连击加成，冲击更高得分。"
        case .free:
            return "完整演奏整首曲目，结束后根据准确率生成评级。"
        case .stuck:
            return "按乐句分段循环练习，每段准确率达到 75% 即可进入下一段。"
        }
    }

    var shortExplain: String {
        switch self {
        case .follow: return "跟随伴奏演奏高亮音符，连击越高得分越高"
        case .free: return "完整演奏整首曲目，结束后生成评级"
        case .stuck: return "按乐句分段练习，每段准确率达到 75% 进入下一段"
        }
    }

    var startTitle: String {
        switch self {
        case .follow: return "开始挑战"
        case .free: return "开始测评"
        case .stuck: return "开始练习"
        }
    }

    /// 退出确认文案（对应原版 eAiMode_follow / eAiMode_free / eAiMode_stuck）
    var exitConfirm: String {
        switch self {
        case .follow: return "确定要结束进阶挑战吗？当前连击与得分将不会保留。"
        case .free: return "确定要结束全曲测评吗？本次测评成绩将不会记录。"
        case .stuck: return "确定要结束基础练习吗？当前练习进度将不会保存。"
        }
    }
}

enum AINoteState {
    case pending, hit, miss
}

/// AI 陪练的目标音符
final class AIPracticeNote {
    let time: Double          // 谱面时间（秒，原速）
    let midi: Int             // 原始旋律音高
    let targetMidi: Int       // 实际发声音高（含变调 + 八度偏移）
    let duration: Double
    var state: AINoteState = .pending
    var judgedAt: Double = -1 // 判定时的谱面时间

    init(time: Double, midi: Int, targetMidi: Int, duration: Double) {
        self.time = time
        self.midi = midi
        self.targetMidi = targetMidi
        self.duration = duration
    }
}

struct AIPracticeSegment {
    let title: String
    let startTime: Double
    let endTime: Double
}

func aiIsBlackKey(_ midi: Int) -> Bool {
    let pc = ((midi % 12) + 12) % 12
    return pc == 1 || pc == 3 || pc == 6 || pc == 8 || pc == 10
}

// MARK: - 钢琴键盘布局

/// 把一段音高范围映射为白键序列和黑键位置（供键盘与瀑布流共用）
struct AIKeyboardLayout {
    let whiteMidis: [Int]
    /// (黑键音高, 位于第几号白键与下一白键的交界处，1 表示第 0 号白键右侧)
    let blackKeys: [(midi: Int, boundary: CGFloat)]

    init(low: Int, high: Int, maxWhites: Int = 18) {
        var lo = max(0, min(127, low))
        while aiIsBlackKey(lo) && lo > 0 { lo -= 1 }
        if aiIsBlackKey(lo) { lo = 0 }
        var hi = max(lo, min(127, high))
        while aiIsBlackKey(hi) && hi < 127 { hi += 1 }
        if aiIsBlackKey(hi) { hi = 127 }

        var whites: [Int] = []
        var m = lo
        while m <= hi {
            if !aiIsBlackKey(m) { whites.append(m) }
            m += 1
        }
        if whites.isEmpty { whites = [60, 62, 64, 65, 67, 69, 71, 72] }
        if whites.count > maxWhites {
            // 音域过宽时保留高音端（目标音通常集中在旋律音区）
            whites = Array(whites.suffix(maxWhites))
        }
        self.whiteMidis = whites

        var blacks: [(Int, CGFloat)] = []
        for (i, wm) in whites.enumerated() {
            let pc = ((wm % 12) + 12) % 12
            let hasBlackAfter = (pc == 0 || pc == 2 || pc == 5 || pc == 7 || pc == 9)
            if hasBlackAfter && i + 1 < whites.count && whites[i + 1] == wm + 2 && aiIsBlackKey(wm + 1) {
                blacks.append((wm + 1, CGFloat(i + 1)))
            }
        }
        self.blackKeys = blacks
    }

    func whiteWidth(for width: CGFloat) -> CGFloat {
        guard !whiteMidis.isEmpty, width > 0 else { return 0 }
        return width / CGFloat(whiteMidis.count)
    }

    /// 某音高的键中心 x（不在范围内返回 nil）
    func xCenter(forMidi midi: Int, width: CGFloat) -> CGFloat? {
        guard width > 0, !whiteMidis.isEmpty else { return nil }
        let ww = whiteWidth(for: width)
        if let i = whiteMidis.firstIndex(of: midi) { return (CGFloat(i) + 0.5) * ww }
        if let b = blackKeys.first(where: { $0.midi == midi }) { return b.boundary * ww }
        return nil
    }

    /// 不在键盘范围内的音高映射到最近的键位边界
    func clampedXCenter(forMidi midi: Int, width: CGFloat) -> CGFloat {
        guard width > 0, !whiteMidis.isEmpty else { return width / 2 }
        if let x = xCenter(forMidi: midi, width: width) { return x }
        let ww = whiteWidth(for: width)
        if midi < (whiteMidis.first ?? 60) { return 0.5 * ww }
        return (CGFloat(whiteMidis.count) - 0.5) * ww
    }

    func keyWidth(forMidi midi: Int, width: CGFloat) -> CGFloat {
        let ww = whiteWidth(for: width)
        return aiIsBlackKey(midi) ? ww * 0.6 : ww * 0.68
    }

    /// 触点 → 音高（黑键优先）
    func midi(at point: CGPoint, size: CGSize) -> Int? {
        guard size.width > 0, size.height > 0, !whiteMidis.isEmpty else { return nil }
        let ww = whiteWidth(for: size.width)
        let kh = size.height * 0.6
        let bw = ww * 0.6
        if point.y >= 0 && point.y <= kh {
            for b in blackKeys {
                let cx = b.boundary * ww
                if point.x >= cx - bw / 2 && point.x <= cx + bw / 2 { return b.midi }
            }
        }
        if point.x >= 0 && point.x < size.width && point.y >= 0 && point.y <= size.height {
            let idx = Int(point.x / ww)
            if idx >= 0 && idx < whiteMidis.count { return whiteMidis[idx] }
        }
        return nil
    }
}

// MARK: - 瀑布流视图

/// 下落音符瀑布流：按目标音高映射到底部钢琴键盘的位置
final class AIWaterfallView: UIView {
    var notes: [AIPracticeNote] = [] { didSet { setNeedsDisplay() } }
    var currentTime: Double = 0 {
        didSet { if oldValue != currentTime { setNeedsDisplay() } }
    }
    /// 音符从顶部落到判定线所需时间（秒）
    var fallDuration: Double = 2.4
    weak var keyboard: AIPianoKeyboardView?

    private var flash: (midi: Int, hit: Bool, at: CFTimeInterval)?
    private let hitLineBottomInset: CGFloat = 34

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        layer.cornerRadius = YBTheme.radiusL
        layer.cornerCurve = .continuous
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 在判定线处闪烁 ✓ / ✗
    func showFlash(midi: Int, hit: Bool) {
        flash = (midi, hit, CACurrentMediaTime())
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 10, h > 20 else { return }

        // 背景
        let bg = YBTheme.surface.resolved()
        ctx.setFillColor(bg.cgColor)
        let bgPath = UIBezierPath(roundedRect: bounds, cornerRadius: YBTheme.radiusL)
        ctx.addPath(bgPath.cgPath)
        ctx.fillPath()

        let hitLineY = h - hitLineBottomInset
        let topPad: CGFloat = 8
        let travel = max(10, hitLineY - topPad)
        let ww = keyboard?.whiteWidth ?? 30
        let midX = w / 2
        let lineCol = YBTheme.line.resolved()

        // 键位竖向参考线
        if let kb = keyboard {
            ctx.saveGState()
            ctx.setStrokeColor(lineCol.withAlphaComponent(0.45).cgColor)
            ctx.setLineWidth(1)
            let layout = kb.layout
            let kw = layout.whiteWidth(for: w)
            if kw > 2 {
                for i in 1..<max(1, layout.whiteMidis.count) {
                    let x = CGFloat(i) * kw
                    ctx.move(to: CGPoint(x: x, y: 0))
                    ctx.addLine(to: CGPoint(x: x, y: hitLineY))
                }
                ctx.strokePath()
                // 黑键列淡色带
                ctx.setFillColor(YBTheme.ink3.resolved().withAlphaComponent(0.07).cgColor)
                for b in layout.blackKeys {
                    let cx = b.boundary * kw
                    ctx.fill(CGRect(x: cx - ww * 0.3, y: 0, width: ww * 0.6, height: hitLineY))
                }
            }
            ctx.restoreGState()
        }

        // 顶部渐隐条（装饰）
        ctx.saveGState()
        let gradColors = [bg.cgColor, bg.withAlphaComponent(0).cgColor] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: gradColors, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 46), options: [])
        }
        ctx.restoreGState()

        // 判定线
        ctx.saveGState()
        let linePath = UIBezierPath()
        linePath.move(to: CGPoint(x: 12, y: hitLineY))
        linePath.addLine(to: CGPoint(x: w - 12, y: hitLineY))
        ctx.setStrokeColor(YBTheme.signal.resolved().withAlphaComponent(0.9).cgColor)
        ctx.setLineWidth(2)
        ctx.addPath(linePath.cgPath)
        ctx.strokePath()
        // 判定线两端小圆点
        ctx.setFillColor(YBTheme.signal.resolved().cgColor)
        ctx.fillEllipse(in: CGRect(x: 8, y: hitLineY - 3.5, width: 7, height: 7))
        ctx.fillEllipse(in: CGRect(x: w - 15, y: hitLineY - 3.5, width: 7, height: 7))
        ctx.restoreGState()

        // 找到当前最近的下一个待判定音符（用于高亮）
        var activeIndex: Int? = nil
        var bestDelta = Double.greatestFiniteMagnitude
        for (i, n) in notes.enumerated() where n.state == .pending {
            let d = abs(n.time - currentTime)
            if d < bestDelta { bestDelta = d; activeIndex = i }
        }

        let pendingCol = Skin.dark ? UIColor(hex: "#5AA9FF") : UIColor(hex: "#2F7FD1")
        let hitCol = YBTheme.success.resolved()
        let missCol = YBTheme.ink3.resolved()
        let judgeFont = UIFont.systemFont(ofSize: 12, weight: .bold)

        for (i, n) in notes.enumerated() {
            let dt = n.time - currentTime
            if dt > fallDuration + 0.25 { break }
            let bottomY = hitLineY - CGFloat(dt / fallDuration) * travel
            var barH = CGFloat(min(max(n.duration, 0.12), 2.0) / fallDuration) * travel
            barH = max(9, min(barH, travel * 0.5))
            let topY = bottomY - barH
            if bottomY < -20 { continue }
            if topY > h + 20 { continue }
            let cx = keyboard?.clampedXCenter(forMidi: n.targetMidi, width: w) ?? midX
            let bw = keyboard?.keyWidth(forMidi: n.targetMidi) ?? (ww * 0.64)
            let barW = max(8, bw * 0.92)
            let barRect = CGRect(x: cx - barW / 2, y: topY, width: barW, height: barH)
            let radius = min(6, barW / 2)

            var fill: UIColor
            switch n.state {
            case .pending: fill = pendingCol
            case .hit: fill = hitCol.withAlphaComponent(0.9)
            case .miss: fill = missCol.withAlphaComponent(0.4)
            }
            if n.state == .pending && currentTime >= n.time + 0.05 {
                fill = fill.withAlphaComponent(0.55)
            }

            ctx.saveGState()
            if n.state == .pending && i == activeIndex {
                ctx.setShadow(offset: .zero, blur: 8, color: pendingCol.withAlphaComponent(0.65).cgColor)
            }
            ctx.setFillColor(fill.cgColor)
            ctx.addPath(UIBezierPath(roundedRect: barRect, cornerRadius: radius).cgPath)
            ctx.fillPath()
            ctx.restoreGState()

            // 活跃目标白描边
            if n.state == .pending && i == activeIndex {
                ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.95).cgColor)
                ctx.setLineWidth(1.8)
                ctx.addPath(UIBezierPath(roundedRect: barRect.insetBy(dx: 0.9, dy: 0.9), cornerRadius: max(1, radius - 0.9)).cgPath)
                ctx.strokePath()
            }

            // 判定标记
            if n.state != .pending && barH >= 14 && barW >= 14 {
                let mark = n.state == .hit ? "✓" : "✗"
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: judgeFont,
                    .foregroundColor: UIColor.white.withAlphaComponent(n.state == .hit ? 0.95 : 0.75)
                ]
                let s = NSAttributedString(string: mark, attributes: attrs)
                let sz = s.size()
                s.draw(at: CGPoint(x: barRect.midX - sz.width / 2, y: barRect.midY - sz.height / 2))
            }
        }

        // 判定闪烁 ✓ / ✗
        if let f = flash {
            let age = CACurrentMediaTime() - f.at
            if age > 0.55 {
                flash = nil
            } else {
                let alpha = CGFloat(max(0, 1 - age / 0.55))
                let fx = keyboard?.clampedXCenter(forMidi: f.midi, width: w) ?? midX
                let fy = hitLineY - 26 - CGFloat(age) * 38 - 14
                let col = (f.hit ? YBTheme.success.resolved() : YBTheme.danger.resolved()).withAlphaComponent(alpha)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 26, weight: .heavy),
                    .foregroundColor: col
                ]
                let s = NSAttributedString(string: f.hit ? "✓" : "✗", attributes: attrs)
                let sz = s.size()
                s.draw(at: CGPoint(x: fx - sz.width / 2, y: fy - sz.height / 2))
            }
        }
    }
}

// MARK: - 钢琴键盘视图

/// 可点击的钢琴键盘：高亮当前目标音，触摸按键发声并参与判定
final class AIPianoKeyboardView: UIView {
    var onKeyDown: ((Int) -> Void)?
    private(set) var layout = AIKeyboardLayout(low: 60, high: 84)
    var highlightMidi: Int? {
        didSet { if oldValue != highlightMidi { setNeedsDisplay() } }
    }
    var pressedMidi: Int? {
        didSet { if oldValue != pressedMidi { setNeedsDisplay() } }
    }
    private var touchKey: Int? = nil

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        isMultipleTouchEnabled = false
        layer.cornerRadius = YBTheme.radiusM
        layer.cornerCurve = .continuous
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setRange(low: Int, high: Int) {
        let l = max(0, min(127, low))
        let h = max(l, min(127, high))
        let nl = AIKeyboardLayout(low: l, high: h)
        if nl.whiteMidis != layout.whiteMidis || nl.blackKeys.count != layout.blackKeys.count {
            layout = nl
            setNeedsDisplay()
        }
    }

    var whiteWidth: CGFloat { layout.whiteWidth(for: bounds.width) }

    func clampedXCenter(forMidi midi: Int, width: CGFloat) -> CGFloat {
        layout.clampedXCenter(forMidi: midi, width: width)
    }

    func xCenter(forMidi midi: Int) -> CGFloat? {
        layout.xCenter(forMidi: midi, width: bounds.width)
    }

    func keyWidth(forMidi midi: Int) -> CGFloat {
        layout.keyWidth(forMidi: midi, width: bounds.width)
    }

    func midi(at point: CGPoint) -> Int? {
        layout.midi(at: point, size: bounds.size)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 10, h > 20, !layout.whiteMidis.isEmpty else { return }
        let ww = layout.whiteWidth(for: w)
        let kh = h * 0.6
        let bw = ww * 0.6
        let dark = Skin.dark

        // 键盘底板
        let baseCol = dark ? UIColor(hex: "#0B0B0D") : UIColor(hex: "#3A3B3F")
        ctx.setFillColor(baseCol.cgColor)
        ctx.fill(bounds)

        let whiteNormal = UIColor(hex: "#FAFAFA")
        let whitePressed = UIColor(hex: "#F6C3A5")
        let whiteTarget = dark ? UIColor(hex: "#6B3A20") : UIColor(hex: "#FBDCC8")
        let whiteLine = UIColor(hex: "#B9BBC2")
        let labelCol = UIColor(hex: "#8A8D94")
        let sigCol = YBTheme.signal.resolved()

        // 白键
        for (i, wm) in layout.whiteMidis.enumerated() {
            let x = CGFloat(i) * ww
            let r = CGRect(x: x + 0.75, y: 0, width: max(1, ww - 1.5), height: h - 2)
            let isTarget = (highlightMidi == wm)
            let isPressed = (pressedMidi == wm)
            let fill: UIColor = isPressed ? whitePressed : (isTarget ? whiteTarget : whiteNormal)
            ctx.setFillColor(fill.cgColor)
            let path = UIBezierPath(roundedRect: r, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: 4, height: 4))
            ctx.addPath(path.cgPath)
            ctx.fillPath()
            if isTarget {
                ctx.setStrokeColor(sigCol.cgColor)
                ctx.setLineWidth(2.2)
                ctx.addPath(path.cgPath)
                ctx.strokePath()
            }
            // C 键标注
            if ((wm % 12) + 12) % 12 == 0 && ww >= 18 {
                let name = PitchDetector.midiName(wm)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: min(10, max(7, ww * 0.24)), weight: .medium),
                    .foregroundColor: (isTarget ? sigCol : labelCol)
                ]
                let s = NSAttributedString(string: name, attributes: attrs)
                let sz = s.size()
                s.draw(at: CGPoint(x: r.midX - sz.width / 2, y: h - sz.height - 7))
            }
            // 白键分隔线
            ctx.setStrokeColor(whiteLine.cgColor)
            ctx.setLineWidth(1)
            ctx.move(to: CGPoint(x: x, y: 0))
            ctx.addLine(to: CGPoint(x: x, y: h - 2))
            ctx.strokePath()
        }

        // 黑键
        for b in layout.blackKeys {
            let cx = b.boundary * ww
            let r = CGRect(x: cx - bw / 2, y: 0, width: bw, height: kh)
            let isTarget = (highlightMidi == b.midi)
            let isPressed = (pressedMidi == b.midi)
            let fill: UIColor = isPressed ? sigCol : (isTarget ? sigCol : UIColor(hex: "#1B1B1E"))
            ctx.setFillColor(fill.cgColor)
            let path = UIBezierPath(roundedRect: r, byRoundingCorners: [.bottomLeft, .bottomRight], cornerRadii: CGSize(width: 3, height: 3))
            ctx.addPath(path.cgPath)
            ctx.fillPath()
            if isTarget && !isPressed {
                ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.9).cgColor)
                ctx.setLineWidth(1.6)
                ctx.addPath(path.cgPath)
                ctx.strokePath()
            }
            // 黑键高光
            if !isPressed && !isTarget {
                ctx.setFillColor(UIColor.white.withAlphaComponent(0.10).cgColor)
                ctx.fill(CGRect(x: r.minX + 1.5, y: 2, width: max(1, r.width - 3), height: kh * 0.32))
            }
        }

        // 底部 2pt 底边线
        ctx.setFillColor((dark ? UIColor(hex: "#000000") : UIColor(hex: "#2E2F33")).cgColor)
        ctx.fill(CGRect(x: 0, y: h - 2, width: w, height: 2))
    }

    // MARK: 触摸
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchKey = nil
        pressedMidi = nil
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchKey = nil
        pressedMidi = nil
    }

    private func handleTouches(_ touches: Set<UITouch>) {
        guard let t = touches.first else { return }
        let p = t.location(in: self)
        let k = midi(at: p)
        guard k != touchKey else { return }
        touchKey = k
        pressedMidi = k
        if let k = k { onKeyDown?(k) }
    }
}
