import UIKit

// MARK: - 导航外观
enum YBAppearance {
    static func setup() {
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = YBTheme.ground
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.foregroundColor: YBTheme.ink.resolved(), .font: UIFont.systemFont(ofSize: 16, weight: .semibold)]
        let proxy = UINavigationBar.appearance()
        proxy.standardAppearance = nav
        proxy.scrollEdgeAppearance = nav
        if #available(iOS 15.0, *) { proxy.compactAppearance = nav }
        proxy.tintColor = YBTheme.signal
        proxy.isTranslucent = true
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = YBTheme.surface.resolved()
        tab.shadowColor = YBTheme.line.resolved()
        let item = tab.stackedLayoutAppearance
        item.normal.iconColor = YBTheme.ink2.resolved()
        item.normal.titleTextAttributes = [.foregroundColor: YBTheme.ink2.resolved(), .font: UIFont.systemFont(ofSize: 10, weight: .medium)]
        item.selected.iconColor = YBTheme.signal.resolved()
        item.selected.titleTextAttributes = [.foregroundColor: YBTheme.signal.resolved(), .font: UIFont.systemFont(ofSize: 10, weight: .semibold)]
        let tbar = UITabBar.appearance()
        tbar.standardAppearance = tab
        if #available(iOS 15.0, *) { tbar.scrollEdgeAppearance = tab }
        tbar.tintColor = YBTheme.signal
        tbar.unselectedItemTintColor = YBTheme.ink2
    }
}

extension UIViewController {
    func ybSetupNav(_ title: String) {
        navigationItem.title = title
        navigationItem.backBarButtonItem = UIBarButtonItem(title: "返回", style: .plain, target: nil, action: nil)
        let ink = YBTheme.ink.resolved()
        navigationController?.navigationBar.titleTextAttributes = [.foregroundColor: ink, .font: UIFont.systemFont(ofSize: 16, weight: .semibold)]
        navigationController?.navigationBar.tintColor = YBTheme.signal
    }

    func ybAlert(_ title: String, _ message: String? = nil) {
        let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "确定", style: .default, handler: nil))
        present(a, animated: true, completion: nil)
    }

    func ybConfirm(_ title: String, _ message: String? = nil, okTitle: String = "确定", destructive: Bool = false, onOK: @escaping () -> Void) {
        let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "取消", style: .cancel, handler: nil))
        a.addAction(UIAlertAction(title: okTitle, style: destructive ? .destructive : .default) { _ in onOK() })
        present(a, animated: true, completion: nil)
    }

    func ybPush(_ vc: UIViewController) {
        vc.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(vc, animated: true)
    }

    var ybTopSafeInset: CGFloat {
        if #available(iOS 11.0, *) { return view.safeAreaInsets.top }
        return 20
    }
    var ybBottomSafeInset: CGFloat {
        if #available(iOS 11.0, *) { return view.safeAreaInsets.bottom }
        return 0
    }
}

/// 统一按钮（带触摸反馈）
final class YBButton: UIButton {
    var onTap: (() -> Void)?
    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.65 : 1.0 }
    }
    convenience init(title: String, bg: UIColor = YBTheme.signal, fg: UIColor = YBTheme.onSignal, fontSize: CGFloat = 14, height: CGFloat = 40, corner: CGFloat = YBTheme.radiusM) {
        self.init(type: .custom)
        translatesAutoresizingMaskIntoConstraints = false
        setTitle(title, for: .normal)
        setTitleColor(fg.resolved(), for: .normal)
        titleLabel?.font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        backgroundColor = bg
        layer.cornerRadius = corner
        layer.cornerCurve = .continuous
        heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
        contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        addTarget(self, action: #selector(tapAction), for: .touchUpInside)
    }
    convenience init(icon: String, title: String? = nil, tint: UIColor = YBTheme.ink, bg: UIColor = .clear, fontSize: CGFloat = 13, height: CGFloat = 36, padded: Bool = false) {
        self.init(type: .custom)
        translatesAutoresizingMaskIntoConstraints = false
        setTitle(title, for: .normal)
        setTitleColor(tint.resolved(), for: .normal)
        titleLabel?.font = UIFont.systemFont(ofSize: fontSize, weight: .medium)
        tintColor = tint
        backgroundColor = bg
        if let img = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: fontSize + 2, weight: .medium)) {
            setImage(img, for: .normal)
            if title != nil { imageEdgeInsets = UIEdgeInsets(top: 0, left: -3, bottom: 0, right: 3); titleEdgeInsets = UIEdgeInsets(top: 0, left: 3, bottom: 0, right: -3) }
        }
        if bg != .clear || padded {
            layer.cornerRadius = YBTheme.radiusM
            layer.cornerCurve = .continuous
        }
        heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
        if padded { contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12) }
        addTarget(self, action: #selector(tapAction), for: .touchUpInside)
    }
    @objc private func tapAction() { onTap?() }

    func setEnabledStyle(_ enabled: Bool) {
        isEnabled = enabled
        alpha = enabled ? 1.0 : 0.45
    }
}

