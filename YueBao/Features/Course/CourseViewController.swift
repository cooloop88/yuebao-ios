import UIKit

/// 课程 / 活动页（数据来自 getCourseList；列表为空时展示官方文案）
final class CourseViewController: UIViewController {
    private let scroll = YBScrollStack(padding: UIEdgeInsets(top: 10, left: 16, bottom: 28, right: 16), spacing: 12)
    private let refresh = UIRefreshControl()
    private var loaded = false
    private var loading = false
    private var page = ApiClient.CoursePage()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("课程中心")
        navigationItem.largeTitleDisplayMode = .never
        ybInstallRoot(scroll)
        scroll.refreshControl = refresh
        refresh.tintColor = YBTheme.signal
        refresh.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        load()
    }

    @objc private func handleRefresh() { load() }

    private func load() {
        guard !loading else { return }
        loading = true
        if !loaded { renderLoading() }
        ApiClient.shared.fetchCourseList { [weak self] p in
            guard let self = self else { return }
            self.loading = false
            self.loaded = true
            self.page = p
            self.refresh.endRefreshing()
            self.render(p)
        }
    }

    private func renderLoading() {
        scroll.removeAll()
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = YBTheme.ink2
        spinner.startAnimating()
        let l = YBLabel("正在加载课程内容…", size: 13, color: YBTheme.ink2, align: .center)
        wrap.addSubview(spinner)
        wrap.addSubview(l)
        NSLayoutConstraint.activate([
            wrap.heightAnchor.constraint(equalToConstant: 260),
            spinner.centerXAnchor.constraint(equalTo: wrap.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: wrap.centerYAnchor, constant: -14),
            l.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 10),
            l.centerXAnchor.constraint(equalTo: wrap.centerXAnchor)
        ])
        scroll.add(wrap)
    }

    private func stripHTML(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
        t = t.replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
        t = t.replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
        t = t.replacingOccurrences(of: "</p>", with: "\n", options: .caseInsensitive)
        t = t.replacingOccurrences(of: "&nbsp;", with: " ")
        t = t.replacingOccurrences(of: "&amp;", with: "&")
        t = t.replacingOccurrences(of: "&lt;", with: "<")
        t = t.replacingOccurrences(of: "&gt;", with: ">")
        t = t.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        // 压缩过多空行
        while t.contains("\n\n\n") { t = t.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func render(_ p: ApiClient.CoursePage) {
        scroll.removeAll()
        let descText = stripHTML(p.desc)

        // 图片横幅
        for img in p.images {
            let imgUrl = YBAbsURL(firstNonEmpty([img.s("img"), img.s("image"), img.s("image_url"), img.s("cover"), img.s("url")]))
            let linkRaw = firstNonEmpty([img.s("url"), img.s("link"), img.s("jump_url")])
            let link = YBWebLink.resolve(linkRaw)
            var titleText = firstNonEmpty([img.s("title"), img.s("name")])
            if titleText.isEmpty, let l = link { titleText = l.absoluteString }
            guard !imgUrl.isEmpty || link != nil else { continue }
            let banner = CourseBannerView(imageUrl: imgUrl, title: titleText, link: link)
            banner.onOpen = { [weak self] u in
                guard let self = self else { return }
                self.ybPush(WebViewController(url: u))
            }
            scroll.add(banner)
        }

        // 官方文案
        if !descText.isEmpty {
            let card = YBCard(YBTheme.surface)
            let title = YBLabel("课程介绍", size: 16, weight: .semibold, color: YBTheme.ink)
            let body = YBLabel(descText, size: 13, color: YBTheme.ink2, lines: 0)
            let st = YBVStack([title, body], spacing: 8)
            card.addSubview(st)
            NSLayoutConstraint.activate([
                st.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
                st.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
                st.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
                st.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
            ])
            scroll.add(card)
        }

        // 课程列表
        if p.list.isEmpty {
            let emptyCard = YBCard(YBTheme.surface)
            let icon = UIImageView(image: UIImage(systemName: "books.vertical", withConfiguration: UIImage.SymbolConfiguration(pointSize: 30, weight: .light)))
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.tintColor = YBTheme.ink3
            icon.contentMode = .scaleAspectFit
            let t = YBLabel("暂无课程", size: 15, weight: .semibold, color: YBTheme.ink, align: .center)
            let s = YBLabel("课程内容正在筹备中，敬请期待。\n你可以先在首页或发现页挑一首喜欢的曲谱开始练习。", size: 12, color: YBTheme.ink2, lines: 0, align: .center)
            let st = YBVStack([icon, t, s], spacing: 8, alignment: .center)
            emptyCard.addSubview(st)
            NSLayoutConstraint.activate([
                icon.heightAnchor.constraint(equalToConstant: 40),
                st.leadingAnchor.constraint(equalTo: emptyCard.leadingAnchor, constant: 20),
                st.trailingAnchor.constraint(equalTo: emptyCard.trailingAnchor, constant: -20),
                st.topAnchor.constraint(equalTo: emptyCard.topAnchor, constant: 22),
                st.bottomAnchor.constraint(equalTo: emptyCard.bottomAnchor, constant: -24)
            ])
            scroll.add(emptyCard)
            if descText.isEmpty && p.images.isEmpty {
                let reloadBtn = YBButton(title: "重新加载", bg: YBTheme.surface, fg: YBTheme.ink, fontSize: 13, height: 40, corner: YBTheme.radiusM)
                reloadBtn.onTap = { [weak self] in self?.load() }
                scroll.add(reloadBtn)
            }
            return
        }

        let head = YBLabel("全部课程 · \(p.list.count)", size: 16, weight: .semibold, color: YBTheme.ink)
        scroll.add(head)
        for item in p.list {
            let title = firstNonEmpty([item.s("title"), item.s("name"), item.s("course_name"), item.s("courseName")])
            let sub = stripHTML(firstNonEmpty([item.s("desc"), item.s("description"), item.s("content"), item.s("summary"), item.s("intro")]))
            let img = YBAbsURL(firstNonEmpty([item.s("img"), item.s("image"), item.s("cover"), item.s("img_url"), item.s("cover_url"), item.s("image_url")]))
            let link = YBWebLink.resolve(firstNonEmpty([item.s("url"), item.s("link"), item.s("jump_url"), item.s("video_url"), item.s("course_url")]))
            let card = CourseItemCard(imageUrl: img, title: title.isEmpty ? "课程" : title, desc: sub, hasLink: link != nil)
            card.onOpen = { [weak self] in
                guard let self = self else { return }
                if let u = link { self.ybPush(WebViewController(url: u)) } else { YBToast("该课程暂未开放观看", in: self.view) }
            }
            scroll.add(card)
        }
    }

    private func firstNonEmpty(_ arr: [String]) -> String {
        for s in arr {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty && t != "null" { return t }
        }
        return ""
    }
}

final class CourseBannerView: UIControl {
    private let imageView = UIImageView()
    private let grad = CAGradientLayer()
    private let titleLabel = YBLabel("", size: 15, weight: .semibold, color: .white, lines: 2)
    private var link: URL?
    var onOpen: ((URL) -> Void)?

    init(imageUrl: String, title: String, link: URL?) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        self.link = link
        clipsToBounds = true
        layer.cornerRadius = YBTheme.radiusL
        layer.cornerCurve = .continuous
        backgroundColor = YBTheme.signalSoft
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        addSubview(imageView)
        grad.colors = [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.55).cgColor]
        grad.startPoint = CGPoint(x: 0.5, y: 0.2)
        grad.endPoint = CGPoint(x: 0.5, y: 1)
        imageView.layer.addSublayer(grad)
        titleLabel.text = title
        addSubview(titleLabel)
        let chevron = UIImageView(image: UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.tintColor = .white
        addSubview(chevron)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 150),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -8),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            chevron.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 10),
            chevron.heightAnchor.constraint(equalToConstant: 14)
        ])
        if !imageUrl.isEmpty, let u = URL(string: imageUrl) {
            imageView.setImageURL(u)
        } else {
            imageView.backgroundColor = YBTheme.signalSoft
        }
        titleLabel.isHidden = title.isEmpty
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        grad.frame = imageView.bounds
    }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.8 : 1.0 } }
    @objc private func tapped() {
        if let l = link { onOpen?(l) }
    }
}

