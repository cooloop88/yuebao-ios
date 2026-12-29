import UIKit
import QuartzCore

/// 使用 CATiledLayer 的大画布，避免超长曲谱整页位图占用过多内存
final class ScoreCanvasView: UIView {
    override class var layerClass: AnyClass { return CATiledLayer.self }
    var renderer: ScoreRenderer?
    var zoom: CGFloat = 1
    var logicalSize: CGSize = CGSize(width: 1200, height: 800)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentScaleFactor = UIScreen.main.scale
        if let tl = layer as? CATiledLayer {
            tl.tileSize = CGSize(width: 1024, height: 1024)
            tl.levelsOfDetail = 1
            tl.levelsOfDetailBias = 0
            tl.fadeDuration = 0
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let r = renderer, zoom > 0 else { return }
        ctx.saveGState()
        ctx.scaleBy(x: zoom, y: zoom)
        let logicalDirty = CGRect(x: rect.minX / zoom, y: rect.minY / zoom, width: rect.width / zoom, height: rect.height / zoom)
        r.draw(ctx: ctx, size: logicalSize, dirtyRect: logicalDirty)
        ctx.restoreGState()
    }
}

/// 光标与选段高亮层（透明、指针穿透、不缩放）
final class CursorOverlayView: UIView {
    weak var host: ScoreView?
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        host?.drawOverlay(ctx: ctx, in: bounds)
    }
}

