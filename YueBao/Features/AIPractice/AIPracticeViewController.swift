import UIKit
import AVFoundation
import QuartzCore

/// AI 陪练：进阶挑战（跟奏）/ 全曲测评 / 基础练习（分段）
///
/// 使用 ScoreAudioEngine 作为时间线（静音自动旋律，仅保留伴奏/节拍器），
/// 麦克风音高检测（PitchDetector）与屏幕钢琴键盘共同参与判定。
final class AIPracticeViewController: UIViewController {

    private let bundle: ScoreBundle
    private let engine: ScoreAudioEngine
    private let detector = PitchDetector()

    // MARK: - 数据

    private var allNotes: [AIPracticeNote] = []
    private var segments: [AIPracticeSegment] = []
    private var mode: AIPracticeMode = .follow
    private var currentSegment: Int = 0
    private var sessionNotes: [AIPracticeNote] = []
    private var segStart: Double = 0
    private var finishAt: Double = 0
    /// 基础练习已通过段的结果（按段索引保存，重练同一段会覆盖）
    private var passedResults: [Int: (hits: Int, misses: Int, score: Int, maxCombo: Int)] = [:]

    // MARK: - 运行状态

    private enum Phase { case ready, running, paused, finished }
    private var phase: Phase = .ready {
        didSet { if isViewLoaded { refreshControls() } }
    }
    private var timer: Timer?
    private var started = false
    private var micStatusText = "麦克风未开启"
    private var micDeniedToastShown = false
    private var cleaned = false

    private var hitCount: Int = 0
    private var missCount: Int = 0
    private var score: Int = 0
    private var combo: Int = 0
    private var maxCombo: Int = 0

    private let judgeWindow: Double = 0.22
    private let pitchTolerance: Double = 0.6

    // MARK: - 引擎现场保存

    private var savedOnFinished: (() -> Void)?
    private var savedOnLoopJump: (() -> Void)?
    private var savedLoop: (start: Double, end: Double)?
    private var savedRate: Double = 1.0
    private var engineSaved = false

    // MARK: - 视图

    private let modeBar = YBChipBar()
    private let modeExplainLabel = YBLabel("", size: 12, color: YBTheme.ink2, lines: 2)
    private let segmentBar = UIStackView()
    private let prevSegmentButton = YBButton(icon: "chevron.left", title: nil, tint: YBTheme.ink, bg: YBTheme.surface, fontSize: 12, height: 32)
    private let nextSegmentButton = YBButton(icon: "chevron.right", title: nil, tint: YBTheme.ink, bg: YBTheme.surface, fontSize: 12, height: 32)
    private let segmentLabel = YBLabel("", size: 12, weight: .medium, color: YBTheme.ink2, lines: 1, align: .center)
    private var segmentBarHeight: NSLayoutConstraint!
    private var explainHeight: NSLayoutConstraint!
    private var keyboardHeight: NSLayoutConstraint!

    private let hudCard = YBCard(YBTheme.surface, radius: YBTheme.radiusM)
    private let accLabel = YBLabel("准确率 --", size: 12, weight: .medium, color: YBTheme.ink2, lines: 1, align: .left)
    private let comboLabel = YBLabel("连击 0", size: 12, weight: .medium, color: YBTheme.ink2, lines: 1, align: .center)
    private let scoreLabel = YBLabel("得分 0", size: 12, weight: .medium, color: YBTheme.ink2, lines: 1, align: .center)
    private let timeLabel = YBLabel("00:00 / 00:00", size: 12, weight: .medium, color: YBTheme.ink2, lines: 1, align: .right)

    private let waterfall = AIWaterfallView()
    private let keyboard = AIPianoKeyboardView()

    private let restartButton = YBButton(icon: "arrow.counterclockwise", title: nil, tint: YBTheme.ink, bg: YBTheme.surface, fontSize: 14, height: 44)
    private let mainButton = YBButton(title: "开始挑战", bg: YBTheme.signal, fg: YBTheme.onSignal, fontSize: 15, height: 44, corner: YBTheme.radiusM)

    // 结果浮层
    private let resultMask = UIControl()
    private let resultCard = YBCard(YBTheme.surface, radius: YBTheme.radiusL)
    private let resultTitleLabel = YBLabel("", size: 20, weight: .bold, color: YBTheme.ink, lines: 1, align: .center)
    private let resultSubLabel = YBLabel("", size: 12, color: YBTheme.ink2, lines: 2, align: .center)
    private let resultImageView = UIImageView()
    private var resultImageHeight: NSLayoutConstraint!
    private let resultStatsLabel = YBLabel("", size: 14, weight: .medium, color: YBTheme.ink, lines: 0, align: .center)
    private let resultPrimaryButton = YBButton(title: "再来一次", bg: YBTheme.signal, fg: YBTheme.onSignal, fontSize: 15, height: 44)
    private let resultSecondaryButton = YBButton(title: "返回", bg: YBTheme.ground, fg: YBTheme.ink, fontSize: 15, height: 44)
    private var resultPrimaryAction: (() -> Void)?
    private var resultSecondaryAction: (() -> Void)?

