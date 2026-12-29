import Foundation
import AVFoundation
import QuartzCore

/// 曲谱音频引擎：
/// - 每个 MIDI 轨道一个 AVAudioUnitSampler（SoundFont 音色）
/// - 伴奏 / 原唱 / 唱谱（AVAudioPlayerNode + AVAudioUnitTimePitch，变速不变调、变调）
/// - 节拍器（tick/tack 采样）、AB/乐句循环、分手、声部静音、各轨音量
/// - 以主机时钟为主时间线（原速秒），主线程 8ms 定时器调度
final class ScoreAudioEngine {

    enum BackingMode: String {
        case none, accompaniment, vocal, sing
    }

    struct ActiveNote {
        var end: Double
        var midi: Int
        var track: Int
    }

    let doc: ScoreDoc
    let midi: MidiDoc
    let playDir: URL
    private(set) var accDir: URL?
    private(set) var singDir: URL?
    private(set) var accInfo: AccompanimentConfig
    private(set) var accExists: Bool
    private(set) var accVocalExists: Bool
    private(set) var singExists: Bool
    private(set) var prelude: Double

    private let engine = AVAudioEngine()
    private let backingPlayer = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private var samplers: [Int: AVAudioUnitSampler] = [:]
    private var trackPrograms: [Int] = []
    private var samplerTrackForNote: [Int: Int] = [:]
    private var backingConnectedFormat: AVAudioFormat?
    private var currentBackingFile: AVAudioFile?
    private var engineReady = false
    private var soundBankLoaded = false

    private(set) var isPrepared = false
    private(set) var isPlaying = false
    private(set) var duration: Double = 0
    private var pausedTime: Double = 0
    private var anchorScore: Double = 0
    private var anchorHost: CFTimeInterval = 0

    var rate: Double = 1.0
    var transposeSemi: Int = 0 { didSet { applyPitchAndRate() } }
    var audioOctave: Int = 0 { didSet { applyPitchAndRate() } }
    var handMode: String = "both"
    var soloPart: Int? = nil
    /// 静音自动播放的旋律音符（AI 陪练只保留伴奏/节拍器与键盘点击音）
    var melodyMuted = false
    var mutedParts = Set<Int>()
    var mutedTracks = Set<Int>()
    private(set) var trackVolumes: [Int: Float] = [:]
    private(set) var backingMode: BackingMode = .accompaniment
    var backingVolume: Float = 0.95 { didSet { backingPlayer.volume = backingVolume } }

    var metronomeOn = false
    var metronomeSound = 0
    var metronomeVolume: Float = 0.8

    var loopRange: (start: Double, end: Double)? = nil

    private(set) var playableNotes: [PlaybackNote] = []
    private(set) var beats: [(sec: Double, strong: Bool)] = []
    private var nextNoteIndex = 0
    private var nextBeatIndex = 0
    private var activeNotes: [ActiveNote] = []
    private var timer: Timer?
    private var tickPlayers: [AVAudioPlayer] = []
    private var tickIndex = 0

    var onFinished: (() -> Void)?
    var onLoopJump: (() -> Void)?

    // MARK: - 初始化
    init(doc: ScoreDoc, midi: MidiDoc, playDir: URL, accDir: URL?, singDir: URL?) {
        self.doc = doc
        self.midi = midi
        self.playDir = playDir
        self.accDir = accDir
        self.singDir = singDir

        let fm = FileManager.default
        var info = AccompanimentConfig()
        for dir in [accDir, playDir].compactMap({ $0 }) {
            if let d = try? Data(contentsOf: dir.appendingPathComponent("accompaniment.json")) {
                info = AccompanimentConfig.parse(d)
                break
            }
        }
        self.accInfo = info
        self.prelude = max(0, info.prelude)
        self.accExists = accDir.map { fm.fileExists(atPath: $0.appendingPathComponent("accompaniment.mp3").path) } ?? false
        self.accVocalExists = accDir.map { fm.fileExists(atPath: $0.appendingPathComponent("accompanimentVocal.mp3").path) } ?? false
        self.singExists = singDir.map { fm.fileExists(atPath: $0.appendingPathComponent("singRight.mp3").path) } ?? false

        let scoreDur = midi.totalTicks > 0 ? midi.tempoMap.seconds(atTick: Double(midi.totalTicks)) : 0
        self.duration = max(scoreDur, 0.5) + 0.4

        // 可播放音符
        self.playableNotes = midi.notes.sorted { $0.startSec < $1.startSec }
        // 轨道 -> 乐器映射（程序号）
        let nTracks = max(1, midi.tracks.count)
        trackPrograms = Array(repeating: 0, count: nTracks)
        for i in 0..<nTracks { trackPrograms[i] = midi.tracks[i].program }
        // 拍点
        buildBeats()
    }

