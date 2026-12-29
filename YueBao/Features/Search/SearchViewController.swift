import UIKit

final class SearchViewController: UIViewController, UISearchBarDelegate {
    private let searchBar = UISearchBar()
    private let scroll = YBScrollStack(padding: UIEdgeInsets(top: 8, left: 16, bottom: 28, right: 16), spacing: 10)
    private let historyTitle = YBLabel("搜索历史", size: 13, weight: .semibold, color: YBTheme.ink2)
    private let clearHistoryButton = YBButton(title: "清空", bg: .clear, fg: YBTheme.ink2, fontSize: 12, height: 28)
    private let historyScroll = UIScrollView()
    private let historyStack = UIStackView()
    private let historyWrap = UIView()
    private let categoryTitle = YBLabel("热门分类", size: 13, weight: .semibold, color: YBTheme.ink2)
    private let categoryWrap = UIView()
    private let resultTitle = YBLabel("搜索结果", size: 13, weight: .semibold, color: YBTheme.ink2)
    private let resultStack = UIStackView()
    private let statusLabel = YBLabel("", size: 13, color: YBTheme.ink2, lines: 0, align: .center)

    private var results: [OpernItem] = []
    private var query = ""
    private var debounce: Timer?
    private var didFetchIndex = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        navigationItem.title = "搜索"
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.backBarButtonItem = UIBarButtonItem(title: "返回", style: .plain, target: nil, action: nil)

