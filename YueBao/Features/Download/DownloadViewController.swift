import UIKit

private struct TaskKey: Hashable {
    let id: String
    let kind: AssetKind
}

/// 下载中/暂停/失败 任务行
final class DownloadTaskRow: UIView {
    let key: TaskKey
    private let item: OpernItem
    private let nameLabel = YBLabel("", size: 15, weight: .semibold, color: YBTheme.ink, lines: 1)
    private let statusLabel = YBLabel("", size: 12, color: YBTheme.ink2, lines: 1)
    private let kindChip = YBChip(text: "", color: YBTheme.signal, bg: YBTheme.signalSoft, size: 10)
    private let bar = UIProgressView(progressViewStyle: .default)
    private let actionButton: YBButton
    private let cancelButton: YBButton
    private let iconView = UIImageView(image: UIImage(systemName: "arrow.down.circle"))
    var onAction: (() -> Void)?
    var onCancel: (() -> Void)?

    init(rec: DownloadRecord, kind: AssetKind) {
        self.key = TaskKey(id: rec.learningId, kind: kind)
        self.item = OpernItem(raw: rec.item)
        actionButton = YBButton(title: "暂停", bg: YBTheme.ground, fg: YBTheme.ink, fontSize: 12, height: 32, corner: YBTheme.radiusM)
        cancelButton = YBButton(icon: "xmark", title: nil, tint: YBTheme.ink2, bg: YBTheme.ground, fontSize: 12, height: 32)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let card = YBCard(YBTheme.surface)
        addSubview(card)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.tintColor = YBTheme.signal
        iconView.contentMode = .scaleAspectFit
        card.addSubview(iconView)
        card.addSubview(nameLabel)
        nameLabel.text = item.name.isEmpty ? "未命名曲谱" : item.name
        kindChip.text = kind.title
        card.addSubview(kindChip)
        addSubviewWrap(card, statusLabel)
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.progressTintColor = YBTheme.signal
        bar.trackTintColor = YBTheme.line
        card.addSubview(bar)
        actionButton.onTap = { [weak self] in self?.onAction?() }
        cancelButton.onTap = { [weak self] in self?.onCancel?() }
        card.addSubview(actionButton)
        card.addSubview(cancelButton)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            iconView.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            iconView.widthAnchor.constraint(equalToConstant: 26),
            iconView.heightAnchor.constraint(equalToConstant: 26),
            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            nameLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: kindChip.leadingAnchor, constant: -6),
            kindChip.trailingAnchor.constraint(lessThanOrEqualTo: cancelButton.leadingAnchor, constant: -4),
            kindChip.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            statusLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 3),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -6),
            bar.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            bar.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            bar.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            cancelButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            cancelButton.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),
            cancelButton.widthAnchor.constraint(equalToConstant: 34),
            actionButton.trailingAnchor.constraint(equalTo: cancelButton.leadingAnchor, constant: -6),
            actionButton.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),
            actionButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 52)
        ])
        update(rec: rec)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func addSubviewWrap(_ card: UIView, _ v: UIView) {
        v.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(v)
    }

    func update(rec: DownloadRecord) {
        let s = rec.asset(key.kind)
        let state = s.state
        switch state {
        case "downloading":
            actionButton.setTitle("暂停", for: .normal)
            if s.total > 0 {
                let mb = Double(s.received) / 1048576.0
                let tot = Double(s.total) / 1048576.0
                statusLabel.text = String(format: "下载中 %.1f / %.1f MB", mb, tot)
                bar.progress = Float(min(1, max(0, s.progress)))
            } else if s.progress > 0 {
                statusLabel.text = "下载中 \(Int(s.progress * 100))%"
                bar.progress = Float(s.progress)
            } else {
                statusLabel.text = "下载中…"
                bar.progress = 0
            }
            bar.isHidden = false
            statusLabel.textColor = YBTheme.ink2
            actionButton.isHidden = false
            actionButton.alpha = 1
        case "queued":
            actionButton.setTitle("暂停", for: .normal)
            statusLabel.text = "排队中…"
            statusLabel.textColor = YBTheme.ink2
            bar.isHidden = true
            actionButton.isHidden = false
        case "paused":
            actionButton.setTitle("继续", for: .normal)
            let p = s.progress > 0 ? "（\(Int(s.progress * 100))%）" : (s.received > 0 ? "（\(String(format: "%.1f", Double(s.received) / 1048576.0)) MB）" : "")
            statusLabel.text = "已暂停\(p)"
            statusLabel.textColor = YBTheme.ink2
            bar.isHidden = true
            actionButton.isHidden = false
        case "failed":
            actionButton.setTitle("重试", for: .normal)
            statusLabel.text = "下载失败：\(s.error.isEmpty ? "未知错误" : s.error)"
            statusLabel.textColor = YBTheme.danger
            bar.isHidden = true
            actionButton.isHidden = false
        default:
            actionButton.setTitle("重试", for: .normal)
            statusLabel.text = "等待下载"
            statusLabel.textColor = YBTheme.ink2
            bar.isHidden = true
        }
    }
}

