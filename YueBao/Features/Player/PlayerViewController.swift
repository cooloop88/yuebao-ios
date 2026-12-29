import UIKit
import AVFoundation
import QuartzCore

enum PlayerPanelKind: String {
    case score, transpose, speed, hands, tracks, parts, backing, ab, phrase, metronome, tuner, zoom
}

/// 曲谱播放器：谱面 + 音频引擎 + 进度/工具栏 + 底部面板
final class PlayerViewController: UIViewController {

    let bundle: ScoreBundle
    let engine: ScoreAudioEngine
    let scoreView = ScoreView()
    let settings = SettingsStore.shared
    let pitchDetector = PitchDetector()

    // MARK: - 顶栏
    private let topBar = UIView()
    private let titleLabel = YBLabel("", size: 15, weight: .semibold, color: YBTheme.ink, lines: 1)
    private let backButton = YBButton(icon: "chevron.left", title: nil, tint: YBTheme.ink, bg: .clear, fontSize: 17, height: 40)
    private let aiButton = YBButton(title: "AI 陪练", bg: YBTheme.signalSoft, fg: YBTheme.signal, fontSize: 12, height: 32, corner: 16)
    private let moreButton = YBButton(icon: "ellipsis.circle", title: nil, tint: YBTheme.ink, bg: .clear, fontSize: 17, height: 40)

    // MARK: - 单行模式栏
    private let singleLineBar = UIView()
    private var singleLineHeight: NSLayoutConstraint!
    private let singleLineLabel = YBLabel("", size: 12, weight: .medium, color: YBTheme.ink2, align: .center)
    private let prevLineButton = YBButton(icon: "chevron.left", title: nil, tint: YBTheme.ink, bg: YBTheme.ground, fontSize: 12, height: 28)
    private let nextLineButton = YBButton(icon: "chevron.right", title: nil, tint: YBTheme.ink, bg: YBTheme.ground, fontSize: 12, height: 28)

    // MARK: - 底部控制栏
    let controlBar = UIView()
    private let playButton = YBButton(icon: "play.fill", title: nil, tint: YBTheme.onSignal, bg: YBTheme.signal, fontSize: 15, height: 40, padded: true)
    private let restartButton = YBButton(icon: "backward.end.fill", title: nil, tint: YBTheme.ink2, bg: .clear, fontSize: 13, height: 36)
    private let timeLabel = YBLabel("00:00", size: 12, weight: .medium, color: YBTheme.ink2)
    private let totalLabel = YBLabel("00:00", size: 12, weight: .medium, color: YBTheme.ink3)
    let progressSlider = UISlider()
    private let toolsScroll = UIScrollView()
    private let toolsStack = UIStackView()
    private let countLabel = YBLabel("", size: 84, weight: .bold, color: YBTheme.signal, align: .center)

    // MARK: - 面板
    let panelMask = UIControl()
    let panelSheet = UIView()
    private let panelTitleLabel = YBLabel("", size: 16, weight: .semibold, color: YBTheme.ink)
    private let panelCloseButton = YBButton(icon: "xmark", title: nil, tint: YBTheme.ink2, bg: YBTheme.ground, fontSize: 12, height: 32)
    let panelScroll = YBScrollStack(padding: UIEdgeInsets(top: 10, left: 16, bottom: 24, right: 16), spacing: 12)
    private var panelHeight: NSLayoutConstraint!
    var panelKind: PlayerPanelKind?
    private var panelVisible = false

    // MARK: - 点谱选点提示条
    let pickBar = UIView()
    let pickLabel = YBLabel("", size: 12, weight: .medium, color: .white, align: .left)
    let pickCancelButton = YBButton(title: "取消", bg: UIColor(white: 1, alpha: 0.18), fg: .white, fontSize: 12, height: 28, corner: 6)

    // MARK: - 播放状态
    var renderOpts = RenderOptions()
    var zoomLevel: CGFloat = 1.0
    var currentLine = 0
    var partFilter: Int? = nil
    var loopStartTick: Double? = nil
    var loopEndTick: Double? = nil
    var loopIsPhrase = false
    var pickTarget: String? = nil
    var pendingBacking: ScoreAudioEngine.BackingMode? = nil
    var tunerActive = false
    var tunerPanelView: TunerView? = nil
    var phraseLoopName = ""
    var panelRefreshHook: (() -> Void)? = nil
    var tunerStatus = ""
    var lastBackingPanelReload: CFTimeInterval = 0

    // MARK: - 工具按钮
    struct ToolDef {
        let id: String
        let icon: String
        let title: String
    }
    let toolDefs: [ToolDef] = [
        ToolDef(id: "score", icon: "music.note.list", title: "谱面"),
        ToolDef(id: "transpose", icon: "arrow.up.arrow.down", title: "变调"),
        ToolDef(id: "speed", icon: "speedometer", title: "调速"),
        ToolDef(id: "hands", icon: "hand.raised", title: "分手"),
        ToolDef(id: "tracks", icon: "slider.horizontal.3", title: "音轨"),
        ToolDef(id: "parts", icon: "person.3", title: "声部"),
        ToolDef(id: "backing", icon: "music.mic", title: "伴奏"),
        ToolDef(id: "ab", icon: "repeat", title: "AB循环"),
        ToolDef(id: "phrase", icon: "list.bullet", title: "乐句"),
        ToolDef(id: "metronome", icon: "timer", title: "节拍器"),
        ToolDef(id: "tuner", icon: "mic", title: "调音"),
        ToolDef(id: "finger", icon: "hand.point.up", title: "指法"),
        ToolDef(id: "lyrics", icon: "text.bubble", title: "歌词"),
        ToolDef(id: "measure", icon: "number", title: "小节号"),
        ToolDef(id: "mode", icon: "music.note", title: "简谱"),
        ToolDef(id: "single", icon: "line.horizontal.3", title: "单行"),
        ToolDef(id: "theme", icon: "circle.lefthalf.fill", title: "深色"),
        ToolDef(id: "zoom", icon: "plus.magnifyingglass", title: "缩放"),
        ToolDef(id: "ai", icon: "waveform", title: "AI 陪练")
    ]
    var toolButtons: [String: YBToolButton] = [:]
    private var toolOrder: [String] = []