/// 圆角小标签（Arke chip 风格）
final class YBChip: UILabel {
    var insets = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
    convenience init(text: String, color: UIColor = YBTheme.ink2, bg: UIColor = YBTheme.surface, size: CGFloat = 11) {
        self.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        self.text = text
        self.font = UIFont.systemFont(ofSize: size, weight: .medium)
        self.textColor = color
        self.backgroundColor = bg
        self.layer.cornerRadius = YBTheme.radiusS
        self.layer.cornerCurve = .continuous
        self.clipsToBounds = true
        self.textAlignment = .center
    }
    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: s.height + insets.top + insets.bottom)
    }
}

/// 可点击的 chip 按钮（分类、筛选）
final class YBChipButton: UIButton {
    var onTap: (() -> Void)?
    var selectedStyle: Bool = false { didSet { applyStyle() } }
    private let normalColor = YBTheme.ink
    private let accentColor = YBTheme.signal
    convenience init(title: String, size: CGFloat = 13, height: CGFloat = 32) {
        self.init(type: .custom)
        translatesAutoresizingMaskIntoConstraints = false
        setTitle(title, for: .normal)
        titleLabel?.font = UIFont.systemFont(ofSize: size, weight: .medium)
        layer.cornerRadius = YBTheme.radiusM
        layer.cornerCurve = .continuous
        contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
        addTarget(self, action: #selector(tap), for: .touchUpInside)
        applyStyle()
    }
    private func applyStyle() {
        if selectedStyle {
            backgroundColor = YBTheme.signalSoft
            setTitleColor(YBTheme.signal, for: .normal)
            titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        } else {
            backgroundColor = YBTheme.surface
            setTitleColor(YBTheme.ink2, for: .normal)
            titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        }
    }
    @objc private func tap() { onTap?() }
}

/// 水平滚动 chips 容器
final class YBChipBar: UIView {
    let scroll = UIScrollView()
    let stack = UIStackView()
    private var buttons: [YBChipButton] = []
    var onSelect: ((Int) -> Void)?
    var selectedIndex: Int = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        addSubview(scroll)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 8
        stack.alignment = .center
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 40),
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scroll.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.heightAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func setItems(_ titles: [String], selected: Int = 0) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buttons = []
        selectedIndex = selected
        for (i, t) in titles.enumerated() {
            let b = YBChipButton(title: t)
            b.selectedStyle = i == selected
            b.onTap = { [weak self] in
                self?.select(i)
                self?.onSelect?(i)
            }
            stack.addArrangedSubview(b)
            buttons.append(b)
        }
    }
    func select(_ i: Int) {
        guard i >= 0 && i < buttons.count else { return }
        selectedIndex = i
        for (j, b) in buttons.enumerated() { b.selectedStyle = j == i }
        scroll.scrollRectToVisible(buttons[i].frame.insetBy(dx: -16, dy: 0), animated: true)
    }
}

