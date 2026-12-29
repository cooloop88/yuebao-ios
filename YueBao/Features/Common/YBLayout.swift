import UIKit

/// 纵向滚动 + 栈式布局容器（Arke 风格页面的基础骨架）
final class YBScrollStack: UIScrollView {
    let stack = UIStackView()
    let pad: UIEdgeInsets

    init(padding: UIEdgeInsets = UIEdgeInsets(top: 10, left: 16, bottom: 28, right: 16), spacing: CGFloat = 12) {
        self.pad = padding
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        alwaysBounceVertical = true
        showsVerticalScrollIndicator = true
        contentInsetAdjustmentBehavior = .never
        if #available(iOS 13.0, *) { automaticallyAdjustsScrollIndicatorInsets = false }
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = spacing
        stack.alignment = .fill
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor, constant: padding.left),
            stack.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor, constant: -padding.right),
            stack.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor, constant: padding.top),
            stack.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor, constant: -padding.bottom),
            stack.widthAnchor.constraint(equalTo: frameLayoutGuide.widthAnchor, constant: -(padding.left + padding.right))
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSpacing(_ s: CGFloat) { stack.spacing = s }
    func removeAll() { stack.arrangedSubviews.forEach { $0.removeFromSuperview() } }
    func add(_ v: UIView) { stack.addArrangedSubview(v) }
    func add(_ views: [UIView]) { views.forEach { stack.addArrangedSubview($0) } }
}

/// 把滚动栈铺满安全区
extension UIView {
    func ybPin(_ child: UIView, to guide: UILayoutGuide? = nil) {
        guard let g = guide ?? (self as? UIViewController)?.view.safeAreaLayoutGuide else { return }
        child.translatesAutoresizingMaskIntoConstraints = false
        addSubview(child)
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: g.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: g.trailingAnchor),
            child.topAnchor.constraint(equalTo: g.topAnchor),
            child.bottomAnchor.constraint(equalTo: g.bottomAnchor)
        ])
    }
}

extension UIViewController {
    func ybInstallRoot(_ child: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(child)
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo: g.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: g.trailingAnchor),
            child.topAnchor.constraint(equalTo: g.topAnchor),
            child.bottomAnchor.constraint(equalTo: g.bottomAnchor)
        ])
    }

    func ybActionSheet(title: String? = nil, message: String? = nil, actions: [(title: String, style: UIAlertAction.Style, handler: () -> Void)]) {
        let a = UIAlertController(title: title, message: message, preferredStyle: .actionSheet)
        for item in actions {
            a.addAction(UIAlertAction(title: item.title, style: item.style, handler: { _ in item.handler() }))
        }
        a.addAction(UIAlertAction(title: "取消", style: .cancel, handler: nil))
        if let pop = a.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            pop.permittedArrowDirections = []
        }
        present(a, animated: true, completion: nil)
    }
}

/// 轻量 HUD（加载 / 下载进度）
final class YBHUD: UIView {
    private let box = UIView()
    private let spinner = UIActivityIndicatorView(style: .white)
    private let label = YBLabel("", size: 13, weight: .medium, color: .white, lines: 0, align: .center)
    private let bar = UIProgressView(progressViewStyle: .default)