        let top = UIView()
        top.translatesAutoresizingMaskIntoConstraints = false
        top.backgroundColor = YBTheme.ground
        view.addSubview(top)
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        searchBar.searchBarStyle = .minimal
        searchBar.placeholder = "搜索你想要的内容"
        searchBar.returnKeyType = .search
        searchBar.delegate = self
        searchBar.tintColor = YBTheme.signal
        searchBar.backgroundImage = UIImage()
        searchBar.isTranslucent = false
        let tf = searchBar.searchTextField
        tf.textColor = YBTheme.ink.resolved()
        tf.backgroundColor = YBTheme.surface.resolved()
        tf.layer.cornerRadius = YBTheme.radiusM
        tf.layer.cornerCurve = .continuous
        tf.layer.masksToBounds = true
        tf.font = UIFont.systemFont(ofSize: 14)
        tf.attributedPlaceholder = NSAttributedString(string: "搜索你想要的内容", attributes: [.foregroundColor: YBTheme.ink3.resolved()])
        tf.subviews.forEach { v in
            if let sv = v as? UIImageView { sv.tintColor = YBTheme.ink2 }
        }
        top.addSubview(searchBar)
        NSLayoutConstraint.activate([
            top.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            top.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            top.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: top.leadingAnchor, constant: 8),
            searchBar.trailingAnchor.constraint(equalTo: top.trailingAnchor, constant: -8),
            searchBar.topAnchor.constraint(equalTo: top.topAnchor, constant: 2),
            searchBar.bottomAnchor.constraint(equalTo: top.bottomAnchor, constant: -2)
        ])

        view.addSubview(scroll)
        scroll.topAnchor.constraint(equalTo: top.bottomAnchor).isActive = true
        scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor).isActive = true
        scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor).isActive = true
        scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor).isActive = true

        clearHistoryButton.onTap = { [weak self] in
            LibraryStore.shared.clearSearchHistory()
            self?.buildHistory()
        }
        scroll.add(YBHStack([historyTitle, YBSpacer(), clearHistoryButton], spacing: 6))

        historyScroll.translatesAutoresizingMaskIntoConstraints = false
        historyScroll.showsHorizontalScrollIndicator = false
        historyScroll.alwaysBounceHorizontal = true
        historyStack.translatesAutoresizingMaskIntoConstraints = false
        historyStack.axis = .horizontal
        historyStack.spacing = 8
        historyStack.alignment = .center
        historyScroll.addSubview(historyStack)
        NSLayoutConstraint.activate([
            historyScroll.heightAnchor.constraint(equalToConstant: 40),
            historyStack.leadingAnchor.constraint(equalTo: historyScroll.leadingAnchor),
            historyStack.trailingAnchor.constraint(equalTo: historyScroll.trailingAnchor),
            historyStack.topAnchor.constraint(equalTo: historyScroll.topAnchor),
            historyStack.bottomAnchor.constraint(equalTo: historyScroll.bottomAnchor),
            historyStack.heightAnchor.constraint(equalTo: historyScroll.heightAnchor)
        ])
        scroll.add(historyScroll)

        scroll.add(categoryTitle)
        let catBar = YBChipBar()
        catBar.onSelect = { [weak self] i in
            let tabs = LibraryStore.shared.cachedTabs
            guard i < tabs.count else { return }
            self?.runSearch(tabs[i].name)
        }
        let tabs = LibraryStore.shared.cachedTabs
        if !tabs.isEmpty {
            catBar.setItems(tabs.map { $0.name }, selected: -1)
        } else {
            catBar.setItems(["电吹管", "萨克斯", "声乐", "重奏", "合唱"], selected: -1)
        }
        scroll.add(catBar)

        scroll.add(resultTitle)
        resultTitle.text = "热门推荐"
        resultStack.translatesAutoresizingMaskIntoConstraints = false
        resultStack.axis = .vertical
        resultStack.spacing = 8
        scroll.add(resultStack)
        scroll.add(statusLabel)
        statusLabel.isHidden = true

        NotificationCenter.default.addObserver(self, selector: #selector(onDownloadChanged), name: .ybDownloadChanged, object: nil)

        buildHistory()
        buildHot()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        searchBar.becomeFirstResponder()
        fetchIndexIfNeeded()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        debounce?.invalidate()
        debounce = nil
        searchBar.resignFirstResponder()
    }

    @objc private func onDownloadChanged() {
        if query.isEmpty { buildHot() } else { renderResults() }
    }

    // MARK: - 本地索引（缓存全部曲谱）
    private func fetchIndexIfNeeded() {
        if didFetchIndex { return }
        didFetchIndex = true
        var tabs = LibraryStore.shared.cachedTabs.map { $0.id }
        if tabs.isEmpty { tabs = [1, 2, 3, 4, 6] }
        if LibraryStore.shared.allCachedOperns().count > 200 { return }
        for t in tabs {
            ApiClient.shared.fetchOpernList(tabId: t, page: 1, size: 50) { res in
                if case .success(let p) = res, !p.items.isEmpty {
                    LibraryStore.shared.cacheOperns(p.items)
                    if !self.query.isEmpty { self.performSearch(self.query) }
                }
            }
        }
    }

    // MARK: - 搜索
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        debounce?.invalidate()
        let text = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            query = ""
            results = []
            resultTitle.text = "热门推荐"
            buildHistory()
            buildHot()
            return
        }
        debounce = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: false) { [weak self] _ in
            self?.runSearch(text)
        }
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let text = (searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searchBar.resignFirstResponder()
        LibraryStore.shared.addSearch(text)
        buildHistory()
        runSearch(text)
    }

    private func runSearch(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        query = t
        if searchBar.text != t { searchBar.text = t }
        performSearch(t)
    }

    private func performSearch(_ text: String) {
        resultTitle.text = "搜索结果"
        let all = LibraryStore.shared.allCachedOperns()
        let kw = text.lowercased()
        var matched = all.filter { $0.matches(kw) }
        matched.sort { a, b in
            let an = a.name.lowercased().contains(kw) ? 0 : 1
            let bn = b.name.lowercased().contains(kw) ? 0 : 1
            if an != bn { return an < bn }
            return (Int(a.hitNum) ?? 0) > (Int(b.hitNum) ?? 0)
        }
        // 去重
        var seen = Set<String>()
        results = matched.filter { seen.insert($0.learningId).inserted }
        // 本地没有结果时，尝试把关键词当作曲谱编号查找
        if results.isEmpty, let id = DeepLink.opernId(from: text) {
            statusLabel.text = "正在按编号查找…"
            statusLabel.isHidden = false
            resultStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
            ApiClient.shared.findOpern(learningId: id) { [weak self] item in
                guard let self = self, self.query == text else { return }
                self.results = item.map { [$0] } ?? []
                self.renderResults()
            }
            return
        }
        renderResults()
    }

    private func renderResults() {
        resultStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if results.isEmpty {
            statusLabel.text = "未找到与「\(query)」相关的曲谱\n可以换一个关键词，或直接输入曲谱编号/扫码打开"
            statusLabel.isHidden = false
            return
        }
        statusLabel.isHidden = true
        for it in results.prefix(80) {
            let card = OpernCard()
            card.configure(it)
            card.onTap = { [weak self] in
                guard let self = self else { return }
                LibraryStore.shared.addSearch(self.query)
                PlayerLauncher.open(item: it, from: self)
            }
            card.onMore = { [weak self] in self?.showMore(it) }
            resultStack.addArrangedSubview(card)
        }
    }

    // MARK: - 历史与热门
    private func buildHistory() {
        let hist = LibraryStore.shared.searchHistory
        historyStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        clearHistoryButton.isHidden = hist.isEmpty
        if hist.isEmpty {
            let l = YBLabel("暂无搜索历史", size: 12, color: YBTheme.ink3)
            historyStack.addArrangedSubview(l)
            return
        }
        for h in hist {
            let b = YBChipButton(title: h, size: 12, height: 32)
            b.onTap = { [weak self] in
                LibraryStore.shared.addSearch(h)
                self?.runSearch(h)
            }
            historyStack.addArrangedSubview(b)
        }
    }

    private func buildHot() {
        resultStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let pool = LibraryStore.shared.allCachedOperns()
        let sorted = pool.sorted { (Int($0.hitNum) ?? 0) > (Int($1.hitNum) ?? 0) }
        let top = Array(sorted.prefix(8))
        if top.isEmpty {
            statusLabel.text = "暂无推荐数据，输入关键词搜索试试"
            statusLabel.isHidden = false
            return
        }
        statusLabel.isHidden = true
        for it in top {
            let card = OpernCard()
            card.configure(it)
            card.onTap = { [weak self] in
                guard let self = self else { return }
                PlayerLauncher.open(item: it, from: self)
            }
            card.onMore = { [weak self] in self?.showMore(it) }
            resultStack.addArrangedSubview(card)
        }
    }

    private func showMore(_ item: OpernItem) {
        let fav = LibraryStore.shared.isFavorite(item.learningId)
        ybActionSheet(title: item.name, actions: [
            (fav ? "取消收藏" : "收藏", .default, { [weak self] in
                let added = LibraryStore.shared.toggleFavorite(item)
                YBToast(added ? "已收藏" : "已取消收藏", in: self?.view)
            }),
            ("打开曲谱", .default, { [weak self] in
                guard let self = self else { return }
                PlayerLauncher.open(item: item, from: self)
            }),
            ("下载曲谱（主谱）", .default, { [weak self] in
                DownloadManager.shared.start(item: item, kind: .play)
                YBToast("已加入下载队列", in: self?.view)
            })
        ])
    }
}