/// 已下载曲谱行
final class DownloadedRow: UIView {
    let card = OpernCard()
    private let chipsRow = UIStackView()
    private let item: OpernItem
    let rec: DownloadRecord
    private var editing: Bool
    private let deleteHint = YBLabel("管理模式下点击卡片可删除本地下载", size: 11, color: YBTheme.danger)

    var onOpen: (() -> Void)?
    var onMore: (() -> Void)?
    var onDelete: (() -> Void)?

    init(rec: DownloadRecord, editing: Bool) {
        self.rec = rec
        self.item = OpernItem(raw: rec.item)
        self.editing = editing
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        card.configure(item, showMore: !editing)
        chipsRow.translatesAutoresizingMaskIntoConstraints = false
        chipsRow.axis = .horizontal
        chipsRow.spacing = 6
        chipsRow.alignment = .center
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        wrap.addSubview(chipsRow)
        for kind in AssetKind.allCases {
            let done = rec.asset(kind).isDone
            if done || kind == .play {
                let c = YBChip(text: (done ? "✓ " : "○ ") + kind.title, color: done ? YBTheme.success : YBTheme.ink3, bg: YBTheme.ground, size: 11)
                chipsRow.addArrangedSubview(c)
            }
        }
        addSubview(wrap)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            chipsRow.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 14),
            chipsRow.topAnchor.constraint(equalTo: wrap.topAnchor, constant: 0),
            chipsRow.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -8),
            wrap.leadingAnchor.constraint(equalTo: leadingAnchor),
            wrap.trailingAnchor.constraint(equalTo: trailingAnchor),
            wrap.topAnchor.constraint(equalTo: card.bottomAnchor, constant: -2),
            wrap.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        card.onTap = { [weak self] in
            guard let self = self else { return }
            if self.editing { self.onDelete?() } else { self.onOpen?() }
        }
        card.onMore = { [weak self] in self?.onMore?() }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