// MARK: - 空态视图
final class YBStateView: UIView {
    init(icon: String, title: String, subtitle: String = "", actionTitle: String? = nil, onAction: (() -> Void)? = nil) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let iconView = UIImageView(image: UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 42, weight: .light)))
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.tintColor = YBTheme.ink3
        iconView.contentMode = .scaleAspectFit
        let t = YBLabel(title, size: 16, weight: .semibold, color: YBTheme.ink, lines: 0, align: .center)
        let s = YBLabel(subtitle, size: 13, color: YBTheme.ink2, lines: 0, align: .center)
        s.isHidden = subtitle.isEmpty
        let stack = YBVStack([iconView, t, s], spacing: 10, alignment: .center)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -20),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),
            iconView.heightAnchor.constraint(equalToConstant: 56)
        ])
        if let at = actionTitle {
            let b = YBButton(title: at)
            b.onTap = onAction
            addSubview(b)
            NSLayoutConstraint.activate([
                b.topAnchor.constraint(equalTo: stack.bottomAnchor, constant: 20),
                b.centerXAnchor.constraint(equalTo: centerXAnchor),
                b.widthAnchor.constraint(greaterThanOrEqualToConstant: 120)
            ])
        }
    }
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - 封面视图（网络图 + 占位）
final class YBCoverView: UIView {
    let imageView = UIImageView()
    private let placeholder = UIImageView()
    private let grad = CAGradientLayer()
    var imageURL: String = "" {
        didSet {
            imageView.image = nil
            guard !imageURL.isEmpty else { showPlaceholder(); return }
            if let c = ImageLoader.shared.cached(imageURL) { imageView.image = c; placeholder.isHidden = true; return }
            showPlaceholder()
            let url = imageURL
            ImageLoader.shared.load(url) { [weak self] img in
                guard let self = self, self.imageURL == url else { return }
                if let i = img { self.imageView.image = i; self.placeholder.isHidden = true }
            }
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        clipsToBounds = true
        layer.cornerRadius = YBTheme.radiusM
        layer.cornerCurve = .continuous
        backgroundColor = YBTheme.signalSoft
        grad.colors = [UIColor(hex: "#f6d9c8").cgColor, UIColor(hex: "#efc0a5").cgColor]
        grad.startPoint = CGPoint(x: 0, y: 0)
        grad.endPoint = CGPoint(x: 1, y: 1)
        layer.insertSublayer(grad, at: 0)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        addSubview(imageView)
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        placeholder.image = UIImage(systemName: "music.note", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold))
        placeholder.tintColor = YBTheme.signal.resolved()
        placeholder.contentMode = .scaleAspectFit
        addSubview(placeholder)
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            placeholder.centerXAnchor.constraint(equalTo: centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        grad.frame = bounds
        if Skin.dark {
            grad.colors = [UIColor(hex: "#3a2a22").cgColor, UIColor(hex: "#2a1c16").cgColor]
        } else {
            grad.colors = [UIColor(hex: "#f8e3d5").cgColor, UIColor(hex: "#efc4aa").cgColor]
        }
    }

    private func showPlaceholder() {
        imageView.image = nil
        placeholder.isHidden = false
    }
}

// MARK: - 曲目行卡片（发现、搜索、下载等复用）
final class OpernRowCell: UITableViewCell {
    static let reuseId = "OpernRowCell"
    let card = YBCard(YBTheme.surface)
    let cover = YBCoverView()
    let nameLabel = YBLabel("", size: 16, weight: .semibold, color: YBTheme.ink, lines: 2)
    let authorLabel = YBLabel("", size: 12, color: YBTheme.ink2, lines: 1)
    let metaStack = YBStackView()
    let moreButton = YBButton(icon: "ellipsis", title: nil, tint: YBTheme.ink2, height: 32)
    let checkIcon = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    private let sep = YBSeparator()

