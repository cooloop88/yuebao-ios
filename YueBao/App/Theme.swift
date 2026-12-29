import UIKit

// MARK: - Arke 设计规范（iOS 触控适配版）
// 颜色取自 arke 仓库 crates/ui/src/theme.rs 的 LIGHT / DARK 调色板：
//   LIGHT: ground #f3f3f3  surface #fbfbfb  overlay #ffffff  ink #1b1b1b  signal #c2410c  danger #c4314b
//   DARK : ground #101012  surface #18191b  overlay #222326  ink #cdd0d5  signal #fb923c
// 圆角 4 / 8 / 12，字阶 11–24，桌面 24–32 的控件高度按 iOS 触控规范放大到 32–44。
enum YBTheme {
    static let ground = UIColor.dynamic(light: 0xf3f3f3, dark: 0x101012)
    static let surface = UIColor.dynamic(light: 0xfbfbfb, dark: 0x18191b)
    static let overlay = UIColor.dynamic(light: 0xffffff, dark: 0x222326)
    static let ink = UIColor.dynamic(light: 0x1b1b1b, dark: 0xcdd0d5)
    static let ink2 = UIColor.dynamic(light: 0x6b6e76, dark: 0x8d9199)
    static let ink3 = UIColor.dynamic(light: 0x9a9da5, dark: 0x60646c)
    static let line = UIColor.dynamic(light: 0xe4e4e7, dark: 0x2e3035)
    static let lineStrong = UIColor.dynamic(light: 0xcfd0d4, dark: 0x3d4046)
    static let signal = UIColor.dynamic(light: 0xc2410c, dark: 0xfb923c)
    static let onSignal = UIColor.dynamic(light: 0xffffff, dark: 0x1b1005)
    static let signalSoft = UIColor.dynamic(light: 0xfdece3, dark: 0x3a2417)
    static let danger = UIColor.dynamic(light: 0xc4314b, dark: 0xe5647a)
    static let success = UIColor.dynamic(light: 0x2f8a5b, dark: 0x4cc38a)
    static let mask = UIColor.dynamic(light: 0x000000, dark: 0x000000)

    static let radiusS: CGFloat = 4
    static let radiusM: CGFloat = 8
    static let radiusL: CGFloat = 12

    /// 字阶 11 / 12 / 13 / 14 / 16 / 18 / 20 / 24
    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        return UIFont.systemFont(ofSize: size, weight: weight)
    }
    static let f11 = font(11)
    static let f12 = font(12)
    static let f13 = font(13)
    static let f14 = font(14)
    static let f16 = font(16, .medium)
    static let f18 = font(18, .semibold)
    static let f20 = font(20, .semibold)
    static let f24 = font(24, .bold)
    static let mono12 = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    static let mono13 = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
}

extension UIColor {
    convenience init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 {
            s = s.map { "\($0)\($0)" }.joined()
        }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        if s.count == 8 {
            self.init(red: CGFloat((v >> 24) & 0xFF) / 255.0, green: CGFloat((v >> 16) & 0xFF) / 255.0, blue: CGFloat((v >> 8) & 0xFF) / 255.0, alpha: CGFloat(v & 0xFF) / 255.0)
        } else {
            self.init(red: CGFloat((v >> 16) & 0xFF) / 255.0, green: CGFloat((v >> 8) & 0xFF) / 255.0, blue: CGFloat(v & 0xFF) / 255.0, alpha: 1)
        }
    }

    static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
        let l = UIColor.hexValue(light)
        let d = UIColor.hexValue(dark)
        if #available(iOS 13.0, *) {
            return UIColor { trait in trait.userInterfaceStyle == .dark ? d : l }
        }
        return l
    }

    static func hexValue(_ v: UInt32, alpha: CGFloat = 1) -> UIColor {
        return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255.0, green: CGFloat((v >> 8) & 0xFF) / 255.0, blue: CGFloat(v & 0xFF) / 255.0, alpha: alpha)
    }

    var hexString: String {
        let c = resolvedColor(with: Skin.trait)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }

    func resolved() -> UIColor {
        return resolvedColor(with: Skin.trait)
    }
}

