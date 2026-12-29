import UIKit

/// 搜索入口条（首页用，点击进入搜索页）
final class SearchEntryView: UIView {
    var onTap: (() -> Void)?
    init(placeholder: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = YBTheme.surface
        layer.cornerRadius = YBTheme.radiusM
        layer.cornerCurve = .continuous
        heightAnchor.constraint(equalToConstant: 42).isActive = true
        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = YBTheme.ink3
        addSubview(icon)
        let label = YBLabel(placeholder, size: 14, color: YBTheme.ink3)
        addSubview(label)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            icon.heightAnchor.constraint(equalToConstant: 20),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func tapped() { onTap?() }
}

/// 首页顶部 Banner（Arke 风格渐变卡片）
final class HomeBannerView: UIControl {
    private let grad = CAGradientLayer()
    private let titleLabel = YBLabel("AI 陪练", size: 22, weight: .bold, color: .white)
    private let subLabel = YBLabel("实时音高识别 · 跟练打分 · 全曲测评", size: 12, weight: .medium, color: UIColor(white: 1, alpha: 0.9), lines: 2)
    private let iconView = UIImageView(image: UIImage(systemName: "waveform", withConfiguration: UIImage.SymbolConfiguration(pointSize: 40, weight: .semibold)))
    private let goLabel = YBLabel("立即体验  ›", size: 12, weight: .semibold, color: .white)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true
        layer.cornerRadius = YBTheme.radiusL
        layer.cornerCurve = .continuous
        grad.colors = [UIColor(hex: "#c2410c").cgColor, UIColor(hex: "#ea7a3c").cgColor]
        grad.startPoint = CGPoint(x: 0, y: 0.2)
        grad.endPoint = CGPoint(x: 1, y: 0.9)
        layer.addSublayer(grad)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.tintColor = UIColor(white: 1, alpha: 0.35)
        iconView.contentMode = .scaleAspectFit
        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(subLabel)
        addSubview(goLabel)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 124),
            iconView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 76),
            iconView.heightAnchor.constraint(equalToConstant: 64),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            subLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            subLabel.trailingAnchor.constraint(lessThanOrEqualTo: iconView.leadingAnchor, constant: -8),
            goLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            goLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        grad.frame = bounds
    }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.82 : 1.0 } }
}

/// 最近曲目小卡片
final class RecentCard: UIControl {
    private let cover = YBCoverView()
    private let titleLabel = YBLabel("", size: 12, weight: .medium, color: YBTheme.ink, lines: 2)
    var onTap: (() -> Void)?
    init(item: OpernItem) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 100).isActive = true
        heightAnchor.constraint(equalToConstant: 104).isActive = true
        cover.layer.cornerRadius = YBTheme.radiusM
        addSubview(cover)
        titleLabel.text = item.name.isEmpty ? "未命名曲谱" : item.name
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: trailingAnchor),
            cover.topAnchor.constraint(equalTo: topAnchor),
            cover.heightAnchor.constraint(equalToConstant: 72),
            titleLabel.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        cover.imageURL = item.imageUrl
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func tapped() { onTap?() }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1.0 } }
}

final class HomeViewController: UIViewController {

    private let scroll = YBScrollStack(padding: UIEdgeInsets(top: 8, left: 16, bottom: 28, right: 16), spacing: 12)
    private let searchEntry = SearchEntryView(placeholder: "搜索你想要的内容")
    private let banner = HomeBannerView()
    private let recentsHeader = YBLabel("我的资源", size: 17, weight: .semibold, color: YBTheme.ink)
    private let importButton = YBButton(icon: "square.and.arrow.down", title: "导入曲谱", tint: YBTheme.signal, bg: .clear, fontSize: 12, height: 32, padded: false)
    private let recentsScroll = UIScrollView()
    private let recentsStack = UIStackView()
    private let recentsEmpty = YBLabel("暂无最近打开的曲目，去发现页看看吧", size: 13, color: YBTheme.ink3, lines: 2)
    private let chipBar = YBChipBar()
    private let sectionTitle = YBLabel("全部曲谱", size: 17, weight: .semibold, color: YBTheme.ink)
    private let countLabel = YBLabel("", size: 12, color: YBTheme.ink2, align: .right)
    private let listStack = UIStackView()
    private let moreButton = YBButton(title: "加载更多", bg: YBTheme.surface, fg: YBTheme.ink, fontSize: 13, height: 40, corner: YBTheme.radiusM)
    private let refresh = UIRefreshControl()