    var onMore: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        selectionStyle = .none
        contentView.addSubview(card)
        card.addSubview(cover)
        card.addSubview(nameLabel)
        card.addSubview(authorLabel)
        metaStack.axis = .horizontal
        metaStack.spacing = 6
        metaStack.alignment = .center
        metaStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(metaStack)
        card.addSubview(moreButton)
        moreButton.onTap = { [weak self] in self?.onMore?() }
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        checkIcon.tintColor = YBTheme.success
        checkIcon.isHidden = true
        card.addSubview(checkIcon)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -5),
            card.heightAnchor.constraint(greaterThanOrEqualToConstant: 84),
            cover.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            cover.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            cover.widthAnchor.constraint(equalToConstant: 64),
            cover.heightAnchor.constraint(equalToConstant: 64),
            nameLabel.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 12),
            nameLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 11),
            nameLabel.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -4),
            authorLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            authorLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            authorLabel.trailingAnchor.constraint(lessThanOrEqualTo: moreButton.leadingAnchor, constant: -4),
            metaStack.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            metaStack.topAnchor.constraint(equalTo: authorLabel.bottomAnchor, constant: 6),
            metaStack.trailingAnchor.constraint(lessThanOrEqualTo: moreButton.leadingAnchor, constant: -4),
            metaStack.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor, constant: -8),
            moreButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -4),
            moreButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            moreButton.widthAnchor.constraint(equalToConstant: 36),
            checkIcon.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            checkIcon.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            checkIcon.widthAnchor.constraint(equalToConstant: 16),
            checkIcon.heightAnchor.constraint(equalToConstant: 16)
        ])
        _ = sep
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ item: OpernItem) {
        nameLabel.text = item.name.isEmpty ? "未命名曲谱" : item.name
        let composer = item.composer.trimmingCharacters(in: .whitespacesAndNewlines)
        authorLabel.text = composer.isEmpty ? "佚名" : composer.replacingOccurrences(of: "\n", with: " · ")
        cover.imageURL = item.imageUrl
        metaStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if !item.opernTypeDesc.isEmpty {
            let tag = YBChip(text: item.opernTypeDesc, color: YBTheme.signal, bg: YBTheme.signalSoft)
            metaStack.addArrangedSubview(tag)
        }
        if !item.tonality.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: item.tonality, color: YBTheme.ink2, bg: YBTheme.ground))
        }
        if !item.difficultyGrade.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: "难度 \(item.difficultyGrade)", color: YBTheme.ink2, bg: YBTheme.ground))
        }
        let done = LibraryStore.shared.record(item.learningId)?.play.isDone ?? false
        checkIcon.isHidden = !done
    }
}

/// UIStackView 便捷工厂（水平）
func YBStackView() -> UIStackView {
    let s = UIStackView()
    s.translatesAutoresizingMaskIntoConstraints = false
    return s
}

/// 线性图标按钮（播放器工具条用）
final class YBToolButton: UIControl {
    let iconView = UIImageView()
    let titleLabel = YBLabel("", size: 11, weight: .medium, color: YBTheme.ink2, align: .center)
    var isActiveState: Bool = false { didSet { refresh() } }
    private let badgeLabel = YBLabel("", size: 9, weight: .semibold, color: YBTheme.onSignal, align: .center)
    var badge: String = "" { didSet { badgeLabel.text = badge; badgeLabel.isHidden = badge.isEmpty } }

    init(icon: String, title: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.image = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium))
        iconView.contentMode = .scaleAspectFit
        addSubview(iconView)
        titleLabel.text = title
        addSubview(titleLabel)
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.backgroundColor = YBTheme.signal
        badgeLabel.layer.cornerRadius = 7
        badgeLabel.clipsToBounds = true
        badgeLabel.isHidden = true
        addSubview(badgeLabel)
        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 22),
            titleLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 3),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            badgeLabel.centerXAnchor.constraint(equalTo: iconView.trailingAnchor, constant: -2),
            badgeLabel.centerYAnchor.constraint(equalTo: iconView.topAnchor, constant: 4),
            badgeLabel.heightAnchor.constraint(equalToConstant: 14),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 14)
        ])
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        let col: UIColor = isActiveState ? YBTheme.signal : YBTheme.ink2
        iconView.tintColor = col
        titleLabel.textColor = col
        titleLabel.font = UIFont.systemFont(ofSize: 11, weight: isActiveState ? .semibold : .medium)
        alpha = isEnabled ? 1 : 0.35
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.55 : (isEnabled ? 1 : 0.35) }
    }
}