// MARK: - 皮肤（深 / 浅色切换，独立于系统设置）
enum Skin {
    static var dark: Bool {
        get { SettingsStore.shared.darkMode }
        set {
            SettingsStore.shared.darkMode = newValue
            apply()
            NotificationCenter.default.post(name: .ybThemeChanged, object: nil)
        }
    }

    static var style: UIUserInterfaceStyle { dark ? .dark : .light }
    static var trait: UITraitCollection { UITraitCollection(userInterfaceStyle: style) }

    static func apply() {
        let style: UIUserInterfaceStyle = dark ? .dark : .light
        if #available(iOS 13.0, *) {
            for scene in UIApplication.shared.connectedScenes {
                if let ws = scene as? UIWindowScene {
                    for w in ws.windows { w.overrideUserInterfaceStyle = style }
                }
            }
            UIApplication.shared.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

// MARK: - 通用 UI 构建辅助
func YBLabel(_ text: String = "", size: CGFloat = 14, weight: UIFont.Weight = .regular, color: UIColor = YBTheme.ink, lines: Int = 1, align: NSTextAlignment = .left) -> UILabel {
    let l = UILabel()
    l.text = text
    l.font = UIFont.systemFont(ofSize: size, weight: weight)
    l.textColor = color
    l.numberOfLines = lines
    l.textAlignment = align
    l.translatesAutoresizingMaskIntoConstraints = false
    return l
}

func YBImage(_ name: String, fallbackSystem: String? = nil, size: CGFloat = 20) -> UIImage? {
    if let img = UIImage(named: name) { return img }
    if let sys = fallbackSystem {
        return UIImage(systemName: sys, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .medium))
    }
    return nil
}

/// 纯文字/图标按钮（触控高度 ≥ 32，默认 36）
func YBMakeButton(title: String? = nil, imageName: String? = nil, systemImage: String? = nil, tint: UIColor = YBTheme.ink, bg: UIColor = .clear, fontSize: CGFloat = 13, height: CGFloat = 34, target: Any?, action: Selector) -> UIButton {
    let b = UIButton(type: .custom)
    b.translatesAutoresizingMaskIntoConstraints = false
    b.titleLabel?.font = UIFont.systemFont(ofSize: fontSize, weight: .medium)
    b.setTitleColor(tint, for: .normal)
    b.setTitleColor(tint.withAlphaComponent(0.45), for: .disabled)
    b.tintColor = tint
    if let t = title { b.setTitle(t, for: .normal) }
    if let imgName = imageName, let img = UIImage(named: imgName) {
        b.setImage(img.withRenderingMode(.alwaysOriginal), for: .normal)
        if title != nil { b.imageEdgeInsets = UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4) }
    } else if let sys = systemImage, let img = UIImage(systemName: sys, withConfiguration: UIImage.SymbolConfiguration(pointSize: fontSize + 2, weight: .medium)) {
        b.setImage(img.withRenderingMode(.alwaysTemplate), for: .normal)
        if title != nil { b.imageEdgeInsets = UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4) }
    }
    b.backgroundColor = bg
    if bg != .clear {
        b.layer.cornerRadius = YBTheme.radiusM
        b.layer.cornerCurve = .continuous
    }
    b.contentEdgeInsets = UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
    b.addTarget(target, action: action, for: .touchUpInside)
    if height > 0 {
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
    }
    return b
}

func YBCard(_ bg: UIColor = YBTheme.surface, radius: CGFloat = YBTheme.radiusL) -> UIView {
    let v = UIView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.backgroundColor = bg
    v.layer.cornerRadius = radius
    v.layer.cornerCurve = .continuous
    return v
}

func YBSeparator() -> UIView {
    let v = UIView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.backgroundColor = YBTheme.line
    v.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale).isActive = true
    return v
}

func YBHStack(_ views: [UIView], spacing: CGFloat = 8, alignment: UIStackView.Alignment = .center, distribution: UIStackView.Distribution = .fill) -> UIStackView {
    let s = UIStackView(arrangedSubviews: views)
    s.translatesAutoresizingMaskIntoConstraints = false
    s.axis = .horizontal
    s.spacing = spacing
    s.alignment = alignment
    s.distribution = distribution
    return s
}