final class CourseItemCard: UIControl {
    private let card = YBCard(YBTheme.surface)
    var onOpen: (() -> Void)?
    init(imageUrl: String, title: String, desc: String, hasLink: Bool) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        card.isUserInteractionEnabled = false
        let cover = YBCoverView()
        card.addSubview(cover)
        if !imageUrl.isEmpty { cover.imageURL = imageUrl } else { cover.isHidden = true }
        let name = YBLabel(title, size: 15, weight: .semibold, color: YBTheme.ink, lines: 2)
        let body = YBLabel(desc, size: 12, color: YBTheme.ink2, lines: 3)
        body.isHidden = desc.isEmpty
        let go = YBLabel(hasLink ? "查看详情 ›" : "敬请期待", size: 12, weight: .medium, color: hasLink ? YBTheme.signal : YBTheme.ink3)
        let textStack = YBVStack([name, body, go], spacing: 5)
        card.addSubview(textStack)
        if cover.isHidden {
            NSLayoutConstraint.activate([
                card.leadingAnchor.constraint(equalTo: leadingAnchor),
                card.trailingAnchor.constraint(equalTo: trailingAnchor),
                card.topAnchor.constraint(equalTo: topAnchor),
                card.bottomAnchor.constraint(equalTo: bottomAnchor),
                textStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                textStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
                textStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
                textStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
            ])
        } else {
            NSLayoutConstraint.activate([
                card.leadingAnchor.constraint(equalTo: leadingAnchor),
                card.trailingAnchor.constraint(equalTo: trailingAnchor),
                card.topAnchor.constraint(equalTo: topAnchor),
                card.bottomAnchor.constraint(equalTo: bottomAnchor),
                cover.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                cover.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                cover.widthAnchor.constraint(equalToConstant: 96),
                cover.heightAnchor.constraint(equalToConstant: 70),
                textStack.leadingAnchor.constraint(equalTo: cover.trailingAnchor, constant: 12),
                textStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                textStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
                textStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
                card.heightAnchor.constraint(greaterThanOrEqualToConstant: 94)
            ])
        }
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var isHighlighted: Bool { didSet { card.alpha = isHighlighted ? 0.75 : 1.0 } }
    @objc private func tapped() { onOpen?() }
}

extension UIImageView {
    /// 使用 ImageLoader 加载远程图片
    func setImageURL(_ url: URL) {
        let key = url.absoluteString
        if let c = ImageLoader.shared.cached(key) { image = c; return }
        ImageLoader.shared.load(key) { [weak self] img in
            if let i = img { self?.image = i }
        }
    }
}