final class DownloadViewController: UIViewController {
    private let scroll = YBScrollStack(padding: UIEdgeInsets(top: 8, left: 16, bottom: 28, right: 16), spacing: 10)
    private let chipBar = YBChipBar()
    private let listStack = UIStackView()
    private var mode = 0            // 0 已下载 1 下载中
    private var editingMode = false
    private var taskRows: [TaskKey: DownloadTaskRow] = [:]
    private var taskOrder: [TaskKey] = []
    private var doneRecordIds: [String] = []
    private var doneEditingState: Bool = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("我的下载")
        ybInstallRoot(scroll)
        chipBar.scroll.isScrollEnabled = false
        scroll.add(chipBar)
        listStack.translatesAutoresizingMaskIntoConstraints = false
        listStack.axis = .vertical
        listStack.spacing = 10
        scroll.add(listStack)
        chipBar.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.mode = i
            self.updateEditButton()
            self.reload(force: true)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(onDownloadChanged), name: .ybDownloadChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        ybSetupNav("我的下载")
        reload(force: true)
    }

    private func updateEditButton() {
        if mode == 0 {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: editingMode ? "完成" : "管理", style: .plain, target: self, action: #selector(toggleEdit))
        } else {
            navigationItem.rightBarButtonItem = editingMode ? UIBarButtonItem(title: "完成", style: .plain, target: self, action: #selector(toggleEdit)) : nil
        }
    }

    @objc private func toggleEdit() {
        editingMode = !editingMode
        updateEditButton()
        reload(force: true)
    }

    @objc private func onDownloadChanged() {
        reload(force: false)
    }

    private func hasPending(_ rec: DownloadRecord) -> Bool {
        for k in AssetKind.allCases {
            let s = rec.asset(k)
            if !s.isDone && (s.state == "downloading" || s.state == "queued" || s.state == "paused" || s.state == "failed") { return true }
        }
        return false
    }

    private func pendingKeys(_ records: [DownloadRecord]) -> [TaskKey] {
        var out: [TaskKey] = []
        for rec in records {
            for k in AssetKind.allCases {
                let s = rec.asset(k)
                if !s.isDone && (s.state == "downloading" || s.state == "queued" || s.state == "paused" || s.state == "failed") {
                    out.append(TaskKey(id: rec.learningId, kind: k))
                }
            }
        }
        return out
    }

    /// 原地更新任务行，必要时重建
    private func reload(force: Bool) {
        let records = LibraryStore.shared.allRecords
        let doneRecs = records.filter { $0.play.isDone || $0.acc.isDone || $0.sing.isDone }
        let keys = pendingKeys(records)
        let chipChanged = updateChipTitles(done: doneRecs.count, pending: keys.count)
        if mode == 0 {
            let ids = doneRecs.map { $0.learningId }
            if force || doneEditingState != editingMode || ids != doneRecordIds || chipChanged {
                doneRecordIds = ids
                doneEditingState = editingMode
                rebuildDone(doneRecs)
            }
        } else {
            let existing = taskOrder
            if force || existing != keys || chipChanged {
                if existing != keys {
                    taskRows = [:]
                    rebuildTasks(records, keys: keys)
                } else {
                    for rec in records {
                        for k in AssetKind.allCases {
                            if let row = taskRows[TaskKey(id: rec.learningId, kind: k)] { row.update(rec: rec) }
                        }
                    }
                }
            } else {
                for rec in records {
                    for k in AssetKind.allCases {
                        if let row = taskRows[TaskKey(id: rec.learningId, kind: k)] { row.update(rec: rec) }
                    }
                }
            }
        }
    }

    private func updateChipTitles(done: Int, pending: Int) -> Bool {
        let titles = ["已下载 \(done)", "下载中 \(pending)"]
        let current = chipBar.stack.arrangedSubviews.compactMap { ($0 as? UIButton)?.title(for: .normal) }
        if current == titles { return false }
        chipBar.setItems(titles, selected: mode)
        return true
    }

    private func rebuildDone(_ records: [DownloadRecord]) {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        taskRows = [:]
        taskOrder = []
        if records.isEmpty {
            addEmpty(icon: "arrow.down.circle", title: "暂无已下载数据", subtitle: "在首页或发现页下载曲谱后，可离线练习与播放", actionTitle: "去发现页看看") { [weak self] in
                self?.tabBarController?.selectedIndex = 1
            }
            return
        }
        for rec in records {
            let row = DownloadedRow(rec: rec, editing: editingMode)
            let item = OpernItem(raw: rec.item)
            row.onOpen = { [weak self] in
                guard let self = self else { return }
                PlayerLauncher.open(item: item, from: self)
            }
            row.onMore = { [weak self] in self?.showMore(rec: rec, item: item) }
            row.onDelete = { [weak self] in
                guard let self = self else { return }
                self.ybConfirm("删除下载", "确定删除「\(item.name)」的本地下载（主谱、伴奏、唱谱）？", okTitle: "删除", destructive: true) {
                    DownloadManager.shared.cancel(id: item.learningId, kind: .play)
                    DownloadManager.shared.cancel(id: item.learningId, kind: .acc)
                    DownloadManager.shared.cancel(id: item.learningId, kind: .sing)
                    LibraryStore.shared.removeRecord(item.learningId)
                }
            }
            listStack.addArrangedSubview(row)
        }
    }

    private func rebuildTasks(_ records: [DownloadRecord], keys: [TaskKey]) {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        taskRows = [:]
        taskOrder = keys
        if keys.isEmpty {
            addEmpty(icon: "checkmark.circle", title: "暂无下载任务", subtitle: "已下载的曲谱可在「已下载」中查看", actionTitle: nil, onAction: nil)
            return
        }
        for key in keys {
            guard let rec = records.first(where: { $0.learningId == key.id }) else { continue }
            let row = DownloadTaskRow(rec: rec, kind: key.kind)
            row.onAction = { [weak self] in self?.toggleTask(key) }
            row.onCancel = { [weak self] in self?.cancelTask(key) }
            taskRows[key] = row
            listStack.addArrangedSubview(row)
        }
    }

    private func toggleTask(_ key: TaskKey) {
        guard let rec = LibraryStore.shared.record(key.id) else { return }
        let s = rec.asset(key.kind)
        let item = OpernItem(raw: rec.item)
        if s.state == "downloading" || s.state == "queued" {
            DownloadManager.shared.pause(id: key.id, kind: key.kind)
        } else {
            // 暂停/失败/重试
            if s.state == "failed" {
                DownloadManager.shared.cancel(id: key.id, kind: key.kind)
            }
            DownloadManager.shared.start(item: item, kind: key.kind)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.reload(force: false) }
    }

    private func cancelTask(_ key: TaskKey) {
        ybConfirm("取消下载", "确定取消该下载任务吗？", okTitle: "取消任务", destructive: true) {
            DownloadManager.shared.cancel(id: key.id, kind: key.kind)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.reload(force: true) }
        }
    }

    private func addEmpty(icon: String, title: String, subtitle: String, actionTitle: String?, onAction: (() -> Void)?) {
        let state = YBStateView(icon: icon, title: title, subtitle: subtitle, actionTitle: actionTitle, onAction: onAction)
        let wrap = UIView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        wrap.addSubview(state)
        NSLayoutConstraint.activate([
            wrap.heightAnchor.constraint(equalToConstant: max(360, (UIScreen.main.bounds.height - 260))),
            state.centerXAnchor.constraint(equalTo: wrap.centerXAnchor),
            state.centerYAnchor.constraint(equalTo: wrap.centerYAnchor),
            state.leadingAnchor.constraint(equalTo: wrap.leadingAnchor),
            state.trailingAnchor.constraint(equalTo: wrap.trailingAnchor)
        ])
        listStack.addArrangedSubview(wrap)
    }

    private func showMore(rec: DownloadRecord, item: OpernItem) {
        let id = item.learningId
        var actions: [(title: String, style: UIAlertAction.Style, handler: () -> Void)] = []
        actions.append(("打开曲谱", .default, { [weak self] in
            guard let self = self else { return }
            PlayerLauncher.open(item: item, from: self)
        }))
        if rec.play.isDone {
            actions.append(("删除主谱下载", .destructive, { [weak self] in
                DownloadManager.shared.deleteDownloaded(id: id, kind: .play)
                _ = self
            }))
        }
        if rec.acc.isDone {
            actions.append(("删除伴奏下载", .destructive, { _ in DownloadManager.shared.deleteDownloaded(id: id, kind: .acc) }))
        } else if item.hasAcc {
            actions.append(("下载伴奏", .default, { _ in DownloadManager.shared.start(item: item, kind: .acc) }))
        }
        if rec.sing.isDone {
            actions.append(("删除唱谱下载", .destructive, { _ in DownloadManager.shared.deleteDownloaded(id: id, kind: .sing) }))
        } else if item.hasSing {
            actions.append(("下载唱谱", .default, { _ in DownloadManager.shared.start(item: item, kind: .sing) }))
        }
        actions.append(("删除全部下载", .destructive, { [weak self] in
            guard let self = self else { return }
            self.ybConfirm("删除下载", "确定删除「\(item.name)」的全部本地下载？", okTitle: "删除", destructive: true) {
                DownloadManager.shared.cancel(id: id, kind: .play)
                DownloadManager.shared.cancel(id: id, kind: .acc)
                DownloadManager.shared.cancel(id: id, kind: .sing)
                LibraryStore.shared.removeRecord(id)
            }
        }))
        ybActionSheet(title: item.name, actions: actions)
    }
}