    // MARK: - 初始化

    init(bundle: ScoreBundle, engine: ScoreAudioEngine) {
        self.bundle = bundle
        self.engine = engine
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        timer?.invalidate()
        detector.onPitch = nil
        detector.stop()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("AI 陪练")
        setupNavItems()
        buildUI()
        bindViews()
        NotificationCenter.default.addObserver(self, selector: #selector(onThemeChanged), name: .ybThemeChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onAudioInterrupted), name: .ybAudioInterrupted, object: nil)

        buildAllNotes()
        buildSegments()
        modeBar.setItems(AIPracticeMode.allCases.map { $0.title }, selected: mode.rawValue)
        prepareCurrentSegment()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        ybSetupNav("AI 陪练")
        adoptEngine()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            teardown()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let h = view.bounds.height - view.safeAreaInsets.top - view.safeAreaInsets.bottom
        // 横屏（屏幕矮）压缩键盘并隐藏说明行，保证瀑布流有足够高度
        let kh: CGFloat = h < 340 ? 72 : (h < 430 ? 84 : (h < 560 ? 112 : 132))
        if abs(keyboardHeight.constant - kh) > 0.5 { keyboardHeight.constant = kh }
        let eh: CGFloat = h < 430 ? 0 : (h < 560 ? 18 : (h < 640 ? 34 : 38))
        if abs(explainHeight.constant - eh) > 0.5 {
            explainHeight.constant = eh
            modeExplainLabel.isHidden = eh == 0
        }
        if !resultImageView.isHidden {
            let ih: CGFloat = h < 430 ? 56 : 88
            if abs(resultImageHeight.constant - ih) > 0.5 { resultImageHeight.constant = ih }
        }
    }

    private func setupNavItems() {
        navigationItem.hidesBackButton = true
        let back = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(backTapped))
        back.accessibilityLabel = "返回"
        navigationItem.leftBarButtonItem = back
    }

    // MARK: - 界面搭建

    private func buildUI() {
        let safe = view.safeAreaLayoutGuide

        // 模式选择
        modeBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(modeBar)
        modeExplainLabel.adjustsFontSizeToFitWidth = true
        modeExplainLabel.minimumScaleFactor = 0.78
        view.addSubview(modeExplainLabel)

        // 分段切换条（仅基础练习显示）
        segmentBar.translatesAutoresizingMaskIntoConstraints = false
        segmentBar.axis = .horizontal
        segmentBar.spacing = 8
        segmentBar.alignment = .center
        prevSegmentButton.accessibilityLabel = "上一段"
        nextSegmentButton.accessibilityLabel = "下一段"
        segmentLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        segmentBar.addArrangedSubview(prevSegmentButton)
        segmentBar.addArrangedSubview(segmentLabel)
        segmentBar.addArrangedSubview(nextSegmentButton)
        view.addSubview(segmentBar)
        prevSegmentButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        nextSegmentButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        segmentBarHeight = segmentBar.heightAnchor.constraint(equalToConstant: 0)
        segmentBarHeight.isActive = true

        // HUD
        view.addSubview(hudCard)
        let hud = YBHStack([accLabel, comboLabel, scoreLabel, timeLabel], spacing: 6, distribution: .fillEqually)
        hudCard.addSubview(hud)

        // 瀑布流 + 键盘
        waterfall.keyboard = keyboard
        view.addSubview(waterfall)
        view.addSubview(keyboard)

        // 底部控制
        restartButton.accessibilityLabel = "重新开始"
        view.addSubview(restartButton)
        view.addSubview(mainButton)

        explainHeight = modeExplainLabel.heightAnchor.constraint(equalToConstant: 34)
        keyboardHeight = keyboard.heightAnchor.constraint(equalToConstant: 132)

        NSLayoutConstraint.activate([
            modeBar.topAnchor.constraint(equalTo: safe.topAnchor, constant: 2),
            modeBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            modeBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            modeBar.heightAnchor.constraint(equalToConstant: 40),

            modeExplainLabel.topAnchor.constraint(equalTo: modeBar.bottomAnchor, constant: 2),
            modeExplainLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            modeExplainLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            explainHeight,

            segmentBar.topAnchor.constraint(equalTo: modeExplainLabel.bottomAnchor, constant: 2),
            segmentBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmentBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            segmentBarHeight,

            hudCard.topAnchor.constraint(equalTo: segmentBar.bottomAnchor, constant: 6),
            hudCard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            hudCard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            hudCard.heightAnchor.constraint(equalToConstant: 34),
            hud.leadingAnchor.constraint(equalTo: hudCard.leadingAnchor, constant: 10),
            hud.trailingAnchor.constraint(equalTo: hudCard.trailingAnchor, constant: -10),
            hud.centerYAnchor.constraint(equalTo: hudCard.centerYAnchor),

            waterfall.topAnchor.constraint(equalTo: hudCard.bottomAnchor, constant: 8),
            waterfall.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            waterfall.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            waterfall.bottomAnchor.constraint(equalTo: keyboard.topAnchor, constant: -8),

            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            keyboardHeight,
            keyboard.bottomAnchor.constraint(equalTo: mainButton.topAnchor, constant: -10),

            restartButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            restartButton.widthAnchor.constraint(equalToConstant: 52),
            restartButton.heightAnchor.constraint(equalToConstant: 44),
            restartButton.centerYAnchor.constraint(equalTo: mainButton.centerYAnchor),

            mainButton.leadingAnchor.constraint(equalTo: restartButton.trailingAnchor, constant: 10),
            mainButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            mainButton.heightAnchor.constraint(equalToConstant: 44),
            mainButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8)
        ])