    private var uiTimer: Timer?
    private var countTimer: Timer?
    private var countingIn = false
    private var scrubbing = false
    private var lastPlaying = false

    // MARK: - 初始化
    init(bundle: ScoreBundle) {
        self.bundle = bundle
        self.engine = ScoreAudioEngine(doc: bundle.doc, midi: bundle.midi, playDir: bundle.playDir, accDir: bundle.accDir, singDir: bundle.singDir)
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        uiTimer?.invalidate()
        countTimer?.invalidate()
        pitchDetector.stop()
    }

    override var prefersStatusBarHidden: Bool { return false }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { return .allButUpsideDown }

    // MARK: - 生命周期
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        applyInitialEngineSettings()
        setupUI()
        setupPanel()
        bindScore()
        bindEngine()
        bindNotifications()

        timeLabel.font = YBTheme.mono12
        totalLabel.font = YBTheme.mono12
        timeLabel.textAlignment = .right
        totalLabel.textAlignment = .left
        totalLabel.text = YBTimeString(engine.duration)

        refreshToolStates()
        refreshTransport()
        refreshProgressForce()
        updateSingleLineBar()
        startUITimer()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        if isViewLoaded && engine.isPrepared {
            refreshTransport()
            refreshToolStates()
            refreshProgressForce()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            navigationController?.setNavigationBarHidden(false, animated: animated)
            shutdown()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
        DispatchQueue.main.async { [weak self] in
            self?.engine.prepare()
        }
    }

    private func shutdown() {
        cancelCountIn()
        uiTimer?.invalidate()
        uiTimer = nil
        if tunerActive {
            tunerActive = false
            pitchDetector.onPitch = nil
            pitchDetector.stop()
        }
        engine.stop()
        AudioSessionManager.setPlaybackCategory()
    }

