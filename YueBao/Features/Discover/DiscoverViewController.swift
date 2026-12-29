import UIKit

/// 发现页两列卡片
final class DiscoverCard: UIControl {
    private let card = YBCard(YBTheme.surface)
    private let cover = YBCoverView()
    private let badge = YBChip(text: "", color: .white, bg: UIColor(white: 0.05, alpha: 0.62), size: 10)
    private let nameLabel = YBLabel("", size: 15, weight: .semibold, color: YBTheme.ink, lines: 2)
    private let authorLabel = YBLabel("", size: 11, color: YBTheme.ink2, lines: 1)
    private let metaStack = UIStackView()
    private let stateLabel = YBLabel("", size: 11, weight: .medium, color: YBTheme.ink2)
    private let downloadButton = UIButton(type: .custom)
    private let checkView = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
    private let progressBar = UIProgressView(progressViewStyle: .default)

    var item: OpernItem
    var onOpen: (() -> Void)?
    var onDownload: (() -> Void)?

    init(item: OpernItem) {
        self.item = item
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        card.isUserInteractionEnabled = false
        card.addSubview(cover)
        cover.clipsToBounds = true
        cover.layer.cornerRadius = 0
        cover.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        badge.textAlignment = .center
        card.addSubview(badge)
        card.addSubview(nameLabel)
        card.addSubview(authorLabel)
        metaStack.translatesAutoresizingMaskIntoConstraints = false
        metaStack.axis = .horizontal
        metaStack.spacing = 4
        metaStack.alignment = .center
        card.addSubview(metaStack)
        card.addSubview(stateLabel)
        checkView.translatesAutoresizingMaskIntoConstraints = false
        checkView.tintColor = YBTheme.success
        card.addSubview(checkView)
        downloadButton.translatesAutoresizingMaskIntoConstraints = false
        downloadButton.tintColor = YBTheme.signal
        downloadButton.addTarget(self, action: #selector(downloadTapped), for: .touchUpInside)
        addSubview(downloadButton)
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.progressTintColor = YBTheme.signal
        progressBar.trackTintColor = YBTheme.line
        progressBar.isHidden = true
        card.addSubview(progressBar)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            cover.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            cover.topAnchor.constraint(equalTo: card.topAnchor),
            cover.heightAnchor.constraint(equalToConstant: 108),
            badge.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 6),
            badge.topAnchor.constraint(equalTo: card.topAnchor, constant: 6),
            nameLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            nameLabel.topAnchor.constraint(equalTo: cover.bottomAnchor, constant: 8),
            nameLabel.heightAnchor.constraint(equalToConstant: 38),
            authorLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            authorLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),
            authorLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            metaStack.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            metaStack.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -8),
            metaStack.topAnchor.constraint(equalTo: authorLabel.bottomAnchor, constant: 6),
            metaStack.heightAnchor.constraint(equalToConstant: 20),
            stateLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            stateLabel.topAnchor.constraint(equalTo: metaStack.bottomAnchor, constant: 8),
            stateLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
            downloadButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            downloadButton.centerYAnchor.constraint(equalTo: stateLabel.centerYAnchor),
            downloadButton.widthAnchor.constraint(equalToConstant: 34),
            downloadButton.heightAnchor.constraint(equalToConstant: 34),
            checkView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            checkView.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            checkView.widthAnchor.constraint(equalToConstant: 18),
            checkView.heightAnchor.constraint(equalToConstant: 18),
            progressBar.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            progressBar.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            progressBar.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -3)
        ])
        cover.imageURL = item.imageUrl
        nameLabel.text = item.name.isEmpty ? "未命名曲谱" : item.name
        let composer = item.composer.trimmingCharacters(in: .whitespacesAndNewlines)
        authorLabel.text = composer.isEmpty ? "佚名" : composer.replacingOccurrences(of: "\n", with: " · ")
        badge.text = item.opernTypeDesc.isEmpty ? item.categoryName : item.opernTypeDesc
        badge.isHidden = (badge.text ?? "").isEmpty
        metaStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if !item.tonality.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: item.tonality, color: YBTheme.signal, bg: YBTheme.signalSoft, size: 10))
        }
        if !item.difficultyGrade.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: "难度 \(item.difficultyGrade)", color: YBTheme.ink2, bg: YBTheme.ground, size: 10))
        }
        if !item.instrumentDesc.isEmpty {
            metaStack.addArrangedSubview(YBChip(text: item.instrumentDesc, color: YBTheme.ink2, bg: YBTheme.ground, size: 10))
        }
        refreshState()
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool { didSet { card.alpha = isHighlighted ? 0.75 : 1.0 } }

    @objc private func tapped() { onOpen?() }
    @objc private func downloadTapped() { onDownload?() }

    func refreshState() {
        let rec = LibraryStore.shared.record(item.learningId)
        let s = rec?.play ?? AssetState()
        let iconCfg = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        if s.isDone {
            stateLabel.text = "已下载 · 点击打开"
            stateLabel.textColor = YBTheme.success
            stateLabel.isHidden = false
            downloadButton.setImage(UIImage(systemName: "checkmark.circle.fill", withConfiguration: iconCfg), for: .normal)
            downloadButton.tintColor = YBTheme.success
            checkView.isHidden = false
            progressBar.isHidden = true
        } else if s.state == "downloading" || s.state == "queued" {
            let p = s.progress
            stateLabel.text = s.state == "queued" ? "排队中…" : "下载中 \(Int(p * 100))%"
            stateLabel.textColor = YBTheme.signal
            stateLabel.isHidden = false
            downloadButton.setImage(UIImage(systemName: "pause.circle.fill", withConfiguration: iconCfg), for: .normal)
            downloadButton.tintColor = YBTheme.signal
            checkView.isHidden = true
            progressBar.isHidden = p <= 0
            progressBar.progress = Float(p)
        } else if s.state == "paused" {
            stateLabel.text = "已暂停，点击继续下载"
            stateLabel.textColor = YBTheme.ink2
            stateLabel.isHidden = false
            downloadButton.setImage(UIImage(systemName: "arrow.down.circle.fill", withConfiguration: iconCfg), for: .normal)
            downloadButton.tintColor = YBTheme.signal
            checkView.isHidden = true
            progressBar.isHidden = true
        } else {
            stateLabel.text = s.state == "failed" ? "下载失败，点击重试" : "未下载"
            stateLabel.textColor = s.state == "failed" ? YBTheme.danger : YBTheme.ink2
            stateLabel.isHidden = false
            downloadButton.setImage(UIImage(systemName: "arrow.down.circle", withConfiguration: iconCfg), for: .normal)
            downloadButton.tintColor = YBTheme.signal
            checkView.isHidden = true
            progressBar.isHidden = true
        }
    }
}

