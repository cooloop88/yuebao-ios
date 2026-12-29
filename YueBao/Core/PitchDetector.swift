import Foundation
import AVFoundation
import Accelerate
import QuartzCore

/// 麦克风音高检测（自相关法 + 抛物线插值），用于调音器与 AI 陪练判定
final class PitchDetector {
    private let engine = AVAudioEngine()
    private(set) var isRunning = false
    private var sampleRate: Double = 44100

    /// 回调频率（Hz，nil 表示静音/无法检测）与音量 RMS
    var onPitch: ((Double?, Double) -> Void)?
    var minFrequency: Double = 55       // A1
    var maxFrequency: Double = 2200     // C#7
    var rmsThreshold: Float = 0.006

    private var lastFreq: Double = 0
    private var sameCount: Int = 0
    private var lastEmitTime: CFTimeInterval = 0

    func start() -> Bool {
        if isRunning { return true }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setActive(true)
        let input = engine.inputNode
        let fmt = input.inputFormat(forBus: 0)
        guard fmt.sampleRate > 0, fmt.channelCount > 0 else { return false }
        sampleRate = fmt.sampleRate
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: fmt) { [weak self] buffer, _ in
            self?.process(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
            isRunning = true
            return true
        } catch {
            input.removeTap(onBus: 0)
            isRunning = false
            return false
        }
    }

    func stop() {
        if isRunning {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            isRunning = false
        }
        lastFreq = 0
        sameCount = 0
    }

    private func process(_ buffer: AVAudioPCMBuffer) {
        guard let ch = buffer.floatChannelData?[0] else { return }
        let n = Int(buffer.frameLength)
        if n < 512 { return }

        // 音量
        var rms: Float = 0
        vDSP_rmsqv(ch, 1, &rms, vDSP_Length(n))
        if rms < rmsThreshold {
            emit(nil, Double(rms))
            return
        }

        let maxLag = min(n - 128, Int(sampleRate / minFrequency))
        let minLag = max(2, Int(sampleRate / maxFrequency))
        if maxLag <= minLag + 2 { return }
        let window = n - maxLag      // 参与比较的窗口长度
        if window < 256 { return }

        var e0: Float = 0
        vDSP_svesq(ch, 1, &e0, vDSP_Length(window))
        if e0 <= 1e-9 { emit(nil, Double(rms)); return }

        var bestK = 0
        var bestR: Float = 0
        var r = [Float](repeating: 0, count: maxLag + 1)
        for k in minLag...maxLag {
            var dot: Float = 0
            vDSP_dotpr(ch, 1, ch + k, 1, &dot, vDSP_Length(window))
            var ek: Float = 0
            vDSP_svesq(ch + k, 1, &ek, vDSP_Length(window))
            let denom = sqrt(max(e0 * ek, 1e-12))
            let v = denom > 0 ? dot / denom : 0
            r[k] = v
            if v > bestR {
                bestR = v
                bestK = k
            }
        }
        if bestR < 0.55 || bestK <= minLag + 1 { emit(nil, Double(rms)); return }

        // 取第一个接近最高值的局部峰（减少低八度误判）
        var k = 0
        let thr = bestR * 0.93
        for i in minLag...maxLag {
            if r[i] >= thr && r[i] >= r[i - 1] * 0.99 && r[i] >= r[i + 1] * 0.99 {
                // 要求是真正的峰且其右侧出现下降（即真正的局部极大）
                if r[i] >= r[i - 1] && r[i] >= r[i + 1] {
                    k = i
                    break
                }
            }
        }
        if k == 0 { k = bestK }
        if k <= minLag || k >= maxLag { emit(nil, Double(rms)); return }

        // 抛物线插值
        let y0 = r[k - 1], y1 = r[k], y2 = r[k + 1]
        let den = y0 - 2 * y1 + y2
        var delta: Float = 0
        if abs(den) > 1e-6 {
            delta = 0.5 * (y0 - y2) / den
        }
        let period = Double(k) + Double(max(-1, min(1, delta)))
        var freq = sampleRate / period
        if !freq.isFinite || freq < minFrequency || freq > maxFrequency { emit(nil, Double(rms)); return }

        // 轻微平滑：连续两次相近才切换，避免八度跳变
        if lastFreq > 0 {
            let diff = abs(1200 * log2(freq / lastFreq))
            if diff < 80 {
                sameCount += 1
                freq = freq * 0.6 + lastFreq * 0.4
            } else {
                sameCount = 0
                if diff > 600 && sameCount < 2 {
                    // 保留一次观察，不立即输出剧烈跳变
                    if diff > 600 { lastFreq = freq; sameCount = 0 }
                }
            }
        }
        lastFreq = freq
        emit(freq, Double(rms))
    }

    private func emit(_ freq: Double?, _ rms: Double) {
        // 限制回调频率约 25Hz
        let now = CACurrentMediaTime()
        if now - lastEmitTime < 0.035 && freq != nil { return }
        lastEmitTime = now
        let f = freq
        DispatchQueue.main.async { [weak self] in
            self?.onPitch?(f, rms)
        }
    }

    static func frequencyToMidi(_ f: Double) -> Double {
        return 69.0 + 12.0 * log2(f / 440.0)
    }

    static let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    static func midiName(_ midi: Int) -> String {
        let n = max(0, min(127, midi))
        return noteNames[n % 12] + "\(n / 12 - 1)"
    }

    static func frequencyName(_ f: Double) -> (name: String, octave: Int, cents: Double) {
        let m = frequencyToMidi(f)
        let nearest = Int(m.rounded())
        let cents = (m - Double(nearest)) * 100
        return (noteNames[((nearest % 12) + 12) % 12], nearest / 12 - 1, cents)
    }
}