    // MARK: - 顶部栏与 UI
    private func setupUI() {
        // 顶栏
        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.backgroundColor = YBTheme.ground
        view.addSubview(topBar)
        titleLabel.text = bundle.title.isEmpty ? "曲谱播放" : bundle.title
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        topBar.addSubview(backButton)
        topBar.addSubview(titleLabel)
        topBar.addSubview(aiButton)
        topBar.addSubview(moreButton)
        backButton.accessibilityLabel = "返回"
        moreButton.accessibilityLabel = "更多"
        backButton.onTap = { [weak self] in self?.navigationController?.popViewController(animated: true) }
        aiButton.onTap = { [weak self] in self?.aiTapped() }
        moreButton.onTap = { [weak self] in self?.moreTapped() }
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 44),
            backButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 2),
            backButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            backButton.widthAnchor.constraint(equalToConstant: 38),
            backButton.heightAnchor.constraint(equalToConstant: 40),
            moreButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -4),
            moreButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            moreButton.widthAnchor.constraint(equalToConstant: 38),
            moreButton.heightAnchor.constraint(equalToConstant: 40),
            aiButton.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -4),
            aiButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            aiButton.setContentCompressionResistancePriority(.required, for: .horizontal),
            titleLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: aiButton.leadingAnchor, constant: -8),
            titleLabel.centerYAnchor.constraint(equalTo: topBar.centerYAnchor)
        ])

        // 单行模式栏
        singleLineBar.translatesAutoresizingMaskIntoConstraints = false
        singleLineBar.backgroundColor = YBTheme.surface
        singleLineBar.isHidden = true
        view.addSubview(singleLineBar)
        singleLineBar.addSubview(prevLineButton)
        singleLineBar.addSubview(singleLineLabel)
        singleLineBar.addSubview(nextLineButton)
        singleLineHeight = singleLineBar.heightAnchor.constraint(equalToConstant: 0)
        prevLineButton.onTap = { [weak self] in self?.gotoLine(-1) }
        nextLineButton.onTap = { [weak self] in self?.gotoLine(1) }
        NSLayoutConstraint.activate([
            singleLineBar.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            singleLineBar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            singleLineBar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            singleLineHeight,
            prevLineButton.leadingAnchor.constraint(equalTo: singleLineBar.leadingAnchor, constant: 8),
            prevLineButton.centerYAnchor.constraint(equalTo: singleLineBar.centerYAnchor),
            prevLineButton.widthAnchor.constraint(equalToConstant: 40),
            prevLineButton.heightAnchor.constraint(equalToConstant: 28),
            nextLineButton.trailingAnchor.constraint(equalTo: singleLineBar.trailingAnchor, constant: -8),
            nextLineButton.centerYAnchor.constraint(equalTo: singleLineBar.centerYAnchor),
            nextLineButton.widthAnchor.constraint(equalToConstant: 40),
            nextLineButton.heightAnchor.constraint(equalToConstant: 28),
            singleLineLabel.centerXAnchor.constraint(equalTo: singleLineBar.centerXAnchor),
            singleLineLabel.centerYAnchor.constraint(equalTo: singleLineBar.centerYAnchor),
            singleLineLabel.leadingAnchor.constraint(greaterThanOrEqualTo: prevLineButton.trailingAnchor, constant: 8),
            singleLineLabel.trailingAnchor.constraint(lessThanOrEqualTo: nextLineButton.leadingAnchor, constant: -8)
        ])

        // 谱面视图
        scoreView.translatesAutoresizingMaskIntoConstraints = false
        scoreView.backgroundColor = YBTheme.ground
        scoreView.clipsToBounds = true
        view.addSubview(scoreView)

        // 点谱选点提示条
        pickBar.translatesAutoresizingMaskIntoConstraints = false
        pickBar.backgroundColor = UIColor(hex: "#c2410c").withAlphaComponent(0.95)
        pickBar.layer.cornerRadius = YBTheme.radiusM
        pickBar.layer.cornerCurve = .continuous
        pickBar.isHidden = true
        view.addSubview(pickBar)
        pickBar.addSubview(pickLabel)
        pickCancelButton.onTap = { [weak self] in self?.cancelPicking() }
        pickBar.addSubview(pickCancelButton)
        NSLayoutConstraint.activate([
            pickBar.topAnchor.constraint(equalTo: scoreView.topAnchor, constant: 8),
            pickBar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            pickBar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            pickBar.heightAnchor.constraint(equalToConstant: 40),
            pickLabel.leadingAnchor.constraint(equalTo: pickBar.leadingAnchor, constant: 12),
            pickLabel.centerYAnchor.constraint(equalTo: pickBar.centerYAnchor),
            pickLabel.trailingAnchor.constraint(lessThanOrEqualTo: pickCancelButton.leadingAnchor, constant: -8),
            pickCancelButton.trailingAnchor.constraint(equalTo: pickBar.trailingAnchor, constant: -6),
            pickCancelButton.centerYAnchor.constraint(equalTo: pickBar.centerYAnchor),
            pickCancelButton.widthAnchor.constraint(equalToConstant: 52)
        ])

        // 底部控制栏
        controlBar.translatesAutoresizingMaskIntoConstraints = false
        controlBar.backgroundColor = YBTheme.surface
        view.addSubview(controlBar)
        let sep = YBSeparator()
        controlBar.addSubview(sep)

        playButton.layer.cornerRadius = 20
        playButton.onTap = { [weak self] in self?.playPauseTapped() }
        restartButton.onTap = { [weak self] in self?.restartTapped() }
        progressSlider.translatesAutoresizingMaskIntoConstraints = false
        progressSlider.minimumTrackTintColor = YBTheme.signal
        progressSlider.maximumTrackTintColor = YBTheme.line
        progressSlider.isContinuous = true
        progressSlider.addTarget(self, action: #selector(sliderTouchDown), for: .touchDown)
        progressSlider.addTarget(self, action: #selector(sliderValueChanged), for: .valueChanged)
        progressSlider.addTarget(self, action: #selector(sliderTouchEnd), for: .touchUpInside)
        progressSlider.addTarget(self, action: #selector(sliderTouchEnd), for: .touchUpOutside)
        progressSlider.addTarget(self, action: #selector(sliderTouchEnd), for: .touchCancel)

        let progressRow = YBHStack([playButton, restartButton, timeLabel, progressSlider, totalLabel], spacing: 8)
        controlBar.addSubview(progressRow)

        toolsScroll.translatesAutoresizingMaskIntoConstraints = false
        toolsScroll.showsHorizontalScrollIndicator = false
        toolsScroll.showsVerticalScrollIndicator = false
        toolsScroll.alwaysBounceHorizontal = true
        toolsScroll.contentInsetAdjustmentBehavior = .never
        controlBar.addSubview(toolsScroll)
        toolsStack.translatesAutoresizingMaskIntoConstraints = false
        toolsStack.axis = .horizontal
        toolsStack.spacing = 2
        toolsStack.alignment = .fill
        toolsScroll.addSubview(toolsStack)
        for (i, d) in toolDefs.enumerated() {
            let b = YBToolButton(icon: d.icon, title: d.title)
            b.tag = i
            b.addTarget(self, action: #selector(toolTapped(_:)), for: .touchUpInside)
            b.widthAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
            toolsStack.addArrangedSubview(b)
            toolButtons[d.id] = b
            toolOrder.append(d.id)
        }

        NSLayoutConstraint.activate([
            scoreView.topAnchor.constraint(equalTo: singleLineBar.bottomAnchor),
            scoreView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scoreView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scoreView.bottomAnchor.constraint(equalTo: controlBar.topAnchor),

            controlBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controlBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controlBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            sep.leadingAnchor.constraint(equalTo: controlBar.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: controlBar.trailingAnchor),
            sep.topAnchor.constraint(equalTo: controlBar.topAnchor),
            progressRow.topAnchor.constraint(equalTo: controlBar.topAnchor, constant: 6),
            progressRow.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            progressRow.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            progressRow.heightAnchor.constraint(equalToConstant: 40),
            playButton.widthAnchor.constraint(equalToConstant: 44),
            playButton.heightAnchor.constraint(equalToConstant: 40),
            restartButton.widthAnchor.constraint(equalToConstant: 34),
            restartButton.heightAnchor.constraint(equalToConstant: 36),
            timeLabel.widthAnchor.constraint(equalToConstant: 40),
            totalLabel.widthAnchor.constraint(equalToConstant: 40),
            toolsScroll.topAnchor.constraint(equalTo: progressRow.bottomAnchor, constant: 0),
            toolsScroll.leadingAnchor.constraint(equalTo: controlBar.leadingAnchor),
            toolsScroll.trailingAnchor.constraint(equalTo: controlBar.trailingAnchor),
            toolsScroll.heightAnchor.constraint(equalToConstant: 62),
            toolsScroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            toolsStack.leadingAnchor.constraint(equalTo: toolsScroll.contentLayoutGuide.leadingAnchor, constant: 10),
            toolsStack.trailingAnchor.constraint(equalTo: toolsScroll.contentLayoutGuide.trailingAnchor, constant: -10),
            toolsStack.topAnchor.constraint(equalTo: toolsScroll.contentLayoutGuide.topAnchor),
            toolsStack.bottomAnchor.constraint(equalTo: toolsScroll.contentLayoutGuide.bottomAnchor),
            toolsStack.heightAnchor.constraint(equalTo: toolsScroll.frameLayoutGuide.heightAnchor)
        ])

        // 倒计时数字
        countLabel.isHidden = true
        countLabel.layer.shadowColor = UIColor.black.cgColor
        countLabel.layer.shadowOpacity = 0.35
        countLabel.layer.shadowRadius = 8
        countLabel.layer.shadowOffset = CGSize(width: 0, height: 2)
        view.addSubview(countLabel)
        NSLayoutConstraint.activate([
            countLabel.centerXAnchor.constraint(equalTo: scoreView.centerXAnchor),
            countLabel.centerYAnchor.constraint(equalTo: scoreView.centerYAnchor)
        ])
    }

    private func setupPanel() {
        panelMask.translatesAutoresizingMaskIntoConstraints = false
        panelMask.backgroundColor = UIColor(white: 0, alpha: 0.38)
        panelMask.isHidden = true
        panelMask.addTarget(self, action: #selector(panelMaskTapped), for: .touchUpInside)
        view.addSubview(panelMask)

        panelSheet.translatesAutoresizingMaskIntoConstraints = false
        panelSheet.backgroundColor = YBTheme.overlay
        panelSheet.layer.cornerRadius = 16
        panelSheet.layer.cornerCurve = .continuous
        panelSheet.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panelSheet.clipsToBounds = true
        panelSheet.isHidden = true
        view.addSubview(panelSheet)

        let handle = UIView()
        handle.translatesAutoresizingMaskIntoConstraints = false
        handle.backgroundColor = YBTheme.lineStrong
        handle.layer.cornerRadius = 2
        panelSheet.addSubview(handle)
        panelSheet.addSubview(panelTitleLabel)
        panelSheet.addSubview(panelCloseButton)
        panelCloseButton.accessibilityLabel = "关闭面板"
        panelCloseButton.onTap = { [weak self] in self?.closePanel() }
        panelSheet.addSubview(panelScroll)

        panelHeight = panelSheet.heightAnchor.constraint(equalToConstant: 360)
        NSLayoutConstraint.activate([
            panelMask.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panelMask.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panelMask.topAnchor.constraint(equalTo: view.topAnchor),
            panelMask.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            panelSheet.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panelSheet.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panelSheet.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            panelHeight,
            handle.topAnchor.constraint(equalTo: panelSheet.topAnchor, constant: 6),
            handle.centerXAnchor.constraint(equalTo: panelSheet.centerXAnchor),
            handle.widthAnchor.constraint(equalToConstant: 36),
            handle.heightAnchor.constraint(equalToConstant: 4),
            panelTitleLabel.leadingAnchor.constraint(equalTo: panelSheet.leadingAnchor, constant: 16),
            panelTitleLabel.topAnchor.constraint(equalTo: panelSheet.topAnchor, constant: 18),
            panelCloseButton.trailingAnchor.constraint(equalTo: panelSheet.trailingAnchor, constant: -12),
            panelCloseButton.centerYAnchor.constraint(equalTo: panelTitleLabel.centerYAnchor),
            panelCloseButton.widthAnchor.constraint(equalToConstant: 34),
            panelCloseButton.heightAnchor.constraint(equalToConstant: 32),
            panelScroll.leadingAnchor.constraint(equalTo: panelSheet.leadingAnchor),
            panelScroll.trailingAnchor.constraint(equalTo: panelSheet.trailingAnchor),
            panelScroll.topAnchor.constraint(equalTo: panelTitleLabel.bottomAnchor, constant: 6),
            panelScroll.bottomAnchor.constraint(equalTo: panelSheet.safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    // MARK: - 引擎初始设置
    private func applyInitialEngineSettings() {
        engine.setRate(Double(settings.speedRate))
        engine.setTranspose(settings.transpose)
        engine.setAudioOctave(settings.octaveShift)
        engine.setHandMode(settings.handMode)
        engine.metronomeOn = settings.metronomeOn
        engine.metronomeSound = settings.metronomeSound
        engine.metronomeVolume = Float(settings.metronomeVolume)
        var initial = ScoreAudioEngine.BackingMode(rawValue: settings.backingMode) ?? .accompaniment
        if initial == .accompaniment && !engine.accExists { initial = .none }
        if initial == .vocal && !engine.accVocalExists { initial = engine.accExists ? .accompaniment : .none }
        if initial == .sing && !engine.singExists { initial = engine.accExists ? .accompaniment : .none }
        engine.setBacking(initial)
    }

    private func bindScore() {
        zoomLevel = 1.0
        currentLine = 0
        renderOpts = buildRenderOptions()
        scoreView.configure(doc: bundle.doc, midi: bundle.midi, fingerArts: bundle.fingerArts, options: renderOpts)
        scoreView.minZoom = 0.7
        scoreView.maxZoom = 2.4

        scoreView.onSeek = { [weak self] tick in
            guard let self = self else { return }
            self.seekToTick(tick)
            self.scoreView.updateCursor(tick: tick, follow: false)
            self.refreshProgressForce()
        }
        scoreView.onPickTick = { [weak self] tick in
            self?.handlePickedTick(tick)
        }
        scoreView.onZoomChanged = { [weak self] z in
            guard let self = self else { return }
            self.zoomLevel = z
            self.refreshToolStates()
        }
        scoreView.onNeedLine = { [weak self] line in
            guard let self = self else { return }
            guard self.renderOpts.singleLine, line >= 0, line != self.currentLine else { return }
            let total = self.lineCount
            guard line < total else { return }
            self.currentLine = line
            self.renderOpts = self.buildRenderOptions()
            self.scoreView.apply(options: self.renderOpts)
            self.updateSingleLineBar()
        }
    }

    private func bindEngine() {
        engine.onFinished = { [weak self] in
            guard let self = self else { return }
            self.cancelCountIn()
            self.refreshTransport()
            self.refreshProgressForce()
        }
        engine.onLoopJump = { [weak self] in
            guard let self = self else { return }
            self.scoreView.updateCursor(tick: self.engine.currentTick, follow: self.engine.isPlaying)
        }
    }

    private func bindNotifications() {
        NotificationCenter.default.addObserver(self, selector: #selector(onDownloadChanged), name: .ybDownloadChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onThemeChanged), name: .ybThemeChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onAudioInterrupted), name: .ybAudioInterrupted, object: nil)
    }

    // MARK: - 通知
    @objc private func onDownloadChanged() {
        guard let item = bundle.item else { return }
        let accDir = LibraryStore.shared.localDir(id: item.learningId, kind: .acc)
        let singDir = LibraryStore.shared.localDir(id: item.learningId, kind: .sing)
        let newAcc = accDir ?? engine.accDir
        let newSing = singDir ?? engine.singDir
        if newAcc != engine.accDir || newSing != engine.singDir {
            engine.updateDirs(accDir: newAcc, singDir: newSing)
        }
        if let pend = pendingBacking {
            let rec = LibraryStore.shared.record(item.learningId)
            if pend == .accompaniment || pend == .vocal {
                if engine.accExists && (pend == .accompaniment || engine.accVocalExists) {
                    pendingBacking = nil
                    applyBacking(pend, toast: true)
                } else if pend == .vocal && engine.accExists && rec?.acc.state == "done" {
                    pendingBacking = nil
                    applyBacking(.vocal, toast: true)
                } else if rec?.acc.state == "failed" {
                    pendingBacking = nil
                    YBToast("伴奏下载失败，请稍后重试", in: view)
                }
            } else if pend == .sing {
                if engine.singExists {
                    pendingBacking = nil
                    applyBacking(.sing, toast: true)
                } else if rec?.sing.state == "failed" {
                    pendingBacking = nil
                    YBToast("唱谱下载失败，请稍后重试", in: view)
                }
            }
        }
        if panelKind == .backing {
            let now = CACurrentMediaTime()
            if now - lastBackingPanelReload > 0.35 {
                lastBackingPanelReload = now
                reloadPanelContent()
            }
        }
    }

    @objc private func onThemeChanged() {
        applyRenderOptions()
        refreshToolStates()
        refreshTransport()
        updateSingleLineBar()
    }

    @objc private func onAudioInterrupted() {
        if engine.isPlaying { engine.pause() }
        cancelCountIn()
        refreshTransport()
    }

    // MARK: - 渲染选项
    func buildRenderOptions() -> RenderOptions {
        var o = RenderOptions.fromSettings(segment: nil)
        o.zoom = zoomLevel
        o.currentLine = max(0, min(currentLine, max(0, lineCount - 1)))
        o.partFilter = partFilter
        o.handFilter = settings.handMode
        o.transposeDisplay = settings.transpose
        o.audioOctaveShift = settings.octaveShift
        if settings.useBgImage, let img = UIImage(named: settings.bgImageName) {
            o.bgImage = img
        } else {
            o.bgImage = nil
        }
        o.selection = selectionTicks()
        o.cursorTick = nil
        return o
    }

    func selectionTicks() -> (start: Double, end: Double)? {
        if let a = loopStartTick, let b = loopEndTick, b > a + 1 { return (start: a, end: b) }
        return nil
    }

    func applyRenderOptions() {
        renderOpts = buildRenderOptions()
        scoreView.apply(options: renderOpts)
        scoreView.setSelection(selectionTicks())
        updateSingleLineBar()
    }

    var lineCount: Int {
        if let s = scoreView.scene, !s.lines.isEmpty { return s.lines.count }
        return bundle.doc.lines.count
    }

    func updateSingleLineBar() {
        let on = settings.singleLine && lineCount > 0
        singleLineBar.isHidden = !on
        singleLineHeight.constant = on ? 34 : 0
        guard on else { return }
        let total = lineCount
        let cur = max(0, min(currentLine, max(0, total - 1)))
        singleLineLabel.text = "单行模式 · 第 \(cur + 1) / \(total) 行"
        prevLineButton.isEnabled = cur > 0
        prevLineButton.alpha = cur > 0 ? 1 : 0.35
        nextLineButton.isEnabled = cur < total - 1
        nextLineButton.alpha = cur < total - 1 ? 1 : 0.35
    }

    func gotoLine(_ delta: Int) {
        let total = lineCount
        guard total > 0 else { return }
        let target = max(0, min(total - 1, currentLine + delta))
        guard target != currentLine else { return }
        currentLine = target
        applyRenderOptions()
        if engine.isPlaying {
            scoreView.updateCursor(tick: engine.currentTick, follow: true)
        }
    }

    // MARK: - 工具切换
    func toggleFinger() {
        settings.showFinger = !settings.showFinger
        applyRenderOptions()
        refreshToolStates()
        YBToast(settings.showFinger ? "已显示指法" : "已隐藏指法", in: view)
    }
    func toggleLyrics() {
        settings.showLyrics = !settings.showLyrics
        applyRenderOptions()
        refreshToolStates()
        YBToast(settings.showLyrics ? "已显示歌词" : "已隐藏歌词", in: view)
    }
    func toggleMeasureNum() {
        settings.showMeasureNum = !settings.showMeasureNum
        applyRenderOptions()
        refreshToolStates()
        YBToast(settings.showMeasureNum ? "已显示小节号" : "已隐藏小节号", in: view)
    }
    func toggleSingleLine() {
        settings.singleLine = !settings.singleLine
        if settings.singleLine {
            currentLine = max(0, min(currentLine, max(0, lineCount - 1)))
        }
        applyRenderOptions()
        refreshToolStates()
        if settings.singleLine && engine.isPlaying {
            scoreView.updateCursor(tick: engine.currentTick, follow: true)
        }
    }
    func setDisplayMode(_ mode: String) {
        settings.displayMode = mode
        applyRenderOptions()
        refreshToolStates()
    }
    func toggleTheme() {
        Skin.dark = !Skin.dark
    }
    func cycleDisplayMode() {
        let cur = settings.displayMode
        if cur == "staff" { setDisplayMode("jianpu") } else if cur == "jianpu" { setDisplayMode("sing") } else { setDisplayMode("staff") }
    }

    // MARK: - 工具按钮
    @objc private func toolTapped(_ sender: UIControl) {
        let idx = sender.tag
        guard idx >= 0 && idx < toolOrder.count else { return }
        handleTool(toolOrder[idx])
    }

    private func handleTool(_ id: String) {
        cancelPickingIfNeededForTool()
        switch id {
        case "score": openPanel(.score)
        case "transpose": openPanel(.transpose)
        case "speed": openPanel(.speed)
        case "hands": openPanel(.hands)
        case "tracks": openPanel(.tracks)
        case "parts": openPanel(.parts)
        case "backing": openPanel(.backing)
        case "ab": openPanel(.ab)
        case "phrase": openPanel(.phrase)
        case "metronome": openPanel(.metronome)
        case "tuner": openPanel(.tuner)
        case "finger": toggleFinger()
        case "lyrics": toggleLyrics()
        case "measure": toggleMeasureNum()
        case "mode":
            if settings.singleLine && settings.displayMode != "sing" { }
            toggleStaffJianpu()
        case "single": toggleSingleLine()
        case "theme": toggleTheme()
        case "zoom": openPanel(.zoom)
        case "ai": aiTapped()
        default: break
        }
    }

    private func cancelPickingIfNeededForTool() {
        // 打开别的面板时保留点谱选点状态；无需处理
    }

    func toggleStaffJianpu() {
        setDisplayMode(settings.displayMode == "jianpu" ? "staff" : "jianpu")
    }

    func setTool(_ id: String, active: Bool, badge: String? = nil, title: String? = nil) {
        guard let b = toolButtons[id] else { return }
        b.isActiveState = active
        if let bd = badge { b.badge = bd }
        if let t = title { b.titleLabel.text = t }
    }

    func refreshToolStates() {
        setTool("transpose", active: engine.transposeSemi != 0, badge: engine.transposeSemi == 0 ? "" : String(format: "%+d", engine.transposeSemi))
        let rateDiff = abs(engine.rate - 1.0) > 0.001
        let rateText = String(format: "%g", (engine.rate * 100).rounded() / 100)
        setTool("speed", active: rateDiff, badge: rateDiff ? rateText + "x" : "")
        let hand = engine.handMode
        setTool("hands", active: hand != "both", badge: hand == "right" ? "右" : (hand == "left" ? "左" : ""))
        setTool("parts", active: engine.soloPart != nil)
        setTool("backing", active: engine.backingMode != .none, badge: "")
        setTool("ab", active: engine.loopRange != nil, badge: engine.loopRange != nil ? (loopIsPhrase ? "句" : "AB") : "")
        setTool("phrase", active: loopIsPhrase)
        setTool("metronome", active: engine.metronomeOn)
        setTool("tuner", active: tunerActive)
        setTool("finger", active: settings.showFinger)
        setTool("lyrics", active: settings.showLyrics)
        setTool("measure", active: settings.showMeasureNum)
        let dm = settings.displayMode
        setTool("mode", active: dm != "staff", title: dm == "jianpu" ? "简谱" : (dm == "sing" ? "唱谱" : "五线谱"))
        setTool("single", active: settings.singleLine)
        setTool("theme", active: Skin.dark, title: Skin.dark ? "深色" : "浅色")
        let zoomDiff = abs(zoomLevel - 1.0) > 0.02
        setTool("zoom", active: zoomDiff, badge: zoomDiff ? String(format: "%.0f%%", zoomLevel * 100) : "")
    }

    // MARK: - 播放控制
    func refreshTransport() {
        let icon = engine.isPlaying ? "pause.fill" : "play.fill"
        if let img = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)) {
            playButton.setImage(img, for: .normal)
        }
        lastPlaying = engine.isPlaying
    }

    func refreshProgressForce() {
        let dur = max(engine.duration, 0.01)
        let t = engine.currentTime
        if !scrubbing {
            progressSlider.value = Float(max(0, min(1, t / dur)))
            timeLabel.text = YBTimeString(t)
        }
    }

    func playPauseTapped() {
        if countingIn {
            cancelCountIn()
            refreshTransport()
            return
        }
        if engine.isPlaying {
            engine.pause()
            refreshTransport()
            return
        }
        if engine.currentTime >= engine.duration - 0.06 || engine.currentTime < 0.02 {
            engine.seek(to: 0)
            scoreView.updateCursor(tick: 0, follow: false)
            refreshProgressForce()
            if settings.countIn {
                startCountIn { [weak self] in
                    guard let self = self else { return }
                    self.engine.play(from: 0)
                    self.refreshTransport()
                }
                return
            }
            engine.play(from: 0)
        } else {
            engine.play()
        }
        refreshTransport()
    }

    func restartTapped() {
        cancelCountIn()
        engine.seek(to: 0)
        scoreView.updateCursor(tick: 0, follow: false)
        refreshProgressForce()
        if engine.isPlaying {
            engine.play(from: 0)
        }
        refreshTransport()
    }

    func seekToTick(_ tick: Double) {
        let sec = scoreView.scene?.seconds(forTick: tick) ?? 0
        engine.seek(to: sec)
    }

    @objc private func sliderTouchDown() {
        scrubbing = true
    }

    @objc private func sliderValueChanged() {
        let t = Double(progressSlider.value) * engine.duration
        timeLabel.text = YBTimeString(t)
    }

    @objc private func sliderTouchEnd() {
        let t = Double(progressSlider.value) * engine.duration
        scrubbing = false
        engine.seek(to: t)
        scoreView.updateCursor(tick: engine.currentTick, follow: false)
        refreshProgressForce()
    }

    // MARK: - 倒计时
    func startCountIn(then completion: @escaping () -> Void) {
        cancelCountIn()
        let midi = bundle.midi
        let beats = max(1, min(12, midi.measureInfos.first?.beats ?? midi.beats))
        let unit = max(1, midi.measureInfos.first?.beatUnit ?? midi.beatsUnit)
        let bpm = max(30.0, midi.tempoMap.bpm(atTick: 0))
        let interval = (60.0 / bpm) * (4.0 / Double(unit)) / max(0.25, engine.rate)
        countingIn = true
        engine.prepare()
        var remaining = beats
        countLabel.text = "\(beats)"
        countLabel.isHidden = false
        countLabel.alpha = 1
        view.bringSubviewToFront(countLabel)
        engine.countClick(strong: true)
        refreshTransport()
        let tm = Timer(timeInterval: interval, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            remaining -= 1
            if remaining <= 0 {
                t.invalidate()
                self.countTimer = nil
                self.countingIn = false
                self.countLabel.isHidden = true
                self.refreshTransport()
                completion()
            } else {
                self.engine.countClick(strong: false)
                self.countLabel.text = "\(remaining)"
                UIView.transition(with: self.countLabel, duration: 0.08, options: [.transitionCrossDissolve], animations: nil, completion: nil)
            }
        }
        countTimer = tm
        RunLoop.main.add(tm, forMode: .common)
    }

    func cancelCountIn() {
        countTimer?.invalidate()
        countTimer = nil
        if countingIn {
            countingIn = false
            countLabel.isHidden = true
            refreshTransport()
        }
    }

    // MARK: - UI 定时器
    private func startUITimer() {
        uiTimer?.invalidate()
        let tm = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tickUI()
        }
        uiTimer = tm
        RunLoop.main.add(tm, forMode: .common)
    }

    private func tickUI() {
        guard isViewLoaded, view.window != nil else { return }
        let playing = engine.isPlaying
        if playing != lastPlaying {
            refreshTransport()
        }
        let dur = max(engine.duration, 0.01)
        if !scrubbing {
            let t = engine.currentTime
            progressSlider.value = Float(max(0, min(1, t / dur)))
            timeLabel.text = YBTimeString(t)
        }
        if playing {
            scoreView.updateCursor(tick: engine.currentTick, follow: true)
        }
    }

    // MARK: - 面板
    func panelTitle(for kind: PlayerPanelKind) -> String {
        switch kind {
        case .score: return "谱面设置"
        case .transpose: return "变调"
        case .speed: return "调速"
        case .hands: return "分手与八度"
        case .tracks: return "音轨音量"
        case .parts: return "声部"
        case .backing: return "伴奏 / 原唱 / 唱谱"
        case .ab: return "AB 循环"
        case .phrase: return "乐句循环"
        case .metronome: return "节拍器与预备拍"
        case .tuner: return "调音器"
        case .zoom: return "谱面缩放"
        }
    }

    func openPanel(_ kind: PlayerPanelKind) {
        if kind == .tuner {
            startTuner()
        } else if tunerActive {
            stopTuner()
        }
        panelKind = kind
        panelTitleLabel.text = panelTitle(for: kind)
        reloadPanelContent()
        let h = view.bounds.height > 0 ? view.bounds.height : UIScreen.main.bounds.height
        panelHeight.constant = min(max(h * 0.62, 280), max(280, h - 90))
        panelMask.isHidden = false
        panelSheet.isHidden = false
        view.bringSubviewToFront(panelMask)
        view.bringSubviewToFront(panelSheet)
        view.bringSubviewToFront(pickBar)
        if !panelVisible {
            panelVisible = true
            panelMask.alpha = 0
            panelSheet.transform = CGAffineTransform(translationX: 0, y: panelHeight.constant)
            view.layoutIfNeeded()
            UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseOut], animations: {
                self.panelMask.alpha = 1
                self.panelSheet.transform = .identity
            }, completion: nil)
        }
    }

    func closePanel() {
        if tunerActive { stopTuner() }
        guard panelVisible else { panelKind = nil; return }
        panelVisible = false
        panelKind = nil
        panelRefreshHook = nil
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn], animations: {
            self.panelMask.alpha = 0
            self.panelSheet.transform = CGAffineTransform(translationX: 0, y: max(200, self.panelHeight.constant))
        }, completion: { _ in
            self.panelMask.isHidden = true
            self.panelSheet.isHidden = true
            self.panelScroll.removeAll()
            self.tunerPanelView = nil
        })
        refreshToolStates()
    }

    @objc private func panelMaskTapped() {
        closePanel()
    }

    func reloadPanelContent() {
        guard let kind = panelKind else { return }
        panelRefreshHook = nil
        panelScroll.removeAll()
        let views = panelContent(for: kind)
        for v in views { panelScroll.add(v) }
    }

    // MARK: - 调音器
    func startTuner() {
        guard !tunerActive else { return }
        if engine.isPlaying {
            engine.pause()
            refreshTransport()
        }
        tunerActive = true
        tunerStatus = "正在请求麦克风权限…"
        tunerPanelView?.setStatus(tunerStatus)
        refreshToolStates()
        let session = AVAudioSession.sharedInstance()
        switch session.recordPermission {
        case .granted:
            beginTunerCapture()
        case .denied:
            tunerStatus = "未获得麦克风权限，请在系统「设置 → 音悦宝」中开启"
            tunerPanelView?.setStatus(tunerStatus)
        case .undetermined:
            session.requestRecordPermission { [weak self] ok in
                DispatchQueue.main.async {
                    guard let self = self, self.tunerActive else { return }
                    if ok { self.beginTunerCapture() } else {
                        self.tunerStatus = "未获得麦克风权限，请在系统「设置 → 音悦宝」中开启"
                        self.tunerPanelView?.setStatus(self.tunerStatus)
                    }
                }
            }
        @unknown default:
            tunerStatus = "无法访问麦克风"
            tunerPanelView?.setStatus(tunerStatus)
        }
    }

    private func beginTunerCapture() {
        guard tunerActive else { return }
        pitchDetector.onPitch = { [weak self] freq, rms in
            self?.tunerPanelView?.update(frequency: freq, rms: rms)
        }
        if pitchDetector.start() {
            tunerStatus = "请对着麦克风演奏一个音…"
        } else {
            tunerStatus = "无法启动麦克风，请检查设备权限"
        }
        tunerPanelView?.setStatus(tunerStatus)
    }

    func stopTuner() {
        guard tunerActive else { return }
        tunerActive = false
        tunerStatus = "调音器已关闭"
        tunerPanelView?.setStatus(tunerStatus)
        pitchDetector.onPitch = nil
        pitchDetector.stop()
        AudioSessionManager.setPlaybackCategory()
        engine.ensureRunning()
        refreshToolStates()
    }

    // MARK: - 顶部按钮
    func aiTapped() {
        closePanel()
        cancelPicking()
        cancelCountIn()
        if engine.isPlaying {
            engine.pause()
            refreshTransport()
        }
        let vc = AIPracticeViewController(bundle: bundle, engine: engine)
        navigationController?.pushViewController(vc, animated: true)
    }

    private func moreTapped() {
        var actions: [(title: String, style: UIAlertAction.Style, handler: () -> Void)] = []
        actions.append(("曲谱信息", .default, { [weak self] in self?.showScoreInfo() }))
        actions.append(("AI 陪练", .default, { [weak self] in self?.aiTapped() }))
        let s = settings
        actions.append((s.countIn ? "关闭播放预备拍" : "开启播放预备拍", .default, { [weak self] in
            let ns = SettingsStore.shared
            ns.countIn = !ns.countIn
            YBToast(ns.countIn ? "已开启预备拍" : "已关闭预备拍", in: self?.view)
        }))
        ybActionSheet(title: bundle.title, actions: actions)
    }

    private func showScoreInfo() {
        let doc = bundle.doc
        let midi = bundle.midi
        var lines: [String] = []
        lines.append("曲名：\(bundle.title)")
        if !bundle.composer.isEmpty { lines.append("作曲 / 作者：\(bundle.composer)") }
        let bpm = Int(midi.tempoMap.bpm(atTick: 0).rounded())
        lines.append("速度：\(bpm) BPM · 拍号 \(midi.beats)/\(midi.beatsUnit)")
        let measures = doc.parts.first?.count ?? 0
        lines.append("小节数：\(measures) · 声部数：\(max(1, doc.parts.count)) · 音轨数：\(midi.tracks.count)")
        lines.append("时长：\(YBTimeString(engine.duration))")
        if let item = bundle.item {
            if !item.tonality.isEmpty { lines.append("调性：\(item.tonality)") }
            if !item.difficultyGrade.isEmpty { lines.append("难度：\(item.difficultyGrade)") }
            if !item.uploadUserName.isEmpty { lines.append("上传者：\(item.uploadUserName)") }
        }
        if bundle.accDir == nil || !engine.accExists { lines.append("伴奏：未下载") } else { lines.append("伴奏：已就绪" + (engine.accVocalExists ? "（含原唱）" : "")) }
        if engine.singExists { lines.append("唱谱：已就绪") }
        ybAlert("曲谱信息", lines.joined(separator: "\n"))
    }
}
