import UIKit

// MARK: - 面板内通用控件

/// 单选 chip 组（均分宽度）
final class YBChipGroup: UIView {
    private var buttons: [YBChipButton] = []
    var onSelect: ((Int) -> Void)?
    private(set) var selectedIndex: Int = -1

    init(titles: [String], selected: Int = -1, spacing: CGFloat = 8) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = spacing
        stack.alignment = .center
        stack.distribution = .fillEqually
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        for (i, t) in titles.enumerated() {
            let b = YBChipButton(title: t, size: 13, height: 36)
            b.tag = i
            b.onTap = { [weak self] in
                guard let self = self else { return }
                self.select(i)
                self.onSelect?(i)
            }
            stack.addArrangedSubview(b)
            buttons.append(b)
        }
        select(selected)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func select(_ i: Int) {
        selectedIndex = i
        for (j, b) in buttons.enumerated() { b.selectedStyle = (j == i) }
    }
}

/// 整数步进行（变调、八度等）
final class YBStepperRow: UIView {
    private let titleLabel: UILabel
    private let valueLabel = YBLabel("", size: 15, weight: .semibold, color: YBTheme.signal, align: .center)
    private let minusButton = YBButton(icon: "minus", title: nil, tint: YBTheme.ink, bg: YBTheme.ground, height: 36)
    private let plusButton = YBButton(icon: "plus", title: nil, tint: YBTheme.ink, bg: YBTheme.ground, height: 36)
    private var current: Int
    private let range: ClosedRange<Int>
    private let format: (Int) -> String
    var onChange: ((Int) -> Void)?

    init(title: String, range: ClosedRange<Int>, value: Int, format: @escaping (Int) -> String) {
        titleLabel = YBLabel(title, size: 13, weight: .medium, color: YBTheme.ink)
        self.range = range
        self.format = format
        self.current = min(max(value, range.lowerBound), range.upperBound)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        valueLabel.text = format(current)
        valueLabel.setContentHuggingPriority(.required, for: .horizontal)
        minusButton.onTap = { [weak self] in self?.step(-1) }
        plusButton.onTap = { [weak self] in self?.step(1) }
        let top = YBHStack([titleLabel, YBSpacer(), valueLabel], spacing: 8)
        let mid = YBHStack([minusButton, YBSpacer(), plusButton], spacing: 8)
        let stack = YBVStack([top, mid], spacing: 6)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            minusButton.widthAnchor.constraint(equalToConstant: 48),
            plusButton.widthAnchor.constraint(equalToConstant: 48)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setValue(_ v: Int) {
        current = min(max(v, range.lowerBound), range.upperBound)
        valueLabel.text = format(current)
    }

    private func step(_ d: Int) {
        let nv = min(max(current + d, range.lowerBound), range.upperBound)
        guard nv != current else { return }
        current = nv
        valueLabel.text = format(current)
        onChange?(current)
    }
}

// MARK: - 调音器

/// 音分偏差刻度盘
final class TunerCentsView: UIView {
    var cents: Double? { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        heightAnchor.constraint(equalToConstant: 58).isActive = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        let midX = w / 2
        let cy = h * 0.5
        let span = w / 2 - 18
        let inkCol = YBTheme.ink3.resolved()
        let sigCol = YBTheme.signal.resolved()
        for i in -5...5 {
            let x = midX + CGFloat(i) / 5.0 * span
            let th: CGFloat = i == 0 ? h * 0.5 : (i % 5 == 0 ? h * 0.3 : h * 0.18)
            ctx.setStrokeColor((i == 0 ? sigCol : inkCol.withAlphaComponent(i % 5 == 0 ? 0.85 : 0.4)).cgColor)
            ctx.setLineWidth(i == 0 ? 2.5 : 1.2)
            ctx.move(to: CGPoint(x: x, y: cy - th / 2))
            ctx.addLine(to: CGPoint(x: x, y: cy + th / 2))
            ctx.strokePath()
        }
        if let c = cents {
            let clamped = max(-50, min(50, c))
            let x = midX + CGFloat(clamped / 50.0) * span
            let dotCol = abs(clamped) < 6 ? YBTheme.success.resolved() : sigCol
            ctx.setFillColor(dotCol.cgColor)
            ctx.addEllipse(in: CGRect(x: x - 6, y: cy - 6, width: 12, height: 12))
            ctx.fillPath()
        }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: inkCol
        ]
        ("-50" as NSString).draw(at: CGPoint(x: 4, y: cy + 16), withAttributes: attrs)
        ("+50" as NSString).draw(at: CGPoint(x: w - 28, y: cy + 16), withAttributes: attrs)
    }
}