final class DiscoverViewController: UIViewController {
    private let scroll = YBScrollStack(padding: UIEdgeInsets(top: 8, left: 16, bottom: 28, right: 16), spacing: 12)
    private let chipBar = YBChipBar()
    private let tipLabel = YBLabel("精选体验曲目，点击卡片即可下载并打开曲谱练习", size: 12, color: YBTheme.ink2, lines: 0)
    private let gridStack = UIStackView()
    private let moreButton = YBButton(title: "加载更多", bg: YBTheme.surface, fg: YBTheme.ink, fontSize: 13, height: 40, corner: YBTheme.radiusM)
    private let refresh = UIRefreshControl()

    private var tabs: [OpernTab] = []
    private var selectedTab = 0
    private var items: [OpernItem] = []
    private var cards: [String: DiscoverCard] = [:]
    private var page = 1
    private var totalPages = 1
    private var loading = false
    private var loadToken = 0
    private var didLoad = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybInstallRoot(scroll)
        scroll.refreshControl = refresh
        refresh.tintColor = YBTheme.signal
        refresh.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)

        chipBar.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.selectedTab = i
            self.loadPage(reset: true)
        }
        scroll.add(chipBar)
        scroll.add(tipLabel)
        gridStack.translatesAutoresizingMaskIntoConstraints = false
        gridStack.axis = .vertical
        gridStack.spacing = 10
        gridStack.alignment = .fill
        scroll.add(gridStack)
        moreButton.onTap = { [weak self] in self?.loadMore() }
        moreButton.isHidden = true
        scroll.add(moreButton)

        NotificationCenter.default.addObserver(self, selector: #selector(onConfigChanged), name: .ybHomeConfigChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onDownloadChanged), name: .ybDownloadChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onTabsChanged), name: .ybTabsChanged, object: nil)
        updateTitle()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateTitle()
        if !didLoad {
            didLoad = true
            storeTabs()
            if tabs.isEmpty {
                fetchTabs()
            } else {
                loadPage(reset: true)
            }
        }
    }

    private func updateTitle() {
        let t = LibraryStore.shared.homeConfig.findTitle
        ybSetupNav(t.isEmpty ? "体验曲目" : t)
    }

    @objc private func onConfigChanged() { updateTitle() }
    @objc private func onTabsChanged() {
        let cached = LibraryStore.shared.cachedTabs
        if !cached.isEmpty { storeTabs(); loadPage(reset: true) }
    }
    @objc private func onDownloadChanged() {
        for (_, c) in cards { c.refreshState() }
    }

    @objc private func handleRefresh() {
        if tabs.isEmpty {
            fetchTabs()
        } else {
            loadPage(reset: true, completion: { [weak self] in self?.refresh.endRefreshing() })
        }
    }

    private func storeTabs() {
        let cached = LibraryStore.shared.cachedTabs
        guard !cached.isEmpty else { return }
        let changed = cached.map { $0.id } != tabs.map { $0.id }
        tabs = cached
        if selectedTab >= tabs.count { selectedTab = 0 }
        chipBar.isHidden = false
        chipBar.setItems(tabs.map { $0.name }, selected: selectedTab)
        if changed { loadPage(reset: true) }
    }

    private func fetchTabs() {
        ApiClient.shared.fetchTabs { [weak self] list in
            guard let self = self else { return }
            if !list.isEmpty {
                LibraryStore.shared.cacheTabs(list)
                self.tabs = list
                self.chipBar.isHidden = false
                self.chipBar.setItems(list.map { $0.name }, selected: 0)
                self.loadPage(reset: true)
            } else {
                let fallback = [OpernTab(id: 1, name: "电吹管", img: ""), OpernTab(id: 2, name: "萨克斯", img: ""), OpernTab(id: 3, name: "声乐", img: ""), OpernTab(id: 4, name: "重奏", img: ""), OpernTab(id: 6, name: "合唱", img: "")]
                self.tabs = fallback
                self.chipBar.isHidden = false
                self.chipBar.setItems(fallback.map { $0.name }, selected: 0)
                self.loadPage(reset: true)
            }
        }
    }

    private func loadMore() {
        guard !loading, page < totalPages else { return }
        loadPage(reset: false)
    }

    private func loadPage(reset: Bool, completion: (() -> Void)? = nil) {
        guard !loading, selectedTab < tabs.count else { completion?(); return }
        loading = true
        loadToken += 1
        let token = loadToken
        if reset { page = 1; totalPages = 1 }
        let reqPage = page
        let tab = tabs[selectedTab]
        ApiClient.shared.fetchOpernList(tabId: tab.id, page: reqPage, size: 10) { [weak self] result in
            guard let self = self, token == self.loadToken else { completion?(); return }
            self.loading = false
            switch result {
            case .failure(let err):
                if reset { self.items = [] }
                self.render(error: err.localizedDescription)
            case .success(let p):
                if reset { self.items = self.dedupe(p.items) } else { self.items = self.dedupe(self.items + p.items) }
                self.page = reqPage
                self.totalPages = max(p.totalPages, reqPage)
                if !p.items.isEmpty { LibraryStore.shared.cacheOperns(p.items) }
                self.render(error: nil)
            }
            completion?()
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

    private func render(error: String?) {
        gridStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        cards = [:]
        if let err = error, items.isEmpty {
            let l = YBLabel("加载失败：\(err)\n下拉可重试", size: 13, color: YBTheme.ink2, lines: 0, align: .center)
            gridStack.addArrangedSubview(l)
            moreButton.isHidden = true
            return
        }
        if items.isEmpty {
            let l = YBLabel("该分类暂无曲目，去其他分类看看吧", size: 13, color: YBTheme.ink2, lines: 0, align: .center)
            let wrap = UIView()
            wrap.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(l)
            NSLayoutConstraint.activate([
                l.leadingAnchor.constraint(equalTo: wrap.leadingAnchor),
                l.trailingAnchor.constraint(equalTo: wrap.trailingAnchor),
                l.topAnchor.constraint(equalTo: wrap.topAnchor, constant: 40),
                l.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -40)
            ])
            gridStack.addArrangedSubview(wrap)
            moreButton.isHidden = true
            return
        }
        var i = 0
        while i < items.count {
            let row = UIStackView()
            row.translatesAutoresizingMaskIntoConstraints = false
            row.axis = .horizontal
            row.spacing = 10
            row.alignment = .top
            row.distribution = .fillEqually
            for j in 0..<2 {
                if i + j < items.count {
                    let it = items[i + j]
                    let c = DiscoverCard(item: it)
                    c.onOpen = { [weak self] in
                        guard let self = self else { return }
                        PlayerLauncher.open(item: it, from: self)
                    }
                    c.onDownload = { [weak self] in self?.downloadTapped(it) }
                    row.addArrangedSubview(c)
                    cards[it.learningId] = c
                } else {
                    let ph = UIView()
                    ph.translatesAutoresizingMaskIntoConstraints = false
                    row.addArrangedSubview(ph)
                }
            }
            gridStack.addArrangedSubview(row)
            i += 2
        }
        moreButton.isHidden = !(page < totalPages)
        if page < totalPages {
            moreButton.setTitle("加载更多（\(page)/\(totalPages)）", for: .normal)
        }
    }

    private func downloadTapped(_ item: OpernItem) {
        let rec = LibraryStore.shared.record(item.learningId)
        let s = rec?.play ?? AssetState()
        if s.isDone {
            YBToast("已下载，点击卡片打开", in: view)
            return
        }
        if s.state == "downloading" || s.state == "queued" {
            DownloadManager.shared.pause(id: item.learningId, kind: .play)
            refreshCardInPlace(item.learningId)
            return
        }
        DownloadManager.shared.start(item: item, kind: .play)
        refreshCardInPlace(item.learningId)
    }

    private func refreshCardInPlace(_ id: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.cards[id]?.refreshState()
        }
    }
}