/// 谱面视图：滚动 + 缩放 + 点击定位 + 光标/选段高亮
final class ScoreView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    let scrollView = UIScrollView()
    let canvas = ScoreCanvasView()
    let overlay = CursorOverlayView()

    private(set) var doc: ScoreDoc?
    private var midi: MidiDoc?
    private(set) var fingerArts: [String: [ScoreArt]] = [:]
    private(set) var scene: ScoreScene?
    private(set) var renderer: ScoreRenderer?

    var opts = RenderOptions()
    var scale: CGFloat = 1
    var fitScale: CGFloat = 1
    var cursorTick: Double?
    var selection: (start: Double, end: Double)?
    /// 选择 A/B 点模式：点击回调小节起点 tick
    var pickingTick = false
    var minZoom: CGFloat = 0.7
    var maxZoom: CGFloat = 2.4

    var onSeek: ((Double) -> Void)?
    var onPickTick: ((Double) -> Void)?
    var onZoomChanged: ((CGFloat) -> Void)?
    var onNeedLine: ((Int) -> Void)?

    private var lastBounds: CGSize = .zero
    private var pinchStartZoom: CGFloat = 1
    private var pinchAnchorLogical: CGPoint = .zero
    private var pinchAnchorScreen: CGPoint = .zero
    private var didInitialLayout = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = true
        scrollView.showsHorizontalScrollIndicator = true
        scrollView.alwaysBounceVertical = true
        scrollView.alwaysBounceHorizontal = true
        scrollView.delegate = self
        scrollView.contentInsetAdjustmentBehavior = .never
        addSubview(scrollView)
        scrollView.addSubview(canvas)
        canvas.isUserInteractionEnabled = false
        addSubview(overlay)
        overlay.host = self

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        addGestureRecognizer(pinch)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastBounds {
            lastBounds = bounds.size
            let hadLayout = didInitialLayout
            scrollView.frame = bounds
            overlay.frame = bounds
            if scene != nil {
                layoutCanvas(preserveOffset: hadLayout)
                didInitialLayout = true
            }
        }
    }

    // MARK: - 配置
    func configure(doc: ScoreDoc, midi: MidiDoc?, fingerArts: [String: [ScoreArt]], options: RenderOptions) {
        self.doc = doc
        self.midi = midi
        self.fingerArts = fingerArts
        self.opts = options
        self.scale = 0
        rebuildScene()
    }

    func apply(options: RenderOptions) {
        let oldSingle = opts.singleLine
        self.opts = options
        rebuildScene(switchSingleLine: oldSingle != options.singleLine)
        if options.singleLine && oldSingle {
            // 单行模式下切换了当前行：立即重绘并让光标位置生效
            overlay.setNeedsDisplay()
        }
    }

    private func rebuildScene(switchSingleLine: Bool = true) {
        guard let doc = doc else { return }
        let newScene = ScoreScene(doc: doc, midi: midi, opts: opts)
        scene = newScene
        let r = ScoreRenderer(scene: newScene)
        r.fingerArts = fingerArts
        renderer = r
        scale = 0
        if bounds.width > 0 {
            layoutCanvas(preserveOffset: !opts.singleLine && !switchSingleLine)
            didInitialLayout = true
        }
    }

    private func layoutCanvas(preserveOffset: Bool) {
        guard let scene = scene else { return }
        let viewW = bounds.width > 0 ? bounds.width : scrollView.bounds.width
        guard viewW > 0 else { return }
        let newFit = max(0.2, viewW / max(scene.canvasWidth, 1))
        let z = max(0.3, min(opts.zoom, 3.0))
        let newScale = newFit * z
        let oldScale = scale > 0 ? scale : newScale
        let oldOffset = scrollView.contentOffset
        let ratio = newScale / max(oldScale, 0.0001)
        fitScale = newFit
        scale = newScale

        renderer?.fingerArts = fingerArts
        canvas.renderer = renderer
        canvas.zoom = scale
        canvas.logicalSize = CGSize(width: scene.canvasWidth, height: scene.canvasHeight)
        canvas.frame = CGRect(x: 0, y: 0, width: scene.canvasWidth * scale, height: scene.canvasHeight * scale)
        canvas.setNeedsDisplay()
        scrollView.contentSize = canvas.frame.size
        if opts.singleLine {
            scrollView.setContentOffset(.zero, animated: false)
        } else if preserveOffset && oldScale > 0 {
            let ox = oldOffset.x * ratio
            let oy = oldOffset.y * ratio
            let maxX = max(0, scrollView.contentSize.width - scrollView.bounds.width)
            let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
            scrollView.setContentOffset(CGPoint(x: max(0, min(ox, maxX)), y: max(0, min(oy, maxY))), animated: false)
        }
        overlay.setNeedsDisplay()
    }

    // MARK: - 缩放
    func setZoom(_ newZoom: CGFloat, anchorViewPoint: CGPoint? = nil) {
        guard let scene = scene else { return }
        let clamped = max(minZoom, min(maxZoom, newZoom))
        if abs(clamped - opts.zoom) < 0.0005 { return }
        let oldScale = scale
        let oldOffset = scrollView.contentOffset
        let anchorInView = anchorViewPoint ?? CGPoint(x: bounds.midX, y: bounds.midY)
        // 触摸点在内容逻辑坐标中的位置
        let logicalX = (oldOffset.x + anchorInView.x) / max(oldScale, 0.0001)
        let logicalY = (oldOffset.y + anchorInView.y) / max(oldScale, 0.0001)
        opts.zoom = clamped
        let newScale = fitScale * clamped
        scale = newScale
        canvas.zoom = newScale
        canvas.frame = CGRect(x: 0, y: 0, width: scene.canvasWidth * newScale, height: scene.canvasHeight * newScale)
        canvas.setNeedsDisplay()
        let content = canvas.frame.size
        scrollView.contentSize = content
        let maxX = max(0, content.width - bounds.width)
        let maxY = max(0, content.height - bounds.height)
        let nx = max(0, min(logicalX * newScale - anchorInView.x, maxX))
        let ny = max(0, min(logicalY * newScale - anchorInView.y, maxY))
        scrollView.setContentOffset(CGPoint(x: nx, y: ny), animated: false)
        overlay.setNeedsDisplay()
        onZoomChanged?(clamped)
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began:
            pinchStartZoom = opts.zoom
            let p = g.location(in: self)
            pinchAnchorScreen = p
            pinchAnchorLogical = CGPoint(x: (scrollView.contentOffset.x + p.x) / max(scale, 0.0001),
                                         y: (scrollView.contentOffset.y + p.y) / max(scale, 0.0001))
        case .changed:
            guard let scene = scene else { return }
            let target = max(minZoom, min(maxZoom, pinchStartZoom * g.scale))
            if abs(target - opts.zoom) < 0.002 { return }
            opts.zoom = target
            let newScale = fitScale * target
            scale = newScale
            canvas.zoom = newScale
            canvas.frame = CGRect(x: 0, y: 0, width: scene.canvasWidth * newScale, height: scene.canvasHeight * newScale)
            canvas.setNeedsDisplay()
            let content = canvas.frame.size
            scrollView.contentSize = content
            let maxX = max(0, content.width - bounds.width)
            let maxY = max(0, content.height - bounds.height)
            let nx = max(0, min(pinchAnchorLogical.x * newScale - pinchAnchorScreen.x, maxX))
            let ny = max(0, min(pinchAnchorLogical.y * newScale - pinchAnchorScreen.y, maxY))
            scrollView.contentOffset = CGPoint(x: nx, y: ny)
            overlay.setNeedsDisplay()
        case .ended, .cancelled, .failed:
            onZoomChanged?(opts.zoom)
        default:
            break
        }
    }

    // MARK: - 手势
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }

    @objc private func handleTap(_ g: UITapGestureRecognizer) {
        guard let scene = scene else { return }
        let p = g.location(in: scrollView)
        let logical = CGPoint(x: p.x / max(scale, 0.0001), y: p.y / max(scale, 0.0001))
        guard let m = scene.measure(atX: logical.x, y: logical.y) else { return }
        let tick = scene.startTick(forOrigMeasure: m)
        if pickingTick {
            onPickTick?(tick)
        } else {
            onSeek?(tick)
        }
    }

    // MARK: - 光标与选段
    func updateCursor(tick: Double?, follow: Bool = false) {
        cursorTick = tick
        overlay.setNeedsDisplay()
        if follow, let t = tick {
            followScroll(tick: t)
        }
    }

    func setSelection(_ sel: (start: Double, end: Double)?) {
        selection = sel
        overlay.setNeedsDisplay()
    }

    private func followScroll(tick: Double) {
        guard let scene = scene, let loc = scene.location(atTick: tick) else { return }
        if opts.singleLine {
            if loc.line != opts.currentLine {
                onNeedLine?(loc.line)
            }
            return
        }
        guard loc.line >= 0 && loc.line < scene.lines.count else { return }
        let g = scene.lines[loc.line]
        let top = (g.top - 26) * scale
        let bottom = (g.bottom + 80) * scale
        let visTop = scrollView.contentOffset.y
        let visBottom = visTop + scrollView.bounds.height
        if top < visTop + 12 || bottom > visBottom - 12 {
            let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
            let targetY = max(0, min(top - 36, maxY))
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: targetY), animated: true)
        }
    }

    /// 把逻辑坐标中的 y 范围滚到可见
    func scrollToTick(_ tick: Double) {
        guard let scene = scene, let loc = scene.location(atTick: tick) else { return }
        guard loc.line >= 0 && loc.line < scene.lines.count else { return }
        let g = scene.lines[loc.line]
        let top = (g.top - 26) * scale
        let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        let targetY = max(0, min(top - 30, maxY))
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: targetY), animated: false)
        overlay.setNeedsDisplay()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        overlay.setNeedsDisplay()
    }

    // MARK: - overlay 绘制
    func drawOverlay(ctx: CGContext, in bounds: CGRect) {
        guard let scene = scene else { return }
        let off = scrollView.contentOffset
        let ox = off.x, oy = off.y
        ctx.saveGState()
        ctx.clip(to: bounds)

        // 选段高亮
        if let sel = selection, sel.end > sel.start {
            if let a = scene.location(atTick: sel.start), let b = scene.location(atTick: sel.end) {
                let lo = min(a.line, b.line), hi = max(a.line, b.line)
                let col = opts.cursorColor.resolved()
                for li in lo...hi where li >= 0 && li < scene.lines.count && scene.visibleLineIndices.contains(li) {
                    let g = scene.lines[li]
                    let xFrom = (li == lo ? a.x : g.x) * scale - ox
                    let xTo = (li == hi ? b.x : g.right) * scale - ox
                    let yTop = (g.top - 30) * scale - oy
                    let yBottom = (g.bottom + 30) * scale - oy
                    if xTo <= xFrom { continue }
                    let rect = CGRect(x: xFrom, y: yTop, width: xTo - xFrom, height: yBottom - yTop)
                    ctx.setFillColor(col.withAlphaComponent(0.11).cgColor)
                    ctx.fill(rect)
                    ctx.setFillColor(col.withAlphaComponent(0.65).cgColor)
                    ctx.fill(CGRect(x: xFrom, y: yTop, width: xTo - xFrom, height: 2.5))
                    ctx.fill(CGRect(x: xFrom, y: yBottom - 2.5, width: xTo - xFrom, height: 2.5))
                }
            }
        }

        // 播放光标
        if opts.showCursor, let t = cursorTick, let loc = scene.location(atTick: t) {
            if loc.line >= 0 && loc.line < scene.lines.count && scene.visibleLineIndices.contains(loc.line) {
                let g = scene.lines[loc.line]
                let sx = loc.x * scale - ox
                let top = (g.top - 32) * scale - oy
                let bottom = (g.bottom + 36) * scale - oy
                let height = max(10, bottom - top)
                let col = opts.cursorColor.resolved()
                if sx > -40 && sx < bounds.width + 40 {
                    let barW: CGFloat = 30
                    let r = CGRect(x: sx - barW / 2, y: top, width: barW, height: height)
                    let path = UIBezierPath(roundedRect: r, cornerRadius: 8)
                    ctx.setFillColor(col.withAlphaComponent(0.16).cgColor)
                    ctx.addPath(path.cgPath)
                    ctx.fillPath()
                    ctx.setFillColor(col.withAlphaComponent(0.92).cgColor)
                    ctx.fill(CGRect(x: sx - 1.6, y: top + 2, width: 3.2, height: height - 4))
                }
            }
        }
        ctx.restoreGState()
    }

    /// 需要重绘 overlay（setNeedsDisplay 是 UIView 的方法，由外部调用 overlay 的也可以）
    func refreshOverlay() {
        overlay.setNeedsDisplay()
    }
}