    private var tabs: [OpernTab] = []
    private var selectedTab = 0
    private var items: [OpernItem] = []
    private var page = 1
    private var totalPages = 1
    private var loading = false
    private var didLoadTabs = false
    private var fetchTabsTried = false
    private var loadToken = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("音悦宝")
        navigationItem.largeTitleDisplayMode = .never
        let scanBtn = UIBarButtonItem(image: UIImage(systemName: "qrcode.viewfinder", withConfiguration: UIImage.SymbolConfiguration(pointSize: 19, weight: .medium)), style: .plain, target: self, action: #selector(scanTapped))
        scanBtn.accessibilityLabel = "扫一扫"
        navigationItem.rightBarButtonItem = scanBtn

        ybInstallRoot(scroll)
        scroll.refreshControl = refresh
        refresh.tintColor = YBTheme.signal
        refresh.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)

        searchEntry.onTap = { [weak self] in
            guard let self = self else { return }
            self.ybPush(SearchViewController())
        }
        scroll.add(searchEntry)

        banner.addTarget(self, action: #selector(bannerTapped), for: .touchUpInside)
        scroll.add(banner)

        importButton.onTap = { [weak self] in self?.presentImportPicker() }
        let recHead = YBHStack([recentsHeader, YBSpacer(), importButton], spacing: 6)
        scroll.add(recHead)

        recentsScroll.translatesAutoresizingMaskIntoConstraints = false
        recentsScroll.showsHorizontalScrollIndicator = false
        recentsScroll.alwaysBounceHorizontal = true
        recentsStack.translatesAutoresizingMaskIntoConstraints = false
        recentsStack.axis = .horizontal
        recentsStack.spacing = 10
        recentsStack.alignment = .top
        recentsScroll.addSubview(recentsStack)
        NSLayoutConstraint.activate([
            recentsScroll.heightAnchor.constraint(equalToConstant: 106),
            recentsStack.leadingAnchor.constraint(equalTo: recentsScroll.leadingAnchor),
            recentsStack.trailingAnchor.constraint(equalTo: recentsScroll.trailingAnchor),
            recentsStack.topAnchor.constraint(equalTo: recentsScroll.topAnchor),
            recentsStack.bottomAnchor.constraint(equalTo: recentsScroll.bottomAnchor),
            recentsStack.heightAnchor.constraint(equalTo: recentsScroll.heightAnchor)
        ])
        scroll.add(recentsScroll)
        recentsEmpty.isHidden = true
        scroll.add(recentsEmpty)

        chipBar.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.selectedTab = i
            self.reload(reset: true)
        }
        scroll.add(chipBar)

        sectionTitle.text = "全部曲谱"
        scroll.add(YBHStack([sectionTitle, YBSpacer(), countLabel], spacing: 6))

        listStack.translatesAutoresizingMaskIntoConstraints = false
        listStack.axis = .vertical
        listStack.spacing = 8
        scroll.add(listStack)

        moreButton.onTap = { [weak self] in self?.loadMore() }
        scroll.add(moreButton)

        NotificationCenter.default.addObserver(self, selector: #selector(onLibraryChanged), name: .ybLibraryChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onDownloadChanged), name: .ybDownloadChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onTabsChanged), name: .ybTabsChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onConfigChanged), name: .ybHomeConfigChanged, object: nil)

        reloadRecents()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        ybSetupNav("音悦宝")
        reloadRecents()
        if !didLoadTabs {
            didLoadTabs = true
            applyCachedTabs()
        }
    }

    // MARK: - 导航动作
    @objc private func scanTapped() {
        let vc = ScannerViewController()
        vc.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(vc, animated: true)
    }

    @objc private func bannerTapped() {
        ybPush(CourseViewController())
    }