    static func show(_ text: String, in view: UIView, progress: Double? = nil) -> YBHUD {
        let hud = YBHUD()
        hud.translatesAutoresizingMaskIntoConstraints = false
        hud.backgroundColor = .clear
        view.addSubview(hud)
        NSLayoutConstraint.activate([
            hud.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hud.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hud.topAnchor.constraint(equalTo: view.topAnchor),
            hud.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hud.box.translatesAutoresizingMaskIntoConstraints = false
        hud.box.backgroundColor = UIColor(white: 0.06, alpha: 0.86)
        hud.box.layer.cornerRadius = YBTheme.radiusL
        hud.box.layer.cornerCurve = .continuous
        hud.addSubview(hud.box)
        hud.spinner.translatesAutoresizingMaskIntoConstraints = false
        hud.spinner.color = .white
        hud.spinner.startAnimating()
        hud.box.addSubview(hud.spinner)
        hud.box.addSubview(hud.label)
        hud.label.text = text
        hud.bar.translatesAutoresizingMaskIntoConstraints = false
        hud.bar.progressTintColor = YBTheme.signal.resolved()
        hud.bar.trackTintColor = UIColor(white: 1, alpha: 0.25)
        hud.bar.isHidden = progress == nil
        hud.bar.progress = Float(progress ?? 0)
        hud.box.addSubview(hud.bar)
        NSLayoutConstraint.activate([
            hud.box.centerXAnchor.constraint(equalTo: hud.centerXAnchor),
            hud.box.centerYAnchor.constraint(equalTo: hud.centerYAnchor),
            hud.box.widthAnchor.constraint(greaterThanOrEqualToConstant: 140),
            hud.box.widthAnchor.constraint(lessThanOrEqualToConstant: 280),
            hud.spinner.topAnchor.constraint(equalTo: hud.box.topAnchor, constant: 16),
            hud.spinner.centerXAnchor.constraint(equalTo: hud.box.centerXAnchor),
            hud.label.topAnchor.constraint(equalTo: hud.spinner.bottomAnchor, constant: 10),
            hud.label.leadingAnchor.constraint(equalTo: hud.box.leadingAnchor, constant: 16),
            hud.label.trailingAnchor.constraint(equalTo: hud.box.trailingAnchor, constant: -16),
            hud.bar.topAnchor.constraint(equalTo: hud.label.bottomAnchor, constant: 10),
            hud.bar.leadingAnchor.constraint(equalTo: hud.box.leadingAnchor, constant: 18),
            hud.bar.trailingAnchor.constraint(equalTo: hud.box.trailingAnchor, constant: -18),
            hud.bar.bottomAnchor.constraint(equalTo: hud.box.bottomAnchor, constant: -16)
        ])
        return hud
    }

    func setText(_ t: String) {
        label.text = t
        setNeedsLayout()
    }

    func setProgress(_ p: Double?) {
        if let p = p {
            bar.isHidden = false
            bar.progress = Float(max(0, min(1, p)))
        } else {
            bar.isHidden = true
        }
    }

    func hide() {
        spinner.stopAnimating()
        UIView.animate(withDuration: 0.18, animations: {
            self.box.alpha = 0
        }, completion: { _ in
            self.removeFromSuperview()
        })
    }
}

/// 列表曲目卡片（UIControl，点击打开 / 点击更多）
final class OpernCard: UIControl {
    let cover = YBCoverView()
    let nameLabel = YBLabel("", size: 16, weight: .semibold, color: YBTheme.ink, lines: 2)
    let authorLabel = YBLabel("", size: 12, color: YBTheme.ink2, lines: 1)
    let metaStack = UIStackView()
    let moreButton = UIButton(type: .custom)
    let checkIcon = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    let statusLabel = YBLabel("", size: 11, weight: .medium, color: YBTheme.ink2, lines: 1, align: .right)
    private let card = YBCard(YBTheme.surface)

    var onTap: (() -> Void)?
    var onMore: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        card.isUserInteractionEnabled = false
        card.addSubview(cover)
        card.addSubview(nameLabel)
        card.addSubview(authorLabel)
        metaStack.translatesAutoresizingMaskIntoConstraints = false
        metaStack.axis = .horizontal
        metaStack.spacing = 6
        metaStack.alignment = .center
        card.addSubview(metaStack)
        moreButton.translatesAutoresizingMaskIntoConstraints = false
        moreButton.setImage(UIImage(systemName: "ellipsis", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        moreButton.tintColor = YBTheme.ink2
        moreButton.addTarget(self, action: #selector(moreTapped), for: .touchUpInside)
        card.addSubview(moreButton)
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        checkIcon.tintColor = YBTheme.success
        checkIcon.isHidden = true
        card.addSubview(checkIcon)
        statusLabel.isHidden = true
        card.addSubview(statusLabel)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 88),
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
            moreButton.widthAnchor.constraint(equalToConstant: 38),
            moreButton.heightAnchor.constraint(equalToConstant: 38),
            checkIcon.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -2),
            checkIcon.centerYAnchor.constraint(equalTo: moreButton.centerYAnchor),
            checkIcon.widthAnchor.constraint(equalToConstant: 16),
            checkIcon.heightAnchor.constraint(equalToConstant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            statusLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
            statusLabel.leadingAnchor.constraint(greaterThanOrEqualTo: metaStack.trailingAnchor, constant: 4)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        didSet { card.alpha = isHighlighted ? 0.7 : 1.0 }
    }

    @objc private func tapped() { onTap?() }
    @objc private func moreTapped() { onMore?() }

    func configure(_ item: OpernItem, status: String? = nil, showMore: Bool = true) {
        nameLabel.text = item.name.isEmpty ? "未命名曲谱" : item.name
        let composer = item.composer.trimmingCharacters(in: .whitespacesAndNewlines)
        authorLabel.text = composer.isEmpty ? "佚名" : composer.replacingOccurrences(of: "\n", with: " · ")
        cover.imageURL = item.imageUrl
        metaStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if !item.opernTypeDesc.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: item.opernTypeDesc, color: YBTheme.signal, bg: YBTheme.signalSoft))
        }
        if !item.tonality.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: item.tonality, color: YBTheme.ink2, bg: YBTheme.ground))
        }
        if !item.difficultyGrade.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: "难度 \(item.difficultyGrade)", color: YBTheme.ink2, bg: YBTheme.ground))
        }
        let done = LibraryStore.shared.record(item.learningId)?.play.isDone ?? false
        checkIcon.isHidden = !done
        moreButton.isHidden = !showMore
        if let s = status, !s.isEmpty {
            statusLabel.text = s
            statusLabel.isHidden = false
        } else {
            statusLabel.isHidden = true
        }
    }
}