/// 调音器面板：音名 + 频率 + 音分 + 音量
final class TunerView: UIView {
    private let noteLabel = YBLabel("--", size: 46, weight: .bold, color: YBTheme.signal, align: .center)
    private let freqLabel = YBLabel("等待声音…", size: 13, weight: .medium, color: YBTheme.ink2, align: .center)
    private let meter = TunerCentsView()
    private let levelBar = UIProgressView(progressViewStyle: .default)
    private let statusLabel = YBLabel("", size: 12, color: YBTheme.ink2, lines: 0, align: .center)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(noteLabel)
        addSubview(freqLabel)
        addSubview(meter)
        addSubview(levelBar)
        addSubview(statusLabel)
        levelBar.translatesAutoresizingMaskIntoConstraints = false
        levelBar.progressTintColor = YBTheme.signal
        levelBar.trackTintColor = YBTheme.line
        NSLayoutConstraint.activate([
            noteLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            noteLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            noteLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            freqLabel.topAnchor.constraint(equalTo: noteLabel.bottomAnchor, constant: 2),
            freqLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            freqLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            meter.topAnchor.constraint(equalTo: freqLabel.bottomAnchor, constant: 8),
            meter.leadingAnchor.constraint(equalTo: leadingAnchor),
            meter.trailingAnchor.constraint(equalTo: trailingAnchor),
            levelBar.topAnchor.constraint(equalTo: meter.bottomAnchor, constant: 8),
            levelBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            levelBar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            statusLabel.topAnchor.constraint(equalTo: levelBar.bottomAnchor, constant: 8),
            statusLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            statusLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setStatus(_ s: String) {
        statusLabel.text = s
    }

    func update(frequency: Double?, rms: Double) {
        levelBar.setProgress(Float(min(1, max(0, rms * 9))), animated: false)
        guard let f = frequency, f > 0, f.isFinite else {
            noteLabel.text = "--"
            freqLabel.text = "等待声音…"
            meter.cents = nil
            return
        }
        let info = PitchDetector.frequencyName(f)
        noteLabel.text = "\(info.name)\(info.octave)"
        let dir = info.cents > 6 ? "偏高" : (info.cents < -6 ? "偏低" : "准")
        let cents: Double = info.cents
        freqLabel.text = String(format: "%.1f Hz · %+.0f 音分 · %@", f, cents, dir)
        meter.cents = cents
    }
}

// MARK: - 播放器底部面板

extension PlayerViewController {

    // MARK: 基础辅助

    func panelCard(_ views: [UIView], spacing: CGFloat = 8) -> UIView {
        let card = YBCard(YBTheme.surface, radius: YBTheme.radiusL)
        let stack = YBVStack(views, spacing: spacing)
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10)
        ])
        return card
    }

    func panelNote(_ text: String) -> UILabel {
        return YBLabel(text, size: 12, color: YBTheme.ink2, lines: 0)
    }

    func panelStatusLine(_ title: String, _ value: String) -> UIView {
        let l = YBLabel(title, size: 13, color: YBTheme.ink2)
        let v = YBLabel(value, size: 13, weight: .medium, color: YBTheme.ink, lines: 0, align: .right)
        l.setContentHuggingPriority(.required, for: .horizontal)
        return YBHStack([l, v], spacing: 10)
    }

    /// 异步重建当前面板（避免在按钮回调内销毁自身视图）
    func refreshPanelSoon() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.panelKind != nil else { return }
            self.reloadPanelContent()
        }
    }

    // MARK: 面板分发

    func panelContent(for kind: PlayerPanelKind) -> [UIView] {
        switch kind {
        case .score: return scorePanel()
        case .transpose: return transposePanel()
        case .speed: return speedPanel()
        case .hands: return handsPanel()
        case .tracks: return tracksPanel()
        case .parts: return partsPanel()
        case .backing: return backingPanel()
        case .ab: return abPanel()
        case .phrase: return phrasePanel()
        case .metronome: return metronomePanel()
        case .tuner: return tunerPanel()
        case .zoom: return zoomPanel()
        }
    }

    // MARK: 谱面设置

    func scorePanel() -> [UIView] {
        var views: [UIView] = []

        let modeTitles = ["五线谱", "简谱", "唱谱"]
        let dm = settings.displayMode
        let modeIdx = dm == "jianpu" ? 1 : (dm == "sing" ? 2 : 0)
        let modeGroup = YBChipGroup(titles: modeTitles, selected: modeIdx)
        modeGroup.onSelect = { [weak self] i in
            guard let self = self else { return }
            let m = i == 0 ? "staff" : (i == 1 ? "jianpu" : "sing")
            self.setDisplayMode(m)
            YBToast("谱面已切换为\(modeTitles[i])", in: self.view)
        }
        views.append(panelCard([YBPanelSection("显示模式"), modeGroup], spacing: 6))

        let fixedRow = YBToggleRow(title: "固定调（Do 恒为 C）", isOn: settings.fixedDo) { [weak self] on in
            guard let self = self else { return }
            self.settings.fixedDo = on
            self.applyRenderOptions()
        }
        let singleRow = YBToggleRow(title: "单行模式", isOn: settings.singleLine) { [weak self] _ in
            self?.toggleSingleLine()
        }
        let fingerRow = YBToggleRow(title: "显示指法", isOn: settings.showFinger) { [weak self] _ in
            self?.toggleFinger()
        }
        let lyricsRow = YBToggleRow(title: "显示歌词", isOn: settings.showLyrics) { [weak self] _ in
            self?.toggleLyrics()
        }
        let measureRow = YBToggleRow(title: "显示小节号", isOn: settings.showMeasureNum) { [weak self] _ in
            self?.toggleMeasureNum()
        }
        views.append(panelCard([fixedRow, singleRow, fingerRow, lyricsRow, measureRow], spacing: 4))

        // 背景图片
        let bgImages: [(name: String, title: String)] = [("main_bg", "乐谱底纹"), ("white_pure_bg", "纯白纸张")].filter { UIImage(named: $0.name) != nil }
        if !bgImages.isEmpty {
            let useImg = YBToggleRow(title: "使用背景图片", isOn: settings.useBgImage) { [weak self] on in
                guard let self = self else { return }
                self.settings.useBgImage = on
                if on && !bgImages.contains(where: { $0.name == self.settings.bgImageName }) {
                    self.settings.bgImageName = bgImages[0].name
                }
                self.applyRenderOptions()
                self.refreshPanelSoon()
            }
            let curIdx = bgImages.firstIndex(where: { $0.name == settings.bgImageName }) ?? 0
            let imgGroup = YBChipGroup(titles: bgImages.map { $0.title }, selected: curIdx)
            imgGroup.onSelect = { [weak self] i in
                guard let self = self else { return }
                self.settings.bgImageName = bgImages[i].name
                self.settings.useBgImage = true
                self.applyRenderOptions()
                self.refreshPanelSoon()
            }
            views.append(panelCard([useImg, YBPanelSection("背景图片"), imgGroup], spacing: 6))
        }

        // 背景颜色
        var bgColors = ["#FFFFFF", "#F8F1E3", "#EEF4EC", "#EDEFF5", "#222326", "#101012"]
        let darkDefault = Skin.dark ? "#18191B" : "#FFFFFF"
        let curBg = settings.bgColorHex.isEmpty ? darkDefault : settings.bgColorHex
        if !bgColors.contains(where: { $0.uppercased() == curBg.uppercased() }) { bgColors.insert(curBg, at: 0) }
        let bgRow = YBColorPickerRow(title: "背景颜色", colors: bgColors, selected: curBg)
        bgRow.onPick = { [weak self] c in
            guard let self = self else { return }
            self.settings.bgColorHex = c
            self.settings.useBgImage = false
            self.applyRenderOptions()
            self.refreshPanelSoon()
        }
        views.append(panelCard([bgRow], spacing: 4))

        // 音符颜色 / 光标颜色
        let hc = LibraryStore.shared.homeConfig
        var noteColors = hc.noteColors.isEmpty ? ["#111111", "#825308", "#007A84", "#FFFFFF"] : hc.noteColors
        let defaultNote = hc.defaultNoteColor.isEmpty ? "#111111" : hc.defaultNoteColor
        let curNote = settings.noteColorHex.isEmpty ? defaultNote : settings.noteColorHex
        if !noteColors.contains(where: { $0.uppercased() == curNote.uppercased() }) { noteColors.insert(curNote, at: 0) }
        let noteRow = YBColorPickerRow(title: "音符颜色", colors: noteColors, selected: curNote)
        noteRow.onPick = { [weak self] c in
            guard let self = self else { return }
            self.settings.noteColorHex = c
            self.applyRenderOptions()
        }

        var cursorColors = hc.cursorColors.isEmpty ? ["#AAD094", "#EBB92D", "#A22D2A", "#AC3D14", "#DC0101"] : hc.cursorColors
        let defaultCursor = hc.defaultCursorColor.isEmpty ? "#AAD094" : hc.defaultCursorColor
        let curCursor = settings.cursorColorHex.isEmpty ? defaultCursor : settings.cursorColorHex
        if !cursorColors.contains(where: { $0.uppercased() == curCursor.uppercased() }) { cursorColors.insert(curCursor, at: 0) }
        let cursorRow = YBColorPickerRow(title: "光标 / 选段颜色", colors: cursorColors, selected: curCursor)
        cursorRow.onPick = { [weak self] c in
            guard let self = self else { return }
            self.settings.cursorColorHex = c
            self.applyRenderOptions()
        }
        views.append(panelCard([noteRow, cursorRow], spacing: 4))

        let resetBtn = YBTextButton("恢复默认配色", tint: YBTheme.ink, bg: YBTheme.ground, height: 40) { [weak self] in
            guard let self = self else { return }
            self.settings.noteColorHex = ""
            self.settings.cursorColorHex = ""
            self.settings.bgColorHex = ""
            self.settings.useBgImage = false
            self.applyRenderOptions()
            self.refreshPanelSoon()
            YBToast("已恢复默认配色", in: self.view)
        }
        views.append(resetBtn)
        return views
    }

    // MARK: 变调

    func transposePanel() -> [UIView] {
        var views: [UIView] = []

        let apply: (Int) -> Void = { [weak self] v in
            guard let self = self else { return }
            self.settings.transpose = v
            self.engine.setTranspose(v)
            self.applyRenderOptions()
            self.refreshToolStates()
        }
        let fmt: (Int) -> String = { v in
            if v == 0 { return "原调 0" }
            return v > 0 ? "+\(v) 半音" : "\(v) 半音"
        }
        let row = YBStepperRow(title: "变调（半音）", range: -12...12, value: engine.transposeSemi, format: fmt)
        row.onChange = { v in apply(v) }
        views.append(panelCard([row]))

        let presetVals = [-5, -2, 0, 2, 5]
        let presetTitles = ["-5", "-2", "0", "+2", "+5"]
        let cur = engine.transposeSemi
        let sel = presetVals.firstIndex(of: cur) ?? -1
        let group = YBChipGroup(titles: presetTitles, selected: sel)
        group.onSelect = { [weak self] i in
            guard let self = self else { return }
            let v = presetVals[i]
            row.setValue(v)
            apply(v)
            self.refreshPanelSoon()
        }
        views.append(group)

        let reset = YBTextButton("重置为原调（0）", tint: YBTheme.signal, bg: YBTheme.surface, height: 40) { [weak self] in
            guard let self = self else { return }
            row.setValue(0)
            apply(0)
            self.refreshPanelSoon()
        }
        views.append(reset)
        views.append(panelNote("变调只改变播放与伴奏的音高，不改变播放速度；谱面按移调后的调号显示。"))
        return views
    }

    // MARK: 调速

    func speedPanel() -> [UIView] {
        var views: [UIView] = []

        let fmt: (Float) -> String = { v in String(format: "%.2fx", v) }
        let row = YBSliderRow(title: "演奏速度", min: 0.25, max: 2.0, value: Float(engine.rate), step: 0.05, format: fmt)
        let apply: (Double) -> Void = { [weak self] r in
            guard let self = self else { return }
            let clamped = max(0.25, min(2.0, r))
            self.engine.setRate(clamped)
            self.settings.speedRate = CGFloat(clamped)
            self.refreshToolStates()
        }
        row.onChange = { v in
            let r = (Double(v) * 100).rounded() / 100
            apply(r)
        }
        views.append(panelCard([row]))

        let values: [Double] = [0.5, 0.75, 1.0, 1.25, 1.5]
        let titles = ["0.5x", "0.75x", "1.0x", "1.25x", "1.5x"]
        let sel = values.firstIndex(where: { abs($0 - engine.rate) < 0.012 }) ?? -1
        let group = YBChipGroup(titles: titles, selected: sel)
        group.onSelect = { [weak self] i in
            guard let self = self else { return }
            let r = values[i]
            row.setValue(Float(r))
            apply(r)
            self.refreshPanelSoon()
        }
        views.append(group)

        let reset = YBTextButton("恢复原速（1.0x）", tint: YBTheme.signal, bg: YBTheme.surface, height: 40) { [weak self] in
            guard let self = self else { return }
            row.setValue(1.0)
            apply(1.0)
            self.refreshPanelSoon()
        }
        views.append(reset)
        views.append(panelNote("变速不变调：演奏音符、伴奏、原唱与唱谱会同步变速。范围 25%–200%。"))
        return views
    }

    // MARK: 分手与八度

    func handsPanel() -> [UIView] {
        var views: [UIView] = []

        let titles = ["双手", "右手", "左手"]
        let values = ["both", "right", "left"]
        let idx = values.firstIndex(of: settings.handMode) ?? 0
        let group = YBChipGroup(titles: titles, selected: idx)
        group.onSelect = { [weak self] i in
            guard let self = self else { return }
            let m = values[i]
            self.settings.handMode = m
            self.engine.setHandMode(m)
            self.applyRenderOptions()
            self.refreshToolStates()
            YBToast("已切换为\(titles[i])", in: self.view)
        }
        views.append(panelCard([YBPanelSection("分手演奏"), group], spacing: 6))

        let octRow = YBStepperRow(title: "播放八度", range: -2...2, value: settings.octaveShift) { v in
            if v == 0 { return "原八度" }
            return v > 0 ? "+\(v) 八度" : "\(v) 八度"
        }
        octRow.onChange = { [weak self] v in
            guard let self = self else { return }
            self.settings.octaveShift = v
            self.engine.setAudioOctave(v)
            self.applyRenderOptions()
            self.refreshToolStates()
        }
        views.append(panelCard([octRow]))

        let rh = bundle.midi.rightHandTrack
        let lh = bundle.midi.leftHandTrack
        if rh == lh {
            views.append(panelNote("当前曲谱为单轨谱面，分手不会改变播放内容，仅影响谱面强调显示。"))
        } else {
            views.append(panelNote("右手对应音轨 \(rh + 1)，左手对应音轨 \(lh + 1)；选择单手时另一只手的音轨不会发声。"))
        }
        views.append(panelNote("八度调整只改变播放音高与谱面八度提示，不改变音符的记谱位置。"))
        return views
    }

    // MARK: 音轨音量

    func trackDisplayName(_ t: Int) -> String {
        var base = ""
        if t >= 0 && t < bundle.midi.tracks.count {
            base = bundle.midi.tracks[t].name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if base.isEmpty { base = "音轨 \(t + 1)" }
        let rh = bundle.midi.rightHandTrack
        let lh = bundle.midi.leftHandTrack
        if rh != lh {
            if t == rh { base += "（右手）" } else if t == lh { base += "（左手）" }
        }
        return base
    }

    func tracksPanel() -> [UIView] {
        let tracks = Array(Set(engine.playableNotes.map { $0.track })).sorted()
        guard !tracks.isEmpty else {
            return [panelNote("当前曲谱没有可调节的音轨")]
        }
        var views: [UIView] = []
        for t in tracks {
            let name = trackDisplayName(t)
            let toggle = YBToggleRow(title: name, isOn: !engine.mutedTracks.contains(t)) { [weak self] on in
                self?.engine.setTrackMuted(t, !on)
            }
            let slider = YBSliderRow(title: "音量", min: 0, max: 1.5, value: engine.trackVolume(t), step: 0.05) { v in
                String(format: "%.0f%%", v * 100)
            }
            slider.onChange = { [weak self] v in
                self?.engine.setTrackVolume(t, v)
            }
            views.append(panelCard([toggle, slider], spacing: 4))
        }
        views.append(panelNote("关闭开关可静音该音轨；音量可调范围 0%–150%。"))
        return views
    }

    // MARK: 声部

    var partCount: Int {
        let docParts = bundle.doc.parts.count
        let maxNotePart = (bundle.midi.notes.map { $0.part }.max() ?? 0) + 1
        return max(1, docParts, maxNotePart)
    }

    func partDisplayName(_ part: Int) -> String {
        if let line = bundle.doc.lines.first(where: { l in l.staves.contains(where: { $0.parti == part && !$0.name.isEmpty }) }),
           let raw = line.staves.first(where: { $0.parti == part && !$0.name.isEmpty })?.name {
            let clean = raw.trimmingCharacters(in: CharacterSet(charactersIn: " .")).trimmingCharacters(in: .whitespaces)
            if !clean.isEmpty { return clean }
        }
        if part >= 0 && part < bundle.midi.tracks.count {
            let nm = bundle.midi.tracks[part].name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !nm.isEmpty { return nm }
        }
        return "声部 \(part + 1)"
    }

    func partsPanel() -> [UIView] {
        var views: [UIView] = []
        let count = partCount
        let titles = ["全部声部"] + (0..<count).map { partDisplayName($0) }
        let sel = engine.soloPart.map { $0 + 1 } ?? 0
        let group = YBChipGroup(titles: titles, selected: sel)
        group.onSelect = { [weak self] i in
            guard let self = self else { return }
            if i == 0 {
                self.engine.setSoloPart(nil)
                self.partFilter = nil
            } else {
                let p = i - 1
                self.engine.setSoloPart(p)
                self.partFilter = p
            }
            self.applyRenderOptions()
            self.refreshToolStates()
            YBToast(i == 0 ? "已取消声部筛选" : "仅播放与显示「\(titles[i])」", in: self.view)
            self.refreshPanelSoon()
        }
        views.append(panelCard([YBPanelSection("选择声部"), group], spacing: 6))
        views.append(panelNote(count <= 1
            ? "当前曲谱只有一个声部。"
            : "共 \(count) 个声部。选择某个声部后，只播放该声部并仅显示该声部谱面。"))
        return views
    }

    // MARK: 伴奏 / 原唱 / 唱谱

    func backingIndex(_ m: ScoreAudioEngine.BackingMode) -> Int {
        switch m {
        case .none: return 0
        case .accompaniment: return 1
        case .vocal: return 2
        case .sing: return 3
        }
    }

    func backingSummary(kind: AssetKind) -> String {
        guard let item = bundle.item, !bundle.isImport else {
            if kind == .acc {
                if engine.accExists { return engine.accVocalExists ? "已包含（含原唱）" : "已包含" }
                return engine.accDir != nil ? "已包含" : "未提供"
            }
            return engine.singExists ? "已包含" : "未提供"
        }
        let has = kind == .acc ? item.hasAcc : item.hasSing
        if !has { return kind == .acc ? "未提供" : "暂不支持" }
        if kind == .acc && engine.accExists { return engine.accVocalExists ? "已下载（含原唱）" : "已下载" }
        if kind == .sing && engine.singExists { return "已下载" }
        let st = LibraryStore.shared.record(item.learningId)?.asset(kind) ?? AssetState()
        switch st.state {
        case "done":
            return "已下载"
        case "downloading", "queued":
            let p = st.total > 0 ? Double(st.received) / Double(st.total) : st.progress
            return String(format: "下载中 %.0f%%", max(0, min(1, p)) * 100)
        case "paused":
            return "已暂停"
        case "failed":
            return "下载失败：" + (st.error.isEmpty ? "请重试" : st.error)
        default:
            return "未下载"
        }
    }

    func backingDownloadControl(for kind: AssetKind) -> UIView? {
        guard let item = bundle.item, !bundle.isImport else { return nil }
        let available = kind == .acc ? item.hasAcc : item.hasSing
        if !available {
            return panelNote(kind == .acc ? "当前曲谱暂未提供伴奏" : "当前曲谱暂不支持唱谱")
        }
        if kind == .acc && engine.accExists { return panelNote("伴奏包已下载到本地") }
        if kind == .sing && engine.singExists { return panelNote("唱谱包已下载到本地") }
        let st = LibraryStore.shared.record(item.learningId)?.asset(kind) ?? AssetState()
        if st.state == "downloading" || st.state == "queued" {
            let p = st.total > 0 ? Double(st.received) / Double(st.total) : st.progress
            let title = String(format: "暂停下载%@ %.0f%%", kind.title, max(0, min(1, p)) * 100)
            return YBTextButton(title, tint: YBTheme.ink, bg: YBTheme.ground, height: 40) { [weak self] in
                guard let self = self, let item = self.bundle.item else { return }
                DownloadManager.shared.pause(id: item.learningId, kind: kind)
                if kind == .acc { self.pendingBacking = nil } else if self.pendingBacking == .sing { self.pendingBacking = nil }
                self.refreshPanelSoon()
            }
        }
        let title: String
        switch st.state {
        case "paused": title = "继续下载\(kind.title)"
        case "failed": title = "重试下载\(kind.title)"
        default: title = "下载\(kind.title)\(kind == .acc ? "包" : "包")"
        }
        return YBTextButton(title, tint: YBTheme.onSignal, bg: YBTheme.signal, height: 40) { [weak self] in
            guard let self = self, let item = self.bundle.item else { return }
            let prefer: ScoreAudioEngine.BackingMode = kind == .acc ? .accompaniment : .sing
            self.requestBackingDownload(kind, prefer: prefer)
        }
    }

    func requestBackingDownload(_ kind: AssetKind, prefer: ScoreAudioEngine.BackingMode) {
        guard let item = bundle.item, !bundle.isImport else {
            YBToast(kind == .sing ? "当前曲谱暂不支持唱谱" : "当前曲谱暂不支持伴奏", in: view)
            return
        }
        if kind == .acc && !item.hasAcc {
            YBToast("当前曲谱暂未提供伴奏", in: view)
            return
        }
        if kind == .sing && !item.hasSing {
            YBToast("当前曲谱暂不支持唱谱", in: view)
            return
        }
        let st = LibraryStore.shared.record(item.learningId)?.asset(kind) ?? AssetState()
        if st.isDone {
            let accDir = LibraryStore.shared.localDir(id: item.learningId, kind: .acc)
            let singDir = LibraryStore.shared.localDir(id: item.learningId, kind: .sing)
            engine.updateDirs(accDir: accDir ?? engine.accDir, singDir: singDir ?? engine.singDir)
            applyBacking(prefer, toast: true)
            return
        }
        pendingBacking = prefer
        DownloadManager.shared.start(item: item, kind: kind)
        YBToast(st.state == "paused" ? "继续下载\(kind.title)…" : "开始下载\(kind.title)…", in: view)
        refreshPanelSoon()
    }

    /// 切换伴奏模式；本地缺少资源时自动下载（下载完成后自动切换）
    func applyBacking(_ mode: ScoreAudioEngine.BackingMode, toast: Bool) {
        switch mode {
        case .none:
            pendingBacking = nil
            engine.setBacking(.none)
            settings.backingMode = ScoreAudioEngine.BackingMode.none.rawValue
            if toast { YBToast("已关闭伴奏", in: view) }
        case .accompaniment:
            if engine.accExists {
                pendingBacking = nil
                engine.setBacking(.accompaniment)
                settings.backingMode = ScoreAudioEngine.BackingMode.accompaniment.rawValue
                settings.lastAccompanimentType = 0
                if toast { YBToast("已切换为伴奏", in: view) }
            } else {
                requestBackingDownload(.acc, prefer: .accompaniment)
            }
        case .vocal:
            if engine.accVocalExists {
                pendingBacking = nil
                engine.setBacking(.vocal)
                settings.backingMode = ScoreAudioEngine.BackingMode.vocal.rawValue
                settings.lastAccompanimentType = 1
                if toast { YBToast("已切换为原唱", in: view) }
            } else if engine.accExists {
                pendingBacking = nil
                engine.setBacking(.accompaniment)
                settings.backingMode = ScoreAudioEngine.BackingMode.accompaniment.rawValue
                settings.lastAccompanimentType = 0
                YBToast("该曲谱的伴奏包不包含原唱，已切换为伴奏", in: view)
            } else {
                requestBackingDownload(.acc, prefer: .vocal)
            }
        case .sing:
            if engine.singExists {
                pendingBacking = nil
                engine.setBacking(.sing)
                settings.backingMode = ScoreAudioEngine.BackingMode.sing.rawValue
                if toast { YBToast("已切换为唱谱", in: view) }
            } else {
                requestBackingDownload(.sing, prefer: .sing)
            }
        }
        refreshToolStates()
        if panelKind == .backing { refreshPanelSoon() }
    }

    func backingPanel() -> [UIView] {
        var views: [UIView] = []
        let titles = ["无伴奏", "伴奏", "原唱", "唱谱"]
        let idx = backingIndex(engine.backingMode)
        let group = YBChipGroup(titles: titles, selected: idx)
        group.onSelect = { [weak self] i in
            guard let self = self else { return }
            let m: ScoreAudioEngine.BackingMode
            switch i {
            case 1: m = .accompaniment
            case 2: m = .vocal
            case 3: m = .sing
            default: m = .none
            }
            self.applyBacking(m, toast: true)
        }
        views.append(panelCard([YBPanelSection("播放模式"), group], spacing: 6))

        var statusViews: [UIView] = [YBPanelSection("资源状态")]
        statusViews.append(panelStatusLine("伴奏包", backingSummary(kind: .acc)))
        if engine.accExists {
            statusViews.append(panelStatusLine("原唱", engine.accVocalExists ? "包含" : "不包含"))
        }
        statusViews.append(panelStatusLine("唱谱包", backingSummary(kind: .sing)))
        if let pending = pendingBacking, pending != .none {
            let name: String
            switch pending {
            case .vocal: name = "原唱"
            case .sing: name = "唱谱"
            default: name = "伴奏"
            }
            statusViews.append(panelNote("下载完成后将自动切换为「\(name)」"))
        }
        views.append(panelCard(statusViews, spacing: 6))

        if bundle.item != nil && !bundle.isImport {
            if let c1 = backingDownloadControl(for: .acc) { views.append(c1) }
            if let c2 = backingDownloadControl(for: .sing) { views.append(c2) }
        } else if bundle.isImport {
            views.append(panelNote("导入的本地曲谱仅使用曲谱包内自带的音频资源。"))
        }
        views.append(panelNote("伴奏与原唱来自伴奏包，唱谱来自唱谱包。未下载时选择对应模式会自动开始下载；也可以到「下载」页面管理下载任务。"))
        return views
    }

    // MARK: AB 循环

    func tickSummary(_ tick: Double) -> String {
        let sec = scoreView.scene?.seconds(forTick: tick) ?? 0
        var mText = ""
        if let loc = scoreView.scene?.location(atTick: tick) {
            mText = " · 第 \(loc.origMeasure + 1) 小节"
        }
        return YBTimeString(sec) + mText
    }

    func loopSummary() -> String {
        if let a = loopStartTick, let b = loopEndTick, b > a + 4 {
            let prefix = loopIsPhrase ? "乐句循环" + (phraseLoopName.isEmpty ? "" : "（\(phraseLoopName)）") : "AB 循环"
            return "\(prefix)：A \(tickSummary(a)) → B \(tickSummary(b))"
        }
        if loopStartTick != nil { return "已设置 A 点，尚未设置 B 点" }
        return "未设置循环范围"
    }

    func applyLoopIfReady() -> Bool {
        if let a = loopStartTick, let b = loopEndTick, b > a + 4 {
            let scene = scoreView.scene
            let s = scene?.seconds(forTick: a) ?? 0
            let e = scene?.seconds(forTick: b) ?? 0
            guard e > s + 0.05 else {
                engine.setLoop(start: nil, end: nil)
                return false
            }
            engine.setLoop(start: s, end: e)
            scoreView.setSelection((a, b))
            renderOpts.selection = (a, b)
            if engine.isPlaying {
                let ct = engine.currentTime
                if ct < s || ct >= e - 0.02 {
                    engine.seek(to: s)
                    scoreView.updateCursor(tick: a, follow: true)
                    refreshProgressForce()
                }
            }
            refreshToolStates()
            return true
        }
        engine.setLoop(start: nil, end: nil)
        scoreView.setSelection(nil)
        renderOpts.selection = nil
        refreshToolStates()
        return false
    }

    func loopDidChange() {
        _ = applyLoopIfReady()
        refreshToolStates()
        if panelKind == .ab || panelKind == .phrase { refreshPanelSoon() }
    }

    func clearLoop() {
        cancelPicking()
        loopStartTick = nil
        loopEndTick = nil
        loopIsPhrase = false
        phraseLoopName = ""
        engine.setLoop(start: nil, end: nil)
        scoreView.setSelection(nil)
        renderOpts.selection = nil
        refreshToolStates()
        if panelKind == .ab || panelKind == .phrase { refreshPanelSoon() }
    }

    func startPicking(_ target: String) {
        closePanel()
        pickTarget = target
        scoreView.pickingTick = true
        if target == "B" && loopStartTick == nil {
            pickTarget = "A"
            pickLabel.text = "请点击谱面设置 A 点（起点）"
        } else if target == "A" {
            pickLabel.text = "请点击谱面设置 A 点（起点）"
        } else {
            pickLabel.text = "请点击谱面设置 B 点（终点）"
        }
        pickBar.isHidden = false
        view.bringSubviewToFront(pickBar)
    }

    func cancelPicking() {
        pickTarget = nil
        if scoreView.pickingTick { scoreView.pickingTick = false }
        if !pickBar.isHidden { pickBar.isHidden = true }
    }

    func handlePickedTick(_ tick: Double) {
        guard let target = pickTarget else { return }
        cancelCountIn()
        if target == "A" {
            loopStartTick = tick
            if let e = loopEndTick, e <= tick + 4 { loopEndTick = nil }
            loopIsPhrase = false
            phraseLoopName = ""
            if loopEndTick != nil {
                cancelPicking()
                loopDidChange()
                YBToast("已设置循环：A \(tickSummary(tick)) → B \(tickSummary(loopEndTick ?? tick))", in: view)
            } else {
                pickTarget = "B"
                pickLabel.text = "A 点已设置（\(tickSummary(tick))）· 请继续点击谱面设置 B 点"
                refreshToolStates()
            }
            return
        }
        if loopStartTick == nil {
            loopStartTick = tick
            loopEndTick = nil
            loopIsPhrase = false
            phraseLoopName = ""
            pickTarget = "B"
            pickLabel.text = "A 点已设置（\(tickSummary(tick))）· 请继续点击谱面设置 B 点"
            return
        }
        if let a = loopStartTick, tick <= a + 4 {
            YBToast("B 点需在 A 点之后，请重新点击谱面", in: view)
            return
        }
        loopEndTick = tick
        loopIsPhrase = false
        phraseLoopName = ""
        cancelPicking()
        loopDidChange()
        YBToast("已设置循环：A \(tickSummary(loopStartTick ?? 0)) → B \(tickSummary(tick))", in: view)
    }

    func abPanel() -> [UIView] {
        var views: [UIView] = []
        views.append(panelCard([YBPanelSection("当前循环"), panelNote(loopSummary())], spacing: 6))

        let setA = YBTextButton("将当前播放位置设为 A 点", tint: YBTheme.ink, bg: YBTheme.surface, height: 40) { [weak self] in
            guard let self = self else { return }
            self.cancelCountIn()
            let t = self.engine.currentTick
            self.loopStartTick = t
            if let e = self.loopEndTick, e <= t + 4 { self.loopEndTick = nil }
            self.loopIsPhrase = false
            self.phraseLoopName = ""
            self.loopDidChange()
            YBToast("A 点已设置：" + self.tickSummary(t), in: self.view)
        }
        let setB = YBTextButton("将当前播放位置设为 B 点", tint: YBTheme.ink, bg: YBTheme.surface, height: 40) { [weak self] in
            guard let self = self else { return }
            guard let a = self.loopStartTick else { YBToast("请先设置 A 点", in: self.view); return }
            let t = self.engine.currentTick
            guard t > a + 4 else { YBToast("B 点需在 A 点之后", in: self.view); return }
            self.loopEndTick = t
            self.loopIsPhrase = false
            self.phraseLoopName = ""
            self.loopDidChange()
            YBToast("B 点已设置：" + self.tickSummary(t), in: self.view)
        }
        let pickA = YBTextButton("在谱面上点选 A 点", tint: YBTheme.ink, bg: YBTheme.surface, height: 40) { [weak self] in
            self?.startPicking("A")
        }
        let pickB = YBTextButton("在谱面上点选 B 点", tint: YBTheme.ink, bg: YBTheme.surface, height: 40) { [weak self] in
            self?.startPicking("B")
        }
        views.append(panelCard([setA, setB, pickA, pickB], spacing: 8))

        let clear = YBTextButton("清除循环", tint: YBTheme.danger, bg: YBTheme.surface, height: 40) { [weak self] in
            guard let self = self else { return }
            self.clearLoop()
            YBToast("已清除循环", in: self.view)
        }
        views.append(clear)
        views.append(panelNote("可按当前播放位置设置 A/B 点，也可以在谱面上点选小节：A 为起点，B 为终点（B 点所在小节结束处或所选小节起点，以点选位置为准）。"))
        return views
    }

    // MARK: 乐句循环

    func phraseIndex(atTick tick: Double) -> Int? {
        guard let scene = scoreView.scene else { return nil }
        for (i, p) in bundle.phrases.enumerated() {
            let sM = max(0, p.startMeasure - 1)
            let eM = max(sM, p.endMeasure - 1)
            guard let sr = scene.tickRange(forMeasure: sM) else { continue }
            let end: Double
            if let er = scene.tickRange(forMeasure: eM + 1) { end = er.start }
            else if let er = scene.tickRange(forMeasure: eM) { end = er.end }
            else { end = sr.end }
            if tick >= sr.start - 1 && tick < end { return i }
        }
        return nil
    }

    func setPhraseLoop(_ p: Phrase, toast: Bool) {
        guard let scene = scoreView.scene else {
            YBToast("谱面尚未加载完成", in: view)
            return
        }
        let sM = max(0, p.startMeasure - 1)
        let eM = max(sM, p.endMeasure - 1)
        guard let sr = scene.tickRange(forMeasure: sM) else {
            YBToast("无法定位该乐句", in: view)
            return
        }
        let endTick: Double
        if let er = scene.tickRange(forMeasure: eM + 1) { endTick = er.start }
        else if let er = scene.tickRange(forMeasure: eM) { endTick = er.end }
        else { endTick = sr.end }
        guard endTick > sr.start + 4 else {
            YBToast("该乐句范围无效", in: view)
            return
        }
        loopStartTick = sr.start
        loopEndTick = endTick
        loopIsPhrase = true
        phraseLoopName = p.name.isEmpty ? "乐句 \(p.startMeasure)–\(p.endMeasure)" : p.name
        settings.autoLoopPhrase = true
        if applyLoopIfReady() && toast {
            YBToast("已循环「\(phraseLoopName)」", in: view)
        }
        refreshToolStates()
        if panelKind == .phrase || panelKind == .ab { refreshPanelSoon() }
    }

    func phrasePanel() -> [UIView] {
        var views: [UIView] = []
        let auto = YBToggleRow(title: "自动循环当前乐句", isOn: settings.autoLoopPhrase) { [weak self] on in
            guard let self = self else { return }
            self.settings.autoLoopPhrase = on
            if on {
                if !self.bundle.phrases.isEmpty {
                    if let cur = self.phraseIndex(atTick: self.engine.currentTick) {
                        self.setPhraseLoop(self.bundle.phrases[cur], toast: true)
                    } else {
                        self.setPhraseLoop(self.bundle.phrases[0], toast: true)
                    }
                } else {
                    YBToast("当前曲谱未提供乐句信息", in: self.view)
                }
            } else if self.loopIsPhrase {
                self.clearLoop()
                YBToast("已关闭自动乐句循环", in: self.view)
            }
            self.refreshPanelSoon()
        }
        views.append(panelCard([auto], spacing: 4))

        if bundle.phrases.isEmpty {
            views.append(panelNote("当前曲谱未提供乐句信息（phrase.json），可使用 AB 循环自行选段。"))
        } else {
            var rows: [UIView] = []
            for (i, p) in bundle.phrases.enumerated() {
                let nm = p.name.isEmpty ? "乐句 \(i + 1)" : p.name
                let active = loopIsPhrase && (phraseLoopName == nm || phraseLoopName == "乐句 \(p.startMeasure)–\(p.endMeasure)")
                let row = YBListRow(icon: active ? "checkmark.circle.fill" : "music.note.list",
                                    title: "\(nm)（第 \(p.startMeasure)–\(p.endMeasure) 小节）",
                                    iconColor: active ? YBTheme.signal : YBTheme.ink2)
                row.onTap = { [weak self] in
                    self?.setPhraseLoop(p, toast: true)
                }
                rows.append(row)
            }
            views.append(YBCardList(rows))
        }

        if loopIsPhrase {
            let clear = YBTextButton("清除乐句循环", tint: YBTheme.danger, bg: YBTheme.surface, height: 40) { [weak self] in
                guard let self = self else { return }
                self.clearLoop()
                YBToast("已清除循环", in: self.view)
            }
            views.append(clear)
        }
        views.append(panelNote("乐句来自曲谱的 phrase.json。开启自动循环或点击某个乐句后，播放到乐句结尾会自动回到乐句开头。"))
        return views
    }

    // MARK: 节拍器与预备拍

    func metronomePanel() -> [UIView] {
        var views: [UIView] = []
        let onRow = YBToggleRow(title: "节拍器", isOn: settings.metronomeOn) { [weak self] on in
            guard let self = self else { return }
            self.settings.metronomeOn = on
            self.engine.metronomeOn = on
            self.refreshToolStates()
            YBToast(on ? "节拍器已开启" : "节拍器已关闭", in: self.view)
        }
        let countRow = YBToggleRow(title: "播放前预备拍", isOn: settings.countIn) { [weak self] on in
            self?.settings.countIn = on
        }
        views.append(panelCard([onRow, countRow], spacing: 4))

        let soundTitles = ["经典滴答", "轻柔"]
        let soundIdx = max(0, min(soundTitles.count - 1, settings.metronomeSound))
        let soundGroup = YBChipGroup(titles: soundTitles, selected: soundIdx)
        soundGroup.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.settings.metronomeSound = i
            self.engine.metronomeSound = i
        }
        let vol = YBSliderRow(title: "节拍器音量", min: 0, max: 1, value: Float(settings.metronomeVolume), step: 0.05) { v in
            String(format: "%.0f%%", v * 100)
        }
        vol.onChange = { [weak self] v in
            guard let self = self else { return }
            self.settings.metronomeVolume = CGFloat(v)
            self.engine.metronomeVolume = v
        }
        views.append(panelCard([YBPanelSection("节拍器音色"), soundGroup, vol], spacing: 8))

        let test = YBTextButton("试听预备拍（4 拍）", tint: YBTheme.ink, bg: YBTheme.surface, height: 40) { [weak self] in
            guard let self = self else { return }
            self.cancelCountIn()
            self.startCountIn { }
        }
        views.append(test)
        views.append(panelNote("节拍器在播放时按拍号发声；预备拍在开启「播放前预备拍」后，从头开始播放时先倒数，再进入演奏。"))
        return views
    }

    // MARK: 调音器面板

    func tunerPanel() -> [UIView] {
        var views: [UIView] = []
        let tv = TunerView()
        tunerPanelView = tv
        let statusText = tunerStatus.isEmpty ? (tunerActive ? "请对着麦克风演奏一个音…" : "调音器未启动") : tunerStatus
        tv.setStatus(statusText)
        views.append(panelCard([tv], spacing: 0))

        if tunerActive {
            let stopBtn = YBTextButton("退出调音", tint: YBTheme.danger, bg: YBTheme.surface, height: 40) { [weak self] in
                guard let self = self else { return }
                self.stopTuner()
                self.refreshPanelSoon()
                YBToast("已退出调音器", in: self.view)
            }
            views.append(stopBtn)
        } else {
            let startBtn = YBTextButton("启动调音器", tint: YBTheme.onSignal, bg: YBTheme.signal, height: 40) { [weak self] in
                guard let self = self else { return }
                self.startTuner()
                self.refreshPanelSoon()
            }
            views.append(startBtn)
        }
        views.append(panelNote("调音时使用麦克风拾音并显示音名与音分偏差；退出调音后恢复播放。"))
        return views
    }

    // MARK: 缩放

    func zoomPanel() -> [UIView] {
        var views: [UIView] = []
        let fmt: (Float) -> String = { String(format: "%.0f%%", $0 * 100) }
        let row = YBSliderRow(title: "谱面缩放", min: 0.7, max: 2.4, value: Float(zoomLevel), step: 0.05, format: fmt)
        row.onChange = { [weak self] v in
            guard let self = self else { return }
            let z = max(self.scoreView.minZoom, min(self.scoreView.maxZoom, CGFloat(v)))
            self.scoreView.setZoom(z)
            self.zoomLevel = self.scoreView.opts.zoom
            self.refreshToolStates()
        }
        views.append(panelCard([row]))

        let presets: [CGFloat] = [1.0, 1.25, 1.5, 2.0]
        let titles = ["适应宽度", "125%", "150%", "200%"]
        var sel = -1
        for (i, v) in presets.enumerated() where abs(zoomLevel - v) < 0.02 { sel = i }
        let group = YBChipGroup(titles: titles, selected: sel)
        group.onSelect = { [weak self] i in
            guard let self = self else { return }
            let z = max(self.scoreView.minZoom, min(self.scoreView.maxZoom, presets[i]))
            self.scoreView.setZoom(z)
            self.zoomLevel = self.scoreView.opts.zoom
            row.setValue(Float(self.zoomLevel))
            self.refreshToolStates()
            self.refreshPanelSoon()
        }
        views.append(group)
        views.append(panelNote("也可以直接在谱面上双指捏合缩放；缩放范围为 70%–240%。"))
        return views
    }
}