    private func presentImportPicker() {
        let picker = UIDocumentPickerViewController(documentTypes: ["com.lz.yuebao.ccmz", "public.data"], in: .import)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        picker.modalPresentationStyle = .fullScreen
        present(picker, animated: true, completion: nil)
    }

    // MARK: - 刷新
    @objc private func handleRefresh() {
        ApiClient.shared.fetchHomeConfig { _ in
            NotificationCenter.default.post(name: .ybHomeConfigChanged, object: nil)
        }
        if !tabs.isEmpty {
            loadPage(reset: true) { [weak self] in
                self?.refresh.endRefreshing()
            }
        } else {
            fetchTabs(force: true) { [weak self] in
                self?.refresh.endRefreshing()
            }
        }
    }

    @objc private func onLibraryChanged() { reloadRecents() }
    @objc private func onDownloadChanged() { if !items.isEmpty { renderList() } }
    @objc private func onTabsChanged() { applyCachedTabs() }
    @objc private func onConfigChanged() { banner.setNeedsLayout() }

    // MARK: - 最近曲目
    private func reloadRecents() {
        let recents = LibraryStore.shared.recentItems().prefix(10)
        recentsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if recents.isEmpty {
            recentsScroll.isHidden = true
            recentsEmpty.isHidden = false
            return
        }
        recentsScroll.isHidden = false
        recentsEmpty.isHidden = true
        for it in recents {
            let c = RecentCard(item: it)
            c.onTap = { [weak self] in
                guard let self = self else { return }
                PlayerLauncher.open(item: it, from: self)
            }
            recentsStack.addArrangedSubview(c)
        }
    }

    // MARK: - 分类与列表
    private func applyCachedTabs() {
        let cached = LibraryStore.shared.cachedTabs
        if cached.isEmpty {
            if !fetchTabsTried { fetchTabs(force: false, completion: nil) }
            chipBar.isHidden = true
            return
        }
        chipBar.isHidden = false
        let changed = tabs.map { $0.id } != cached.map { $0.id } || tabs.count != cached.count
        tabs = cached
        if selectedTab >= tabs.count { selectedTab = 0 }
        chipBar.setItems(tabs.map { $0.name }, selected: selectedTab)
        if changed || items.isEmpty {
            reload(reset: true)
        }
    }

    private func fetchTabs(force: Bool, completion: (() -> Void)?) {
        fetchTabsTried = true
        ApiClient.shared.fetchTabs { [weak self] list in
            guard let self = self else { completion?(); return }
            if !list.isEmpty {
                LibraryStore.shared.cacheTabs(list)
                self.tabs = list
                if self.selectedTab >= list.count { self.selectedTab = 0 }
                self.chipBar.isHidden = false
                self.chipBar.setItems(list.map { $0.name }, selected: self.selectedTab)
                self.loadPage(reset: true, completion: completion)
            } else {
                // 接口失败时使用内置分类兜底，保证页面可用
                if self.tabs.isEmpty {
                    let fallback = [OpernTab(id: 1, name: "电吹管", img: ""), OpernTab(id: 2, name: "萨克斯", img: ""), OpernTab(id: 3, name: "声乐", img: ""), OpernTab(id: 4, name: "重奏", img: ""), OpernTab(id: 6, name: "合唱", img: "")]
                    self.tabs = fallback
                    self.chipBar.isHidden = false
                    self.chipBar.setItems(fallback.map { $0.name }, selected: self.selectedTab)
                    self.loadPage(reset: true, completion: completion)
                } else {
                    completion?()
                }
            }
        }
    }

    private func reload(reset: Bool) {
        loadPage(reset: true, completion: nil)
    }

    private func loadMore() {
        guard !loading, page < totalPages else { return }
        loadPage(reset: false, completion: nil)
    }