        buildResultOverlay()
    }

    private func buildResultOverlay() {
        resultMask.translatesAutoresizingMaskIntoConstraints = false
        resultMask.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        resultMask.isHidden = true
        view.addSubview(resultMask)

        resultCard.isHidden = true
        view.addSubview(resultCard)

        resultImageView.translatesAutoresizingMaskIntoConstraints = false
        resultImageView.contentMode = .scaleAspectFit
        resultImageView.isHidden = true
        resultStatsLabel.numberOfLines = 0

        let buttons = UIStackView(arrangedSubviews: [resultSecondaryButton, resultPrimaryButton])
        buttons.translatesAutoresizingMaskIntoConstraints = false
        buttons.axis = .horizontal
        buttons.spacing = 10
        buttons.distribution = .fillEqually

        let content = YBVStack([resultTitleLabel, resultSubLabel, resultImageView, resultStatsLabel, buttons], spacing: 8)
        content.setCustomSpacing(4, after: resultTitleLabel)
        resultCard.addSubview(content)

        resultImageHeight = resultImageView.heightAnchor.constraint(equalToConstant: 88)

        NSLayoutConstraint.activate([
            resultMask.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            resultMask.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            resultMask.topAnchor.constraint(equalTo: view.topAnchor),
            resultMask.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            resultCard.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            resultCard.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            resultCard.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            resultCard.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            resultCard.widthAnchor.constraint(lessThanOrEqualToConstant: 440),
            resultCard.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            resultCard.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),

            resultImageHeight,

            content.leadingAnchor.constraint(equalTo: resultCard.leadingAnchor, constant: 18),
            content.trailingAnchor.constraint(equalTo: resultCard.trailingAnchor, constant: -18),
            content.topAnchor.constraint(equalTo: resultCard.topAnchor, constant: 16),
            content.bottomAnchor.constraint(equalTo: resultCard.bottomAnchor, constant: -16)
        ])
    }

    private func bindViews() {
        modeBar.onSelect = { [weak self] i in
            self?.selectMode(AIPracticeMode(rawValue: i) ?? .follow)
        }
        prevSegmentButton.onTap = { [weak self] in self?.stepSegment(-1) }
        nextSegmentButton.onTap = { [weak self] in self?.stepSegment(1) }
        mainButton.onTap = { [weak self] in self?.mainTapped() }
        restartButton.onTap = { [weak self] in self?.restartTapped() }
        resultPrimaryButton.onTap = { [weak self] in self?.resultPrimaryAction?() }
        resultSecondaryButton.onTap = { [weak self] in self?.resultSecondaryAction?() }
        keyboard.onKeyDown = { [weak self] key in self?.keyTapped(key) }
    }

    // MARK: - 引擎接管

    /// 进入页面时临时接管引擎：静音旋律、清除循环、固定原速，仅保留伴奏/节拍器
    private func adoptEngine() {
        guard !engineSaved else { return }
        engineSaved = true
        savedOnFinished = engine.onFinished
        savedOnLoopJump = engine.onLoopJump
        savedLoop = engine.loopRange
        savedRate = engine.rate
        engine.onFinished = { [weak self] in self?.finishSession() }
        engine.onLoopJump = nil
        engine.setLoop(start: nil, end: nil)
        engine.setRate(1.0)
        engine.melodyMuted = true
        AudioSessionManager.setRecordCategory()
        engine.ensureRunning()
    }

    private func teardown() {
        guard !cleaned else { return }
        cleaned = true
        stopTimer()
        detector.onPitch = nil
        detector.stop()
        if engineSaved {
            engine.onFinished = savedOnFinished
            engine.onLoopJump = savedOnLoopJump
            engine.stop()
            engine.stopAllNotes()
            engine.melodyMuted = false
            engine.setRate(savedRate)
            engine.setLoop(start: savedLoop?.start, end: savedLoop?.end)
            AudioSessionManager.setPlaybackCategory()
            engine.ensureRunning()
        }
    }

    // MARK: - 数据构建

    /// 取右手（旋律）轨；同一 tick 多个音只保留最高音
    private func buildAllNotes() {
        let midi = bundle.midi
        let melodyTrack = midi.rightHandTrack
        var picked = midi.notes.filter { $0.track == melodyTrack }
        if picked.isEmpty { picked = midi.notes }
        var byTick: [Int: PlaybackNote] = [:]
        for n in picked {
            if let cur = byTick[n.tick] {
                if n.midi > cur.midi { byTick[n.tick] = n }
            } else {
                byTick[n.tick] = n
            }
        }
        let trans = engine.transposeSemi + engine.audioOctave * 12
        var out: [AIPracticeNote] = []
        for n in byTick.values {
            var t = n.startSec
            if !(t > 0) && n.tick > 0 { t = midi.tempoMap.seconds(atTick: Double(n.tick)) }
            var dur = n.endSec - n.startSec
            if !(dur > 0.05) || !dur.isFinite { dur = 0.3 }
            if dur > 2.5 { dur = 2.5 }
            let target = max(0, min(127, n.midi + trans))
            out.append(AIPracticeNote(time: max(0, t), midi: n.midi, targetMidi: target, duration: dur))
        }
        out.sort { $0.time < $1.time }
        allNotes = out
    }

    /// 分段：优先 phrase.json 的乐句；否则每 8 小节一段；再否则整曲一段
    private func buildSegments() {
        let midi = bundle.midi
        let tempo = midi.tempoMap
        let totalTicks = max(midi.totalTicks, 1)
        let barTicks = max(1, midi.beats * 480 * 4 / max(1, midi.beatsUnit))
        var list: [AIPracticeSegment] = []

        if !bundle.phrases.isEmpty {
            for (i, p) in bundle.phrases.enumerated() {
                let sM = max(0, p.startMeasure - 1)
                let eM = max(sM, p.endMeasure - 1)
                let startTick: Int
                if let r = midi.timelineByOrigMeasure[sM] { startTick = r.start } else { startTick = sM * barTicks }
                var endTick: Int
                if let r = midi.timelineByOrigMeasure[eM + 1] { endTick = r.start }
                else if let r = midi.timelineByOrigMeasure[eM] { endTick = r.end }
                else { endTick = (eM + 1) * barTicks }
                if endTick <= startTick { endTick = startTick + barTicks }
                let nm = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
                let title = "\(nm.isEmpty ? "乐句 \(i + 1)" : nm)（第 \(p.startMeasure)–\(p.endMeasure) 小节）"
                list.append(AIPracticeSegment(title: title,
                                              startTime: tempo.seconds(atTick: Double(startTick)),
                                              endTime: tempo.seconds(atTick: Double(endTick))))
            }
        }
        if list.isEmpty {
            let totalMeasures = bundle.doc.parts.first?.count ?? 0
            if totalMeasures > 0 {
                let step = 8
                var m = 0
                while m < totalMeasures {
                    let m2 = min(totalMeasures, m + step)
                    let st: Int = midi.timelineByOrigMeasure[m]?.start ?? (m * barTicks)
                    let et: Int
                    if let r = midi.timelineByOrigMeasure[m2] { et = r.start }
                    else if let r = midi.timelineByOrigMeasure[m2 - 1] { et = r.end }
                    else { et = m2 * barTicks }
                    let endTick = min(totalTicks, max(et, st + 1))
                    list.append(AIPracticeSegment(title: "第 \(m + 1)–\(m2) 小节",
                                                  startTime: tempo.seconds(atTick: Double(st)),
                                                  endTime: tempo.seconds(atTick: Double(endTick))))
                    m += step
                }
            }
        }
        if list.isEmpty {
            let endSec = max(0.5, min(engine.duration - 0.05, tempo.seconds(atTick: Double(totalTicks))))
            list = [AIPracticeSegment(title: "全曲", startTime: 0, endTime: endSec)]
        }
        list.sort { $0.startTime < $1.startTime }
        // 过滤没有旋律音符的空段
        let nonEmpty = list.filter { seg in
            allNotes.contains { $0.time >= seg.startTime - 0.02 && $0.time < seg.endTime - 0.02 }
        }
        if nonEmpty.isEmpty {
            let endSec = max(0.5, min(engine.duration - 0.05, (allNotes.last?.time ?? 0) + 1.2))
            segments = [AIPracticeSegment(title: "全曲", startTime: 0, endTime: endSec)]
        } else {
            segments = nonEmpty
        }
    }

    // MARK: - 准备与界面状态

    private func refreshExplain() {
        let t = "\(mode.shortExplain) · \(micStatusText)"
        if modeExplainLabel.text != t { modeExplainLabel.text = t }
    }

    private func refreshHUD() {
        let judged = hitCount + missCount
        if judged > 0 {
            let ratio = Double(hitCount) / Double(judged)
            accLabel.text = "准确率 \(Int((ratio * 100).rounded()))%"
            accLabel.textColor = ratio >= 0.75 ? YBTheme.success : YBTheme.ink2
        } else {
            accLabel.text = "准确率 --"
            accLabel.textColor = YBTheme.ink2
        }
        comboLabel.text = "连击 \(combo)"
        comboLabel.textColor = combo >= 10 ? YBTheme.signal : YBTheme.ink2
        scoreLabel.text = "得分 \(score)"
        let cur: Double = phase == .ready ? segStart : min(engine.duration, engine.currentTime)
        let total: Double = mode == .stuck ? max(cur, finishAt) : max(0.5, engine.duration)
        timeLabel.text = "\(YBTimeString(cur)) / \(YBTimeString(total))"
    }

    private func refreshSegmentLabel() {
        guard mode == .stuck, currentSegment >= 0, currentSegment < segments.count else {
            segmentLabel.text = ""
            return
        }
        segmentLabel.text = "第 \(currentSegment + 1)/\(segments.count) 段 · \(segments[currentSegment].title)"
    }

    private func refreshControls() {
        switch phase {
        case .ready: mainButton.setTitle(mode.startTitle, for: .normal)
        case .running: mainButton.setTitle("暂停", for: .normal)
        case .paused: mainButton.setTitle("继续", for: .normal)
        case .finished: mainButton.setTitle("再来一次", for: .normal)
        }
        let isStuck = mode == .stuck
        let canSwitch = isStuck && (phase == .ready || phase == .paused)
        segmentBar.isHidden = !isStuck
        if segmentBarHeight != nil { segmentBarHeight.constant = isStuck ? 34 : 0 }
        segmentBar.alpha = canSwitch ? 1 : 0.55
        prevSegmentButton.isEnabled = canSwitch && currentSegment > 0
        nextSegmentButton.isEnabled = canSwitch && currentSegment + 1 < max(1, segments.count)
        prevSegmentButton.alpha = prevSegmentButton.isEnabled ? 1 : 0.3
        nextSegmentButton.alpha = nextSegmentButton.isEnabled ? 1 : 0.3
        refreshSegmentLabel()
    }

    private func applyKeyboardRange() {
        let src = sessionNotes.isEmpty ? allNotes : sessionNotes
        guard let lo = src.map({ $0.targetMidi }).min(), let hi = src.map({ $0.targetMidi }).max() else {
            keyboard.setRange(low: 48, high: 84)
            return
        }
        var low = lo - 2
        var high = hi + 2
        if high - low < 12 {
            let mid = (lo + hi) / 2
            low = max(0, min(low, mid - 6))
            high = min(127, max(high, low + 12))
            low = max(0, min(low, high - 12))
        }
        keyboard.setRange(low: low, high: high)
    }

    /// 重置当前模式/当前段为准备状态（不开始播放）
    private func prepareCurrentSegment() {
        stopTimer()
        closeResult()
        if !engine.isPrepared { engine.prepare() }
        hitCount = 0
        missCount = 0
        score = 0
        combo = 0
        maxCombo = 0

        if mode == .stuck {
            if currentSegment < 0 { currentSegment = 0 }
            if currentSegment >= segments.count { currentSegment = max(0, segments.count - 1) }
        } else {
            currentSegment = 0
        }

        if mode == .stuck, currentSegment >= 0, currentSegment < segments.count {
            let seg = segments[currentSegment]
            segStart = seg.startTime
            var notes = allNotes.filter { $0.time >= seg.startTime - 0.02 && $0.time < seg.endTime - 0.02 }
            if notes.isEmpty {
                if let n = allNotes.first(where: { $0.time >= seg.startTime - 0.02 }) {
                    notes = [n]
                } else if let n = allNotes.last {
                    notes = [n]
                }
            }
            for n in notes { n.state = .pending; n.judgedAt = -1 }
            sessionNotes = notes
            let last = notes.last?.time ?? seg.startTime
            finishAt = min(engine.duration - 0.03, max(seg.startTime + 0.6, last + 0.9))
        } else {
            segStart = 0
            for n in allNotes { n.state = .pending; n.judgedAt = -1 }
            sessionNotes = allNotes
            finishAt = max(0.5, engine.duration - 0.03)
        }

        started = false
        waterfall.notes = []
        waterfall.currentTime = segStart
        waterfall.setNeedsDisplay()
        keyboard.pressedMidi = nil
        keyboard.highlightMidi = sessionNotes.first?.targetMidi
        applyKeyboardRange()
        phase = .ready
        refreshHUD()
        refreshControls()
        refreshExplain()
    }

    // MARK: - 模式与分段切换

    private func selectMode(_ m: AIPracticeMode) {
        guard m != mode else {
            modeBar.select(m.rawValue)
            return
        }
        engine.stop()
        engine.stopAllNotes()
        stopTimer()
        mode = m
        currentSegment = 0
        passedResults.removeAll()
        prepareCurrentSegment()
    }

    private func stepSegment(_ delta: Int) {
        guard mode == .stuck, !segments.isEmpty, phase == .ready || phase == .paused else { return }
        let idx = currentSegment + delta
        guard idx >= 0, idx < segments.count else { return }
        engine.stop()
        engine.stopAllNotes()
        stopTimer()
        currentSegment = idx
        prepareCurrentSegment()
    }

    // MARK: - 开始 / 暂停 / 继续 / 重来

    @objc private func backTapped() {
        if phase == .running || phase == .paused || (phase == .ready && started) {
            ybConfirm("结束练习", mode.exitConfirm, okTitle: "结束", destructive: true) { [weak self] in
                self?.leave()
            }
        } else if phase == .finished {
            ybConfirm("结束练习", mode.exitConfirm, okTitle: "结束", destructive: true) { [weak self] in
                self?.leave()
            }
        } else {
            leave()
        }
    }

    private func leave() {
        navigationController?.popViewController(animated: true)
    }

    private func mainTapped() {
        switch phase {
        case .ready:
            startCurrentSegment()
        case .running:
            pauseSession()
        case .paused:
            resumeSession()
        case .finished:
            closeResult()
            startCurrentSegment()
        }
    }

    private func startCurrentSegment() {
        guard !sessionNotes.isEmpty else {
            YBToast("当前曲谱没有可练习的旋律音符", in: view)
            return
        }
        closeResult()
        if mode == .stuck { passedResults.removeValue(forKey: currentSegment) }
        for n in sessionNotes { n.state = .pending; n.judgedAt = -1 }
        hitCount = 0
        missCount = 0
        score = 0
        combo = 0
        maxCombo = 0
        started = true

        engine.stop()
        engine.stopAllNotes()
        engine.melodyMuted = true
        engine.setLoop(start: nil, end: nil)
        engine.setRate(1.0)
        waterfall.notes = sessionNotes
        waterfall.currentTime = segStart
        waterfall.setNeedsDisplay()
        keyboard.pressedMidi = nil
        keyboard.highlightMidi = sessionNotes.first?.targetMidi

        AudioSessionManager.setRecordCategory()
        engine.ensureRunning()
        engine.play(from: segStart)
        startMicrophoneIfNeeded()
        startTimer()
        phase = .running
        refreshHUD()
    }

    private func pauseSession() {
        guard phase == .running else { return }
        engine.pause()
        engine.stopAllNotes()
        stopTimer()
        phase = .paused
        refreshHUD()
    }

    private func resumeSession() {
        guard phase == .paused else { return }
        AudioSessionManager.setRecordCategory()
        engine.ensureRunning()
        engine.play()
        startMicrophoneIfNeeded()
        startTimer()
        phase = .running
        refreshHUD()
    }

    private func restartTapped() {
        guard !sessionNotes.isEmpty else { return }
        engine.stop()
        engine.stopAllNotes()
        stopTimer()
        closeResult()
        if mode == .stuck { passedResults.removeValue(forKey: currentSegment) }
        for n in sessionNotes { n.state = .pending; n.judgedAt = -1 }
        hitCount = 0
        missCount = 0
        score = 0
        combo = 0
        maxCombo = 0
        waterfall.notes = sessionNotes
        waterfall.currentTime = segStart
        phase = .ready
        startCurrentSegment()
    }

    // MARK: - 计时与判定

    private func startTimer() {
        stopTimer()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard phase == .running else { return }
        let now = engine.currentTime
        var missAdded = false
        for n in sessionNotes {
            if n.state != .pending { continue }
            if n.time > now + judgeWindow { break }
            if now > n.time + judgeWindow {
                n.state = .miss
                n.judgedAt = now
                missCount += 1
                combo = 0
                missAdded = true
            }
        }
        waterfall.currentTime = now
        if missAdded { waterfall.setNeedsDisplay() }
        let nextTarget = sessionNotes.first(where: { $0.state == .pending })?.targetMidi
        if keyboard.highlightMidi != nextTarget { keyboard.highlightMidi = nextTarget }
        if now >= finishAt - 0.015 || (!engine.isPlaying && started) {
            finishSession()
            return
        }
        refreshHUD()
    }

    /// 键盘按下：发声 + 判定（目标音高为实际音高，键盘与瀑布流同一坐标系）
    private func keyTapped(_ keyMidi: Int) {
        let raw = keyMidi - engine.transposeSemi - engine.audioOctave * 12
        engine.playNote(midiNote: max(0, min(127, raw)), track: bundle.midi.rightHandTrack, velocity: 104, duration: 0.55)
        if phase == .running {
            judgeInput(targetMidi: keyMidi)
        }
    }

    private func judgeInput(targetMidi: Int) {
        guard phase == .running else { return }
        let now = engine.currentTime
        var best: AIPracticeNote?
        var bestDelta = Double.greatestFiniteMagnitude
        for n in sessionNotes {
            if n.state != .pending { continue }
            if n.time > now + judgeWindow { break }
            if now - n.time > judgeWindow { continue }
            guard n.targetMidi == targetMidi else { continue }
            let d = abs(n.time - now)
            if d < bestDelta {
                bestDelta = d
                best = n
            }
        }
        guard let note = best else { return }
        note.state = .hit
        note.judgedAt = now
        hitCount += 1
        combo += 1
        if combo > maxCombo { maxCombo = combo }
        score += 100 + min(combo - 1, 20) * 5
        waterfall.showFlash(midi: note.targetMidi, hit: true)
        let nextTarget = sessionNotes.first(where: { $0.state == .pending })?.targetMidi
        if keyboard.highlightMidi != nextTarget { keyboard.highlightMidi = nextTarget }
        refreshHUD()
    }

    // MARK: - 麦克风与音高检测

    private func startMicrophoneIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .granted:
            startDetector()
        case .denied:
            micStatusText = "未获得麦克风权限，可用下方键盘点击练习"
            refreshExplain()
            if !micDeniedToastShown {
                micDeniedToastShown = true
                YBToast("未获得麦克风权限，可用下方钢琴键盘点击练习", in: view, duration: 2.4)
            }
        case .undetermined:
            micStatusText = "正在请求麦克风权限…"
            refreshExplain()
            session.requestRecordPermission { [weak self] ok in
                DispatchQueue.main.async {
                    guard let self = self, !self.cleaned else { return }
                    if ok {
                        self.micStatusText = "麦克风已开启"
                        self.startDetector()
                    } else {
                        self.micStatusText = "未获得麦克风权限，可用下方键盘点击练习"
                        if !self.micDeniedToastShown {
                            self.micDeniedToastShown = true
                            YBToast("未获得麦克风权限，可用下方钢琴键盘点击练习", in: self.view, duration: 2.4)
                        }
                    }
                    self.refreshExplain()
                }
            }
        @unknown default:
            micStatusText = "麦克风不可用，可用下方键盘点击练习"
            refreshExplain()
        }
    }

    private func startDetector() {
        guard !detector.isRunning else {
            micStatusText = "麦克风已开启"
            refreshExplain()
            return
        }
        detector.onPitch = { [weak self] freq, rms in
            guard let self = self, self.phase == .running else { return }
            guard let f = freq, f > 0, f.isFinite, rms > 0.005 else { return }
            let midiFloat = PitchDetector.frequencyToMidi(f)
            let nearest = Int(midiFloat.rounded())
            // 偏离半音过大视为非目标音（可能是噪音或滑音过程）
            guard abs(midiFloat - Double(nearest)) <= self.pitchTolerance else { return }
            self.judgeInput(targetMidi: max(0, min(127, nearest)))
        }
        micStatusText = "麦克风已开启，跟随演奏"
        AudioSessionManager.setRecordCategory()
        let ok = detector.start()
        engine.ensureRunning()
        if !ok {
            micStatusText = "无法启动麦克风，可用下方键盘点击练习"
            if !micDeniedToastShown {
                micDeniedToastShown = true
                YBToast("无法启动麦克风，可用下方钢琴键盘点击练习", in: view, duration: 2.4)
            }
        }
        refreshExplain()
    }

    /// 暂停/退出时释放麦克风（避免占用录音并省电）
    private func stopDetector() {
        detector.onPitch = nil
        detector.stop()
    }

    // MARK: - 主题 / 音频中断

    @objc private func onThemeChanged() {
        view.backgroundColor = YBTheme.ground
        view.setNeedsLayout()
        waterfall.setNeedsDisplay()
        keyboard.setNeedsDisplay()
        refreshHUD()
        refreshExplain()
        refreshControls()
    }

    @objc private func onAudioInterrupted() {
        guard phase == .running else { return }
        engine.pause()
        engine.stopAllNotes()
        stopTimer()
        phase = .paused
        refreshHUD()
        YBToast("音频被中断，已暂停；点击「继续」恢复练习", in: view, duration: 2.2)
    }

    // MARK: - 结束与结果

    private func finishSession() {
        guard phase == .running || phase == .paused else { return }
        stopTimer()
        engine.stopAllNotes()
        engine.pause()
        for n in sessionNotes where n.state == .pending {
            n.state = .miss
            n.judgedAt = engine.currentTime
            missCount += 1
            combo = 0
        }
        phase = .finished
        stopDetector()
        keyboard.pressedMidi = nil
        keyboard.highlightMidi = nil
        waterfall.currentTime = min(engine.duration, engine.currentTime)
        waterfall.setNeedsDisplay()
        refreshHUD()
        let judged = hitCount + missCount
        let acc = judged > 0 ? Double(hitCount) / Double(judged) : 0
        if mode == .stuck {
            finishStuckSegment(accuracy: acc)
        } else {
            showFullResult(accuracy: acc)
        }
    }

    private func ratingImage(for acc: Double) -> UIImage? {
        let name: String
        if acc >= 0.95 { name = "star3" }
        else if acc >= 0.85 { name = "star2" }
        else if acc >= 0.70 { name = "star1" }
        else if acc >= 0.50 { name = "messyavg" }
        else { name = "messybad" }
        return UIImage(named: name)
    }

    private func ratingText(for acc: Double) -> String {
        if acc >= 0.95 { return "太棒了，近乎完美！" }
        if acc >= 0.85 { return "表现优秀，继续保持！" }
        if acc >= 0.70 { return "已经不错，再多练几遍会更好。" }
        if acc >= 0.50 { return "还有提升空间，加油练习。" }
        return "别灰心，放慢速度逐句练习吧。"
    }

    private func showResult(title: String, subtitle: String, image: UIImage?, stats: String,
                            primaryTitle: String, onPrimary: @escaping () -> Void,
                            secondaryTitle: String = "返回", onSecondary: (() -> Void)? = nil) {
        resultTitleLabel.text = title
        resultSubLabel.text = subtitle
        if let img = image {
            resultImageView.image = img
            resultImageView.isHidden = false
            let h = view.bounds.height - view.safeAreaInsets.top - view.safeAreaInsets.bottom
            resultImageHeight.constant = h < 430 ? 56 : 88
        } else {
            resultImageView.image = nil
            resultImageView.isHidden = true
            resultImageHeight.constant = 0
        }
        resultStatsLabel.text = stats
        resultPrimaryButton.setTitle(primaryTitle, for: .normal)
        resultSecondaryButton.setTitle(secondaryTitle, for: .normal)
        resultPrimaryAction = onPrimary
        resultSecondaryAction = onSecondary ?? { [weak self] in self?.leave() }
        resultMask.isHidden = false
        resultCard.isHidden = false
        resultCard.alpha = 0
        view.bringSubviewToFront(resultMask)
        view.bringSubviewToFront(resultCard)
        UIView.animate(withDuration: 0.18) { self.resultCard.alpha = 1 }
    }

    private func closeResult() {
        resultMask.isHidden = true
        resultCard.isHidden = true
        resultPrimaryAction = nil
        resultSecondaryAction = nil
    }

    private func showFullResult(accuracy acc: Double) {
        let judged = hitCount + missCount
        let pct = Int((acc * 100).rounded())
        let title = mode == .follow ? "挑战结束" : "测评完成"
        let sub = "《\(bundle.title)》· \(mode.title) · \(ratingText(for: acc))"
        let stats = "准确率 \(pct)%（命中 \(hitCount) / 共 \(judged) 个音符）\n得分 \(score) · 最高连击 \(maxCombo)"
        showResult(title: title, subtitle: sub, image: ratingImage(for: acc), stats: stats,
                   primaryTitle: "再来一次",
                   onPrimary: { [weak self] in
                       guard let self = self else { return }
                       self.closeResult()
                       self.startCurrentSegment()
                   })
    }

    private func finishStuckSegment(accuracy acc: Double) {
        let judged = hitCount + missCount
        let pct = Int((acc * 100).rounded())
        let passed = acc >= 0.75 && hitCount > 0
        if !passed {
            passedResults.removeValue(forKey: currentSegment)
            let sub = "本段准确率 \(pct)%，需达到 75% 才能通过。调整节奏再试一次吧。"
            let stats = "命中 \(hitCount) / 共 \(judged) 个音符\n得分 \(score) · 最高连击 \(maxCombo)"
            showResult(title: "本段未通过", subtitle: sub, image: ratingImage(for: acc), stats: stats,
                       primaryTitle: "重练本段",
                       onPrimary: { [weak self] in
                           guard let self = self else { return }
                           self.closeResult()
                           self.prepareCurrentSegment()
                           self.startCurrentSegment()
                       })
            return
        }
        // 通过：记录本段成绩（重练会覆盖）
        passedResults[currentSegment] = (hitCount, missCount, score, maxCombo)
        let isLast = currentSegment + 1 >= segments.count
        if !isLast {
            let sub = "本段准确率 \(pct)%，已通过 75% 的通过线。继续下一段吧。"
            let stats = "命中 \(hitCount) / 共 \(judged) 个音符\n得分 \(score) · 最高连击 \(maxCombo)"
            showResult(title: "本段通过", subtitle: sub, image: ratingImage(for: acc), stats: stats,
                       primaryTitle: "下一段",
                       onPrimary: { [weak self] in
                           guard let self = self else { return }
                           self.closeResult()
                           self.currentSegment = min(self.segments.count - 1, self.currentSegment + 1)
                           self.prepareCurrentSegment()
                           self.startCurrentSegment()
                       },
                       secondaryTitle: "重练本段",
                       onSecondary: { [weak self] in
                           guard let self = self else { return }
                           self.closeResult()
                           self.prepareCurrentSegment()
                           self.startCurrentSegment()
                       })
            return
        }
        // 最后一段通过：汇总所有已通过段
        var tHits = 0, tMisses = 0, tScore = 0, tCombo = 0
        for r in passedResults.values {
            tHits += r.hits
            tMisses += r.misses
            tScore += r.score
            tCombo = max(tCombo, r.maxCombo)
        }
        let tJudged = tHits + tMisses
        let tAcc = tJudged > 0 ? Double(tHits) / Double(tJudged) : 0
        let tpct = Int((tAcc * 100).rounded())
        let sub = "共完成 \(segments.count) 段，\(ratingText(for: tAcc))"
        let stats = "整体准确率 \(tpct)%（命中 \(tHits) / 共 \(tJudged) 个音符）\n总分 \(tScore) · 最高连击 \(tCombo)"
        showResult(title: "基础练习完成", subtitle: sub, image: ratingImage(for: tAcc), stats: stats,
                   primaryTitle: "再练一次",
                   onPrimary: { [weak self] in
                       guard let self = self else { return }
                       self.closeResult()
                       self.passedResults.removeAll()
                       self.currentSegment = 0
                       self.prepareCurrentSegment()
                       self.startCurrentSegment()
                   })
    }
}