/// 通用滑块（带标题与数值）
final class YBSliderRow: UIView {
    let titleLabel = YBLabel("", size: 13, weight: .medium, color: YBTheme.ink)
    let valueLabel = YBLabel("", size: 12, weight: .medium, color: YBTheme.signal, align: .right)
    let slider = UISlider()
    let minusButton = YBButton(icon: "minus", title: nil, tint: YBTheme.ink, bg: YBTheme.ground, height: 32)
    let plusButton = YBButton(icon: "plus", title: nil, tint: YBTheme.ink, bg: YBTheme.ground, height: 32)
    var onChange: ((Float) -> Void)?
    var onStep: ((Int) -> Void)?
    var formatValue: ((Float) -> String)?
    private var step: Float = 0
    private var minV: Float = 0
    private var maxV: Float = 1

    init(title: String, min: Float, max: Float, value: Float, step: Float = 0, format: @escaping (Float) -> String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        self.minV = min; self.maxV = max; self.step = step
        self.formatValue = format
        titleLabel.text = title
        valueLabel.text = format(value)
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.minimumValue = min
        slider.maximumValue = max
        slider.value = value
        slider.minimumTrackTintColor = YBTheme.signal
        slider.maximumTrackTintColor = YBTheme.line
        slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
        minusButton.onTap = { [weak self] in self?.bump(-1) }
        plusButton.onTap = { [weak self] in self?.bump(1) }
        let top = YBHStack([titleLabel, YBSpacer(), valueLabel], spacing: 8)
        let mid = YBHStack([minusButton, slider, plusButton], spacing: 8)
        let stack = YBVStack([top, mid], spacing: 6)
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            minusButton.widthAnchor.constraint(equalToConstant: 34),
            plusButton.widthAnchor.constraint(equalToConstant: 34)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    func setValue(_ v: Float) {
        slider.value = max(minV, min(maxV, v))
        valueLabel.text = formatValue?(slider.value) ?? ""
    }
    @objc private func sliderChanged() {
        if step > 0 { slider.value = (slider.value / step).rounded() * step }
        valueLabel.text = formatValue?(slider.value) ?? ""
        onChange?(slider.value)
    }
    private func bump(_ dir: Int) {
        let s = step > 0 ? step : 1
        slider.value = max(minV, min(maxV, slider.value + Float(dir) * s))
        valueLabel.text = formatValue?(slider.value) ?? ""
        onChange?(slider.value)
        onStep?(dir)
    }
}

/// 彩色圆形色块按钮（颜色选择）
final class YBColorDot: UIControl {
    var color: UIColor = .white { didSet { dotView.backgroundColor = color } }
    var isChosen: Bool = false { didSet { ringView.layer.borderColor = (isChosen ? YBTheme.signal : UIColor.clear).resolved().cgColor; ringView.layer.borderWidth = isChosen ? 2.5 : 0 } }
    private let dotView = UIView()
    private let ringView = UIView()
    var onTap: (() -> Void)?
    init(color: UIColor) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        self.color = color
        ringView.translatesAutoresizingMaskIntoConstraints = false
        ringView.layer.cornerRadius = 19
        ringView.isUserInteractionEnabled = false
        addSubview(ringView)
        dotView.translatesAutoresizingMaskIntoConstraints = false
        dotView.backgroundColor = color
        dotView.layer.cornerRadius = 14
        dotView.layer.borderWidth = 1
        dotView.layer.borderColor = UIColor(white: 0.5, alpha: 0.25).cgColor
        dotView.isUserInteractionEnabled = false
        addSubview(dotView)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 38),
            heightAnchor.constraint(equalToConstant: 38),
            ringView.centerXAnchor.constraint(equalTo: centerXAnchor),
            ringView.centerYAnchor.constraint(equalTo: centerYAnchor),
            ringView.widthAnchor.constraint(equalToConstant: 38),
            ringView.heightAnchor.constraint(equalToConstant: 38),
            dotView.centerXAnchor.constraint(equalTo: centerXAnchor),
            dotView.centerYAnchor.constraint(equalTo: centerYAnchor),
            dotView.widthAnchor.constraint(equalToConstant: 28),
            dotView.heightAnchor.constraint(equalToConstant: 28)
        ])
        addTarget(self, action: #selector(tap), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func tap() { onTap?() }
}