    private func loadPage(reset: Bool, completion: (() -> Void)?) {
        guard !loading else { completion?(); return }
        guard selectedTab >= 0 && selectedTab < tabs.count else { completion?(); return }
        loading = true
        loadToken += 1
        let token = loadToken
        if reset {
            page = 1
            totalPages = 1
        }
        let reqPage = page
        let tab = tabs[selectedTab]
        updateFooter(loading: true)
        ApiClient.shared.fetchOpernList(tabId: tab.id, page: reqPage, size: 10) { [weak self] result in
            guard let self = self, token == self.loadToken else { completion?(); return }
            self.loading = false
            switch result {
            case .failure(let err):
                if reset { self.items = [] }
                self.renderList(message: "加载失败：\(err.localizedDescription)\n下拉可重试")
                self.moreButton.isHidden = true
                completion?()
            case .success(let p):
                if reset {
                    self.items = self.dedupe(p.items)
                } else {
                    self.items = self.dedupe(self.items + p.items)
                }
                self.page = reqPage
                self.totalPages = max(p.totalPages, reqPage)
                if !p.items.isEmpty { LibraryStore.shared.cacheOperns(p.items) }
                self.renderList(message: self.items.isEmpty ? "该分类暂无曲谱" : nil)
                if self.page < self.totalPages {
                    self.moreButton.isHidden = false
                    self.moreButton.setTitle("加载更多（\(self.page)/\(self.totalPages)）", for: .normal)
                } else {
                    self.moreButton.isHidden = true
                }
                completion?()
            }
        }
    }

    private func dedupe(_ list: [OpernItem]) -> [OpernItem] {
        var seen = Set<String>()
        var out: [OpernItem] = []
        for it in list where !it.learningId.isEmpty {
            if seen.insert(it.learningId).inserted { out.append(it) }
        }
        return out
    }

    private func updateFooter(loading: Bool) {
        if loading && items.isEmpty {
            moreButton.isHidden = false
            moreButton.setTitle("正在加载…", for: .normal)
        }
    }

    private func renderList(message: String? = nil) {
        countLabel.text = items.isEmpty ? "" : "共 \(items.count) 首"
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let msg = message {
            let l = YBLabel(msg, size: 13, color: YBTheme.ink2, lines: 0, align: .center)
            let wrap = UIView()
            wrap.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(l)
            NSLayoutConstraint.activate([
                l.leadingAnchor.constraint(equalTo: wrap.leadingAnchor),
                l.trailingAnchor.constraint(equalTo: wrap.trailingAnchor),
                l.topAnchor.constraint(equalTo: wrap.topAnchor, constant: 30),
                l.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -30)
            ])
            listStack.addArrangedSubview(wrap)
            moreButton.isHidden = true
            return
        }
        for it in items {
            let card = OpernCard()
            card.configure(it)
            card.onTap = { [weak self] in
                guard let self = self else { return }
                PlayerLauncher.open(item: it, from: self)
            }
            card.onMore = { [weak self] in self?.showMore(it) }
            listStack.addArrangedSubview(card)
        }
    }

    private func showMore(_ item: OpernItem) {
        let fav = LibraryStore.shared.isFavorite(item.learningId)
        var actions: [(title: String, style: UIAlertAction.Style, handler: () -> Void)] = []
        actions.append((fav ? "取消收藏" : "收藏", .default, { [weak self] in
            let added = LibraryStore.shared.toggleFavorite(item)
            YBToast(added ? "已收藏" : "已取消收藏", in: self?.view)
            self?.renderList()
        }))
        actions.append(("下载曲谱（主谱）", .default, { [weak self] in
            DownloadManager.shared.start(item: item, kind: .play)
            YBToast("已加入下载队列，可在「下载」页查看", in: self?.view)
        }))
        if item.hasAcc {
            actions.append(("下载伴奏", .default, { [weak self] in
                DownloadManager.shared.start(item: item, kind: .acc)
                YBToast("伴奏已加入下载队列", in: self?.view)
            }))
        }
        if item.hasSing {
            actions.append(("下载唱谱", .default, { [weak self] in
                DownloadManager.shared.start(item: item, kind: .sing)
                YBToast("唱谱已加入下载队列", in: self?.view)
            }))
        }
        ybActionSheet(title: item.name, actions: actions)
    }
}

extension HomeViewController: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        PlayerLauncher.importFile(url: url, from: self)
    }
}
