import UIKit

/// 「我上传的资源」：本地 .ccmz 曲谱包管理（选择文件导入 / 打开 / 删除）
final class UploadViewController: UIViewController, UIDocumentPickerDelegate {
    private let scroll = YBScrollStack(padding: UIEdgeInsets(top: 10, left: 16, bottom: 28, right: 16), spacing: 12)
    private let listStack = UIStackView()
    private let emptyLabel = YBLabel("还没有导入的曲谱\n点击上方按钮，从「文件」中选择 .ccmz 曲谱包", size: 13, color: YBTheme.ink2, lines: 0, align: .center)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("我上传的资源")
        navigationItem.largeTitleDisplayMode = .never
        ybInstallRoot(scroll)

        let info = YBCard(YBTheme.surface)
        let icon = UIImageView(image: UIImage(systemName: "tray.and.arrow.up", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .medium)))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = YBTheme.signal
        let title = YBLabel("本地曲谱导入", size: 15, weight: .semibold, color: YBTheme.ink)
        let sub = YBLabel("选择音悦宝 .ccmz 曲谱包后，会解包并保存在本机，可直接打开练习；也可以在首页点击「导入曲谱」，或在「文件」App 中直接点击 .ccmz 文件用音悦宝打开。", size: 12, color: YBTheme.ink2, lines: 0)
        let titleStack = YBVStack([title, sub], spacing: 4)
        let topRow = YBHStack([icon, titleStack], spacing: 10, alignment: .top)
        let pickBtn = YBButton(title: "选择 .ccmz 文件导入", bg: YBTheme.signal, fg: YBTheme.onSignal, fontSize: 14, height: 42, corner: YBTheme.radiusM)
        pickBtn.onTap = { [weak self] in self?.pickFile() }
        let st = YBVStack([topRow, pickBtn], spacing: 12)
        info.addSubview(st)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 28),
            icon.heightAnchor.constraint(equalToConstant: 28),
            st.leadingAnchor.constraint(equalTo: info.leadingAnchor, constant: 16),
            st.trailingAnchor.constraint(equalTo: info.trailingAnchor, constant: -16),
            st.topAnchor.constraint(equalTo: info.topAnchor, constant: 14),
            st.bottomAnchor.constraint(equalTo: info.bottomAnchor, constant: -16)
        ])
        scroll.add(info)

        let head = YBLabel("本地曲谱", size: 16, weight: .semibold, color: YBTheme.ink)
        scroll.add(head)
        listStack.translatesAutoresizingMaskIntoConstraints = false
        listStack.axis = .vertical
        listStack.spacing = 8
        scroll.add(listStack)
        scroll.add(emptyLabel)

        NotificationCenter.default.addObserver(self, selector: #selector(reloadList), name: .ybLibraryChanged, object: nil)
        reloadList()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadList()
    }

    private func pickFile() {
        let picker = UIDocumentPickerViewController(documentTypes: ["com.lz.yuebao.ccmz", "public.data"], in: .import)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        picker.modalPresentationStyle = .fullScreen
        present(picker, animated: true, completion: nil)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        PlayerLauncher.importFile(url: url, from: self)
    }

    @objc private func reloadList() {
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let items = LibraryStore.shared.imports
        emptyLabel.isHidden = !items.isEmpty
        for d in items {
            let id = d.s("id")
            let name = d.s("name").isEmpty ? "未命名曲谱" : d.s("name")
            let date = d.d("date")
            let row = ImportRowView(id: id, name: name, date: date)
            row.onOpen = { [weak self] in
                guard let self = self else { return }
                PlayerLauncher.openImport(id: id, name: name, from: self)
            }
            row.onDelete = { [weak self] in
                guard let self = self else { return }
                self.ybConfirm("删除导入的曲谱", "确定删除「\(name)」及其解包文件吗？", okTitle: "删除", destructive: true) {
                    LibraryStore.shared.removeImport(id: id)
                }
            }
            listStack.addArrangedSubview(row)
        }
    }
}

final class ImportRowView: UIView {
    var onOpen: (() -> Void)?
    var onDelete: (() -> Void)?
    private let card = YBCard(YBTheme.surface)

    init(id: String, name: String, date: Double) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        let btn = UIButton(type: .custom)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.addTarget(self, action: #selector(openTapped), for: .touchUpInside)
        card.addSubview(btn)
        let icon = UIImageView(image: UIImage(systemName: "music.note.list", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor = YBTheme.signal
        icon.contentMode = .scaleAspectFit
        icon.isUserInteractionEnabled = false
        btn.addSubview(icon)
        let nameLabel = YBLabel(name, size: 15, weight: .semibold, color: YBTheme.ink, lines: 2)
        nameLabel.isUserInteractionEnabled = false
        btn.addSubview(nameLabel)
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        let dateText = date > 0 ? df.string(from: Date(timeIntervalSince1970: date)) : ""
        let sub = YBLabel("\(id) · \(dateText)", size: 11, color: YBTheme.ink2)
        sub.isUserInteractionEnabled = false
        btn.addSubview(sub)
        let del = YBButton(icon: "trash", title: nil, tint: YBTheme.danger, bg: YBTheme.ground, fontSize: 12, height: 34)
        del.onTap = { [weak self] in self?.onDelete?() }
        card.addSubview(del)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            card.heightAnchor.constraint(greaterThanOrEqualToConstant: 66),
            btn.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            btn.topAnchor.constraint(equalTo: card.topAnchor),
            btn.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            btn.trailingAnchor.constraint(equalTo: del.leadingAnchor, constant: -4),
            icon.leadingAnchor.constraint(equalTo: btn.leadingAnchor, constant: 12),
            icon.centerYAnchor.constraint(equalTo: btn.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24),
            nameLabel.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            nameLabel.trailingAnchor.constraint(equalTo: btn.trailingAnchor, constant: -8),
            nameLabel.topAnchor.constraint(equalTo: btn.topAnchor, constant: 12),
            sub.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            sub.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),
            sub.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 2),
            sub.bottomAnchor.constraint(lessThanOrEqualTo: btn.bottomAnchor, constant: -10),
            del.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            del.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            del.widthAnchor.constraint(equalToConstant: 38),
            del.heightAnchor.constraint(equalToConstant: 36)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    @objc private func openTapped() { onOpen?() }
}