/// 小标签按钮（播放器面板里用）
func YBTextButton(_ title: String, tint: UIColor = YBTheme.ink, bg: UIColor = YBTheme.ground, fontSize: CGFloat = 13, height: CGFloat = 36, onTap: @escaping () -> Void) -> YBButton {
    let b = YBButton(title: title, bg: bg, fg: tint, fontSize: fontSize, height: height, corner: YBTheme.radiusM)
    b.onTap = onTap
    return b
}

/// 面板中的标题
func YBPanelSection(_ title: String) -> UIView {
    let l = YBLabel(title, size: 12, weight: .semibold, color: YBTheme.ink2)
    return l
}

/// 开关行
final class YBToggleRow: UIView {
    let titleLabel: UILabel
    let toggle = UISwitch()
    var onChange: ((Bool) -> Void)?
    init(title: String, isOn: Bool, subtitle: String? = nil, onChange: ((Bool) -> Void)? = nil) {
        titleLabel = YBLabel(title, size: 14, weight: .medium, color: YBTheme.ink, lines: 0)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        self.onChange = onChange
        toggle.translatesAutoresizingMaskIntoConstraints = false
        toggle.onTintColor = YBTheme.signal
        toggle.isOn = isOn
        toggle.transform = CGAffineTransform(scaleX: 0.86, y: 0.86)
        toggle.addTarget(self, action: #selector(changed), for: .valueChanged)
        addSubview(titleLabel)
        addSubview(toggle)
        var views: [UIView] = [titleLabel]
        if let sub = subtitle, !sub.isEmpty {
            let s = YBLabel(sub, size: 11, color: YBTheme.ink2, lines: 0)
            views = [YBVStack([titleLabel, s], spacing: 2)]
        }
        let holder = views[0]
        holder.translatesAutoresizingMaskIntoConstraints = false
        if holder !== titleLabel { addSubview(holder) }
        NSLayoutConstraint.activate([
            holder.leadingAnchor.constraint(equalTo: leadingAnchor),
            holder.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            holder.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            holder.trailingAnchor.constraint(lessThanOrEqualTo: toggle.leadingAnchor, constant: -8),
            toggle.trailingAnchor.constraint(equalTo: trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 40)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func changed() { onChange?(toggle.isOn) }
}

/// 带图标的列表行按钮（我的页面、面板入口等）
final class YBListRow: UIControl {
    private let iconView = UIImageView()
    private let titleLabel: UILabel
    private let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
    var onTap: (() -> Void)?
    init(icon: String, title: String, tint: UIColor = YBTheme.ink, iconColor: UIColor = YBTheme.signal) {
        titleLabel = YBLabel(title, size: 15, weight: .medium, color: tint)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.image = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium))
        iconView.tintColor = iconColor
        iconView.contentMode = .scaleAspectFit
        addSubview(iconView)
        addSubview(titleLabel)
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.tintColor = YBTheme.ink3
        chevron.contentMode = .scaleAspectFit
        addSubview(chevron)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 46),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),
            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: chevron.leadingAnchor, constant: -8),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 14)
        ])
        addTarget(self, action: #selector(tap), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.55 : 1.0 } }
    @objc private func tap() { onTap?() }
}