    deinit {
        timer?.invalidate()
        engine.stop()
    }

    private func buildBeats() {
        var list: [(Double, Bool)] = []
        let sorted = midi.measures.values.sorted { $0.startTick < $1.startTick }
        for (i, m) in sorted.enumerated() {
            let info: MidiMeasureInfo = i < midi.measureInfos.count ? midi.measureInfos[i] : MidiMeasureInfo(beats: midi.beats, number: "", fifths: 0, beatUnit: midi.beatsUnit)
            let per = max(1, min(16, info.beats))
            let unit = max(1, info.beatUnit)
            let beatTicks = Double(480 * 4) / Double(unit)
            for b in 0..<per {
                let tk = Double(m.startTick) + Double(b) * beatTicks
                list.append((midi.tempoMap.seconds(atTick: tk), b == 0))
            }
            if m.duration <= 0 { continue }
        }
        var uniq: [(sec: Double, strong: Bool)] = []
        var lastTickKey = -1.0
        for (s, strong) in list.sorted(by: { $0.0 < $1.0 }) {
            if abs(s - lastTickKey) < 0.0005 { continue }
            lastTickKey = s
            uniq.append((s, strong))
        }
        beats = uniq
    }

    // MARK: - 准备
    func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        AudioSessionManager.setPlaybackCategory()

        // 1. 采样器
        let sfName = SettingsStore.shared.soundfont == 1 ? "Yamaha-Grand-Lite-v2.0" : "TimGM_CN_v04"
        let sfURL = resourceURL(sfName, "sf2", subdir: "audio")
        let usedTracks = Array(Set(playableNotes.map { $0.track })).sorted()
        for t in usedTracks {
            let s = AVAudioUnitSampler()
            engine.attach(s)
            engine.connect(s, to: engine.mainMixerNode, format: nil)
            samplers[t] = s
            samplerTrackForNote[t] = t
            trackVolumes[t] = trackVolumes[t] ?? 1.0
        }
        if let sf = sfURL {
            var anyLoaded = false
            for (t, s) in samplers {
                let prog = t < trackPrograms.count ? trackPrograms[t] : 0
                if loadBank(s, sf: sf, program: prog, channelPercussion: isPercussionTrack(t)) {
                    anyLoaded = true
                } else if loadBank(s, sf: sf, program: 0, channelPercussion: false) {
                    anyLoaded = true
                }
            }
            soundBankLoaded = anyLoaded
        }
        // 空曲（没有音符）时也建一个采样器供点击试听
        if samplers.isEmpty {
            let s = AVAudioUnitSampler()
            engine.attach(s)
            engine.connect(s, to: engine.mainMixerNode, format: nil)
            samplers[0] = s
            if let sf = sfURL { _ = loadBank(s, sf: sf, program: 0, channelPercussion: false) }
        }

        // 2. 伴奏链
        engine.attach(backingPlayer)
        engine.attach(timePitch)
        engine.connect(backingPlayer, to: timePitch, format: nil)
        engine.connect(timePitch, to: engine.mainMixerNode, format: nil)
        timePitch.overlap = 8.0
        backingPlayer.volume = backingVolume
        applyPitchAndRate()
        applyAllTrackVolumes()

        // 3. 节拍器声音
        loadMetronomeSounds()