func YBVStack(_ views: [UIView], spacing: CGFloat = 8, alignment: UIStackView.Alignment = .fill, distribution: UIStackView.Distribution = .fill) -> UIStackView {
    let s = UIStackView(arrangedSubviews: views)
    s.translatesAutoresizingMaskIntoConstraints = false
    s.axis = .vertical
    s.spacing = spacing
    s.alignment = alignment
    s.distribution = distribution
    return s
}

func YBSpacer() -> UIView {
    let v = UIView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.setContentHuggingPriority(.init(1), for: .horizontal)
    v.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    return v
}

func YBTimeString(_ seconds: Double) -> String {
    if !seconds.isFinite || seconds < 0 { return "00:00" }
    let s = Int(seconds.rounded(.down))
    return String(format: "%02d:%02d", s / 60, s % 60)
}

func YBToast(_ text: String, in view: UIView? = nil, duration: Double = 1.8) {
    let host: UIView = view ?? {
        if let w = UIApplication.shared.windows.first(where: { $0.isKeyWindow }) { return w }
        return UIView()
    }()
    guard host.bounds.width > 0 else { return }
    let l = YBLabel(text, size: 13, weight: .medium, color: .white, lines: 0, align: .center)
    l.backgroundColor = UIColor(white: 0.08, alpha: 0.88)
    l.layer.cornerRadius = YBTheme.radiusM
    l.layer.cornerCurve = .continuous
    l.clipsToBounds = true
    l.alpha = 0
    host.addSubview(l)
    NSLayoutConstraint.activate([
        l.centerXAnchor.constraint(equalTo: host.centerXAnchor),
        l.bottomAnchor.constraint(equalTo: host.safeAreaLayoutGuide.bottomAnchor, constant: -110),
        l.widthAnchor.constraint(lessThanOrEqualTo: host.widthAnchor, constant: -48)
    ])
    l.text = "  \(text)  "
    UIView.animate(withDuration: 0.18, animations: { l.alpha = 1 }) { _ in
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            UIView.animate(withDuration: 0.25, animations: { l.alpha = 0 }, completion: { _ in l.removeFromSuperview() })
        }
    }
}

// MARK: - 远程图片缓存
final class ImageLoader {
    static let shared = ImageLoader()
    private let cache = NSCache<NSString, UIImage>()
    private var tasks: [String: URLSessionDataTask] = [:]
    private let lock = NSLock()

    func cached(_ url: String) -> UIImage? {
        return cache.object(forKey: url as NSString)
    }

    func load(_ url: String, completion: @escaping (UIImage?) -> Void) {
        if url.isEmpty { completion(nil); return }
        if let img = cache.object(forKey: url as NSString) { completion(img); return }
        DispatchQueue.global(qos: .userInitiated).async {
            self.lock.lock()
            let existing = self.tasks[url]
            self.lock.unlock()
            if existing != nil {
                // 已有请求：稍后重试读取缓存
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.load(url, completion: completion) }
                return
            }
            guard let u = URL(string: url) else { completion(nil); return }
            var req = URLRequest(url: u)
            req.setValue("okhttp/3.12.0", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 30
            let t = URLSession.shared.dataTask(with: req) { data, _, _ in
                self.lock.lock(); self.tasks[url] = nil; self.lock.unlock()
                var img: UIImage? = nil
                if let d = data, let i = UIImage(data: d) {
                    img = i
                    self.cache.setObject(i, forKey: url as NSString)
                }
                DispatchQueue.main.async { completion(img) }
            }
            self.lock.lock(); self.tasks[url] = t; self.lock.unlock()
            t.resume()
        }
    }
}

extension UIImageView {
    func ybSetImage(url: String, placeholder: String? = nil) {
        if let p = placeholder { image = UIImage(named: p) }
        if url.isEmpty { return }
        if let c = ImageLoader.shared.cached(url) { image = c; return }
        let target = url
        ImageLoader.shared.load(target) { [weak self] img in
            if let i = img { self?.image = i }
        }
    }
}