/// 把若干 YBListRow 包进一张卡片（带分隔线）
func YBCardList(_ rows: [UIView]) -> UIView {
    let card = YBCard(YBTheme.surface, radius: YBTheme.radiusL)
    let stack = UIStackView()
    stack.translatesAutoresizingMaskIntoConstraints = false
    stack.axis = .vertical
    stack.spacing = 0
    card.addSubview(stack)
    NSLayoutConstraint.activate([
        stack.leadingAnchor.constraint(equalTo: card.leadingAnchor),
        stack.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        stack.topAnchor.constraint(equalTo: card.topAnchor),
        stack.bottomAnchor.constraint(equalTo: card.bottomAnchor)
    ])
    for (i, r) in rows.enumerated() {
        stack.addArrangedSubview(r)
        if i < rows.count - 1 {
            let sep = YBSeparator()
            let holder = UIView()
            holder.translatesAutoresizingMaskIntoConstraints = false
            holder.addSubview(sep)
            NSLayoutConstraint.activate([
                sep.leadingAnchor.constraint(equalTo: holder.leadingAnchor, constant: 46),
                sep.trailingAnchor.constraint(equalTo: holder.trailingAnchor, constant: -12),
                sep.topAnchor.constraint(equalTo: holder.topAnchor),
                sep.bottomAnchor.constraint(equalTo: holder.bottomAnchor)
            ])
            stack.addArrangedSubview(holder)
        }
    }
    return card
}

/// 主题色圆点选择行（横向）
final class YBColorPickerRow: UIView {
    private let stack = UIStackView()
    var onPick: ((String) -> Void)?
    private var dots: [YBColorDot] = []
    private var colorList: [String] = []
    init(title: String, colors: [String], selected: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let l = YBLabel(title, size: 13, weight: .medium, color: YBTheme.ink)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        addSubview(l)
        addSubview(stack)
        NSLayoutConstraint.activate([
            l.topAnchor.constraint(equalTo: topAnchor),
            l.leadingAnchor.constraint(equalTo: leadingAnchor),
            l.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: l.bottomAnchor, constant: 4),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -2),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 64)
        ])
        setColors(colors, selected: selected)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func setColors(_ colors: [String], selected: String) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        dots = []
        colorList = colors
        for c in colors {
            let d = YBColorDot(color: UIColor(hex: c))
            d.onTap = { [weak self] in
                self?.select(c)
                self?.onPick?(c)
            }
            stack.addArrangedSubview(d)
            dots.append(d)
        }
        select(selected)
    }
    func select(_ c: String) {
        let sel = c.uppercased()
        for (i, d) in dots.enumerated() where i < colorList.count {
            d.isChosen = colorList[i].uppercased() == sel
        }
    }
}