        // 4. 启动引擎
        engine.prepare()
        do {
            try engine.start()
            engineReady = true
        } catch {
            engineReady = false
        }
    }

    private func isPercussionTrack(_ t: Int) -> Bool {
        return t < midi.tracks.count && midi.tracks[t].channel == 9
    }

    private func resourceURL(_ name: String, _ ext: String, subdir: String? = nil) -> URL? {
        if let u = Bundle.main.url(forResource: name, withExtension: ext) { return u }
        if let sd = subdir, let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: sd) { return u }
        return nil
    }

    private func loadBank(_ sampler: AVAudioUnitSampler, sf: URL, program: Int, channelPercussion: Bool) -> Bool {
        let p = UInt8(max(0, min(127, program)))
        let msb: UInt8 = channelPercussion ? 120 : UInt8(kAUSampler_DefaultMelodicBankMSB)
        let lsb: UInt8 = UInt8(kAUSampler_DefaultBankLSB)
        do {
            try sampler.loadSoundBankInstrument(at: sf, program: p, bankMSB: msb, bankLSB: lsb)
            return true
        } catch {
            do {
                try sampler.loadSoundBankInstrument(at: sf, program: p, bankMSB: 0, bankLSB: 0)
                return true
            } catch {
                return false
            }
        }
    }

    private func loadMetronomeSounds() {
        for (i, name) in ["tick", "tack"].enumerated() {
            guard let u = resourceURL(name, "mp3", subdir: "audio"), let p = try? AVAudioPlayer(contentsOf: u) else { continue }
            p.prepareToPlay()
            p.volume = metronomeVolume
            if i == 0 { tickPlayers.append(p) } else { tickPlayers.append(p) }
        }
    }

    /// 音频会话被切换（如调音器/AI 陪练使用录音类别）后重新启动引擎
    func ensureRunning() {
        guard isPrepared else { return }
        if !engine.isRunning {
            do {
                try engine.start()
                engineReady = true
            } catch {
                engineReady = false
            }
        }
    }

    // MARK: - 时间线
    var currentTime: Double {
        if isPlaying {
            let t = anchorScore + (CACurrentMediaTime() - anchorHost) * rate
            return max(0, min(duration, t))
        }
        return pausedTime
    }

    var currentTick: Double {
        return midi.tempoMap.tick(atSeconds: currentTime)
    }

    // MARK: - 播放控制
    func play(from time: Double? = nil) {
        prepare()
        ensureRunning()
        var t = time ?? pausedTime
        if let tm = time { t = tm }
        if t >= duration - 0.05 { t = 0 }
        t = max(0, min(duration, t))
        pausedTime = t
        anchorScore = t
        anchorHost = CACurrentMediaTime()
        isPlaying = true
        stopAllActive()
        resetScheduleIndices(at: t)
        startBacking(at: t)
        startTimer()
    }

    func pause() {
        guard isPlaying else { return }
        let t = currentTime
        isPlaying = false
        pausedTime = t
        stopTimer()
        stopAllActive()
        backingPlayer.stop()
    }

    func stop() {
        isPlaying = false
        pausedTime = 0
        stopTimer()
        stopAllActive()
        backingPlayer.stop()
    }

    func seek(to time: Double) {
        let t = max(0, min(duration, time))
        pausedTime = t
        guard isPlaying else { return }
        anchorScore = t
        anchorHost = CACurrentMediaTime()
        stopAllActive()
        resetScheduleIndices(at: t)
        startBacking(at: t)
    }

    private func resetScheduleIndices(at t: Double) {
        // 二分找第一个 startSec >= t 的音符
        var lo = 0, hi = playableNotes.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if playableNotes[mid].startSec < t - 0.004 { lo = mid + 1 } else { hi = mid }
        }
        nextNoteIndex = lo
        var blo = 0, bhi = beats.count
        while blo < bhi {
            let mid = (blo + bhi) / 2
            if beats[mid].sec < t - 0.004 { blo = mid + 1 } else { bhi = mid }
        }
        nextBeatIndex = blo
    }

    private func startTimer() {
        timer?.invalidate()
        let tm = Timer(timeInterval: 0.008, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(tm, forMode: .common)
        timer = tm
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func stopAllActive() {
        for a in activeNotes {
            samplers[a.track]?.stopNote(UInt8(max(0, min(127, a.midi))), onChannel: 0)
        }
        activeNotes.removeAll()
    }

    private func finish() {
        isPlaying = false
        pausedTime = duration
        stopTimer()
        stopAllActive()
        backingPlayer.stop()
        onFinished?()
    }

    private func tick() {
        guard isPlaying else { return }
        let now = currentTime
        // 循环
        if let lr = loopRange, lr.end > lr.start + 0.08, now >= lr.end - 0.012 {
            let target = lr.start
            anchorScore = target
            anchorHost = CACurrentMediaTime()
            stopAllActive()
            resetScheduleIndices(at: target)
            startBacking(at: target)
            onLoopJump?()
            return
        }
        if now >= duration - 0.004 {
            finish()
            return
        }
        // 音符结束
        if !activeNotes.isEmpty {
            var remain: [ActiveNote] = []
            for a in activeNotes {
                if a.end <= now {
                    samplers[a.track]?.stopNote(UInt8(max(0, min(127, a.midi))), onChannel: 0)
                } else {
                    remain.append(a)
                }
            }
            activeNotes = remain
        }
        // 音符触发（稍微提前 4ms 触发以抵消定时器抖动，但持续时长仍按原谱）
        let horizon = now + 0.006
        while nextNoteIndex < playableNotes.count && playableNotes[nextNoteIndex].startSec <= horizon {
            let n = playableNotes[nextNoteIndex]
            nextNoteIndex += 1
            if n.startSec < now - 0.15 { continue }
            if !shouldPlay(n) { continue }
            let track = samplerFor(n)
            guard let sampler = samplers[track] else { continue }
            let m = max(0, min(127, n.midi + transposeSemi + audioOctave * 12))
            let vel = max(1, min(127, n.velocity))
            sampler.startNote(UInt8(m), withVelocity: UInt8(vel), onChannel: 0)
            activeNotes.append(ActiveNote(end: n.endSec, midi: m, track: track))
        }
        // 节拍器
        if metronomeOn {
            while nextBeatIndex < beats.count && beats[nextBeatIndex].sec <= horizon {
                let b = beats[nextBeatIndex]
                nextBeatIndex += 1
                if b.sec < now - 0.15 { continue }
                playClick(strong: b.strong)
            }
        }
    }

    private func shouldPlay(_ n: PlaybackNote) -> Bool {
        if melodyMuted { return false }
        if mutedTracks.contains(n.track) { return false }
        if mutedParts.contains(n.part) { return false }
        if let sp = soloPart, sp != n.part { return false }
        if handMode == "right" || handMode == "left" {
            let rh = midi.rightHandTrack
            let lh = midi.leftHandTrack
            if rh != lh {
                let target = handMode == "right" ? rh : lh
                if n.track != target { return false }
            }
        }
        return true
    }

    private func samplerFor(_ n: PlaybackNote) -> Int {
        if samplers[n.track] != nil { return n.track }
        if samplers[n.part] != nil { return n.part }
        if samplers[0] != nil { return 0 }
        return n.track
    }

    func playClick(strong: Bool) {
        guard !tickPlayers.isEmpty else { return }
        let p = tickPlayers[0]
        let q = tickPlayers.count > 1 ? tickPlayers[1] : tickPlayers[0]
        let player = strong ? p : q
        player.volume = metronomeVolume
        player.currentTime = 0
        player.play()
    }

    /// 倒计时节拍声（不受 metronomeOn 影响）
    func countClick(strong: Bool) {
        playClick(strong: strong)
    }

    // MARK: - 伴奏
    private func backingURL(for mode: BackingMode) -> URL? {
        switch mode {
        case .none: return nil
        case .accompaniment:
            guard let d = accDir else { return nil }
            let u = d.appendingPathComponent("accompaniment.mp3")
            return FileManager.default.fileExists(atPath: u.path) ? u : nil
        case .vocal:
            guard let d = accDir else { return nil }
            let u = d.appendingPathComponent("accompanimentVocal.mp3")
            return FileManager.default.fileExists(atPath: u.path) ? u : nil
        case .sing:
            guard let d = singDir else { return nil }
            let u = d.appendingPathComponent("singRight.mp3")
            return FileManager.default.fileExists(atPath: u.path) ? u : nil
        }
    }

    private func startBacking(at t: Double) {
        guard engineReady else { return }
        backingPlayer.stop()
        guard let url = backingURL(for: backingMode), let file = try? AVAudioFile(forReading: url) else {
            currentBackingFile = nil
            return
        }
        currentBackingFile = file
        let fmt = file.processingFormat
        if backingConnectedFormat?.sampleRate != fmt.sampleRate || backingConnectedFormat?.channelCount != fmt.channelCount {
            engine.disconnectNodeOutput(backingPlayer)
            engine.connect(backingPlayer, to: timePitch, format: fmt)
            backingConnectedFormat = fmt
        }
        if !engine.isRunning {
            do { try engine.start(); engineReady = true } catch { engineReady = false; return }
        }
        let sr = fmt.sampleRate
        let offset = backingMode == .sing ? t : t + prelude
        let startFrame = AVAudioFramePosition(max(0, offset * sr))
        let total = file.length
        if startFrame >= total { return }
        let count = AVAudioFrameCount(total - startFrame)
        backingPlayer.scheduleSegment(file, startingFrame: startFrame, frameCount: count, at: nil, completionHandler: nil)
        backingPlayer.volume = backingVolume
        backingPlayer.play()
    }

    func setBacking(_ mode: BackingMode) {
        backingMode = mode
        guard isPlaying else { return }
        startBacking(at: currentTime)
    }

    /// 重新加载当前伴奏（例如刚下载完伴奏包）
    func refreshBacking() {
        guard isPlaying else { return }
        startBacking(at: currentTime)
    }

    /// 伴奏/唱谱包下载完成后刷新目录与可用状态
    func updateDirs(accDir: URL?, singDir: URL?) {
        self.accDir = accDir
        self.singDir = singDir
        let fm = FileManager.default
        accExists = accDir.map { fm.fileExists(atPath: $0.appendingPathComponent("accompaniment.mp3").path) } ?? false
        accVocalExists = accDir.map { fm.fileExists(atPath: $0.appendingPathComponent("accompanimentVocal.mp3").path) } ?? false
        singExists = singDir.map { fm.fileExists(atPath: $0.appendingPathComponent("singRight.mp3").path) } ?? false
        for dir in [accDir, playDir].compactMap({ $0 }) {
            if let d = try? Data(contentsOf: dir.appendingPathComponent("accompaniment.json")) {
                let info = AccompanimentConfig.parse(d)
                accInfo = info
                prelude = max(0, info.prelude)
                break
            }
        }
        refreshBacking()
    }

    // MARK: - 参数
    func setRate(_ r: Double) {
        let clamped = max(0.25, min(2.0, r))
        guard abs(clamped - rate) > 0.0001 else { return }
        if isPlaying {
            let t = currentTime
            anchorScore = t
            anchorHost = CACurrentMediaTime()
        }
        rate = clamped
        applyPitchAndRate()
    }

    private func applyPitchAndRate() {
        timePitch.rate = Float(rate)
        let semis = max(-36, min(36, transposeSemi + audioOctave * 12))
        timePitch.pitch = Float(semis * 100)
    }

    func setTranspose(_ s: Int) {
        transposeSemi = max(-12, min(12, s))
    }

    func setAudioOctave(_ o: Int) {
        audioOctave = max(-2, min(2, o))
    }

    func setTrackVolume(_ track: Int, _ v: Float) {
        trackVolumes[track] = max(0, min(1.5, v))
        applyTrackVolume(track)
    }

    func trackVolume(_ track: Int) -> Float {
        return trackVolumes[track] ?? 1.0
    }

    func setTrackMuted(_ track: Int, _ muted: Bool) {
        if muted { mutedTracks.insert(track) } else { mutedTracks.remove(track) }
        applyTrackVolume(track)
    }

    private func applyTrackVolume(_ track: Int) {
        var v = trackVolumes[track] ?? 1.0
        if mutedTracks.contains(track) { v = 0 }
        samplers[track]?.volume = v
    }

    private func applyAllTrackVolumes() {
        for (t, _) in samplers { applyTrackVolume(t) }
    }

    func setPartMuted(_ part: Int, _ muted: Bool) {
        if muted { mutedParts.insert(part) } else { mutedParts.remove(part) }
    }

    func setSoloPart(_ part: Int?) {
        soloPart = part
    }

    func setHandMode(_ mode: String) {
        handMode = mode
    }

    func setLoop(start: Double?, end: Double?) {
        if let s = start, let e = end, e > s {
            loopRange = (max(0, s), min(e, duration))
        } else {
            loopRange = nil
        }
    }

    /// 试听/键盘点击：用 track 0 的音色立即发声
    func playNote(midiNote: Int, track: Int? = nil, velocity: UInt8 = 96, duration: TimeInterval = 0.5) {
        prepare()
        let t = track.flatMap { samplers[$0] != nil ? $0 : nil } ?? (samplers[0] != nil ? 0 : (samplers.keys.sorted().first ?? 0))
        guard let s = samplers[t] else { return }
        let m = max(0, min(127, midiNote + transposeSemi + audioOctave * 12))
        s.startNote(UInt8(m), withVelocity: velocity, onChannel: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak s] in
            s?.stopNote(UInt8(m), onChannel: 0)
        }
    }

    /// 直接播放 PCM 采样（给 AI 陪练键盘或调音试听用）
    func stopAllNotes() {
        stopAllActive()
    }
}
