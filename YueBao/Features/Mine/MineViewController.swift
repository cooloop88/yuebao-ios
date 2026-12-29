import UIKit

enum YBLegal {
    static let base = "https://cc.lzjoy.com/public/web/webmobile/AppInfo/"
    static let privacy = base + "yyxk_privacy_yy.html"
    static let protocolURL = base + "yyxk_protocol_yy.html"
    static let userInfo = base + "yyxk_userinfo_yy.html"
    static let thirdShare = base + "yyxk_third_yy.html"
    static let version = "V1.1.2"
    static let recordNo = "沪ICP备2025113804号-2A"
}

enum YBWebLink {
    /// 解析 yuebao://web/site?url=... 或 http(s) 链接
    static func resolve(_ raw: String) -> URL? {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if t.hasPrefix("yuebao://") {
            guard let comps = URLComponents(string: t), let v = comps.queryItems?.first(where: { $0.name == "url" || $0.name == "link" })?.value else { return nil }
            t = v
        }
        var guardCount = 0
        while !(t.hasPrefix("http://") || t.hasPrefix("https://")), guardCount < 3 {
            guard let dec = t.removingPercentEncoding, dec != t else { break }
            t = dec
            guardCount += 1
        }
        if t.hasPrefix("http://") || t.hasPrefix("https://") { return URL(string: t) }
        return nil
    }
}

final class MineViewController: UIViewController {
    private let scroll = YBScrollStack(padding: UIEdgeInsets(top: 12, left: 16, bottom: 28, right: 16), spacing: 12)
    private let statDownload = YBLabel("0", size: 20, weight: .bold, color: YBTheme.signal, align: .center)
    private let statFav = YBLabel("0", size: 20, weight: .bold, color: YBTheme.signal, align: .center)
    private let statImport = YBLabel("0", size: 20, weight: .bold, color: YBTheme.signal, align: .center)
    private let themeToggle = YBToggleRow(title: "深色皮肤", isOn: false)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("我的")
        navigationItem.largeTitleDisplayMode = .never
        ybInstallRoot(scroll)

        // 头部
        let header = YBCard(YBTheme.surface)
        let icon = UIImageView(image: UIImage(named: "app_icon"))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.contentMode = .scaleAspectFill
        icon.layer.cornerRadius = 14
        icon.layer.cornerCurve = .continuous
        icon.clipsToBounds = true
        let name = YBLabel("音悦宝", size: 20, weight: .bold, color: YBTheme.ink)
        let sub = YBLabel("版本 \(YBLegal.version) · 曲谱练习与 AI 陪练", size: 12, color: YBTheme.ink2)
        let tag = YBChip(text: "本地优先 · 无需登录", color: YBTheme.signal, bg: YBTheme.signalSoft, size: 11)
        let tagWrap = YBHStack([tag, YBSpacer()], spacing: 0)
        let titleStack = YBVStack([name, sub, tagWrap], spacing: 5, alignment: .fill)
        let headerStack = YBHStack([icon, titleStack], spacing: 14, alignment: .center)
        header.addSubview(headerStack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 60),
            icon.heightAnchor.constraint(equalToConstant: 60),
            headerStack.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16),
            headerStack.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
            headerStack.topAnchor.constraint(equalTo: header.topAnchor, constant: 16),
            headerStack.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -16)
        ])
        scroll.add(header)

        // 本地统计
        let statsCard = YBCard(YBTheme.surface)
        let names = ["已下载曲谱", "我的收藏", "本地导入"]
        let statCols = [statDownload, statFav, statImport].enumerated().map { (i, v) -> UIView in
            let l = YBLabel(names[i], size: 12, color: YBTheme.ink2, align: .center)
            return YBVStack([v, l], spacing: 4, alignment: .center)
        }
        let statsStack = UIStackView(arrangedSubviews: statCols)
        statsStack.translatesAutoresizingMaskIntoConstraints = false
        statsStack.axis = .horizontal
        statsStack.distribution = .fillEqually
        statsStack.alignment = .center
        statsCard.addSubview(statsStack)
        NSLayoutConstraint.activate([
            statsStack.leadingAnchor.constraint(equalTo: statsCard.leadingAnchor, constant: 8),
            statsStack.trailingAnchor.constraint(equalTo: statsCard.trailingAnchor, constant: -8),
            statsStack.topAnchor.constraint(equalTo: statsCard.topAnchor, constant: 14),
            statsStack.bottomAnchor.constraint(equalTo: statsCard.bottomAnchor, constant: -14)
        ])
        scroll.add(statsCard)

        // 外观
        themeToggle.toggle.isOn = Skin.dark
        themeToggle.onChange = { on in
            Skin.dark = on
        }
        let themeCard = YBCard(YBTheme.surface)
        let themeInner = YBVStack([themeToggle], spacing: 0)
        themeCard.addSubview(themeInner)
        NSLayoutConstraint.activate([
            themeInner.leadingAnchor.constraint(equalTo: themeCard.leadingAnchor, constant: 14),
            themeInner.trailingAnchor.constraint(equalTo: themeCard.trailingAnchor, constant: -14),
            themeInner.topAnchor.constraint(equalTo: themeCard.topAnchor, constant: 4),
            themeInner.bottomAnchor.constraint(equalTo: themeCard.bottomAnchor, constant: -4)
        ])
        scroll.add(themeCard)

        // 列表
        let upload = YBListRow(icon: "tray.and.arrow.up", title: "我上传的资源")
        upload.onTap = { [weak self] in
            guard let self = self else { return }
            self.ybPush(UploadViewController())
        }
        let about = YBListRow(icon: "info.circle", title: "关于我们")
        about.onTap = { [weak self] in
            guard let self = self else { return }
            self.ybPush(AboutViewController())
        }
        let privacy = YBListRow(icon: "lock.shield", title: "隐私协议")
        privacy.onTap = { [weak self] in self?.openWeb(YBLegal.privacy) }
        let protocolRow = YBListRow(icon: "doc.text", title: "用户协议")
        protocolRow.onTap = { [weak self] in self?.openWeb(YBLegal.protocolURL) }
        let userInfo = YBListRow(icon: "list.bullet.rectangle", title: "个人信息收集清单")
        userInfo.onTap = { [weak self] in self?.openWeb(YBLegal.userInfo) }
        let third = YBListRow(icon: "person.2", title: "个人信息第三方合作共享")
        third.onTap = { [weak self] in self?.openWeb(YBLegal.thirdShare) }
        let clear = YBListRow(icon: "trash", title: "清除缓存的封面图片", iconColor: YBTheme.ink2)
        clear.onTap = { [weak self] in
            self?.ybConfirm("清除缓存", "将清除已缓存的封面图片（不影响已下载曲谱），确定继续？", okTitle: "清除", destructive: true) {
                let fm = FileManager.default
                if let items = try? fm.contentsOfDirectory(at: AppPaths.images, includingPropertiesForKeys: nil) {
                    for u in items { try? fm.removeItem(at: u) }
                }
                YBToast("缓存已清除", in: self?.view)
            }
        }
        scroll.add(YBCardList([upload, about, privacy, protocolRow, userInfo, third, clear]))

        // 说明
        let foot = YBLabel("曲谱与音频资源版权归原作者所有\n本应用仅供个人学习与练习使用，请勿用于商业传播", size: 11, color: YBTheme.ink3, lines: 0, align: .center)
        scroll.add(foot)

        NotificationCenter.default.addObserver(self, selector: #selector(refreshStats), name: .ybDownloadChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshStats), name: .ybLibraryChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onThemeChanged), name: .ybThemeChanged, object: nil)
        refreshStats()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        ybSetupNav("我的")
        refreshStats()
        themeToggle.toggle.isOn = Skin.dark
    }

    private func openWeb(_ s: String) {
        guard let u = URL(string: s) else { return }
        ybPush(WebViewController(url: u))
    }

    @objc private func refreshStats() {
        statDownload.text = "\(LibraryStore.shared.downloadedRecords().count)"
        statFav.text = "\(LibraryStore.shared.favoriteItems().count)"
        statImport.text = "\(LibraryStore.shared.imports.count)"
    }

    @objc private func onThemeChanged() {
        themeToggle.toggle.isOn = Skin.dark
    }
}

/// 关于我们
final class AboutViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("关于我们")
        let scroll = YBScrollStack(padding: UIEdgeInsets(top: 28, left: 24, bottom: 28, right: 24), spacing: 14)
        ybInstallRoot(scroll)

        let icon = UIImageView(image: UIImage(named: "app_icon"))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.contentMode = .scaleAspectFill
        icon.layer.cornerRadius = 18
        icon.layer.cornerCurve = .continuous
        icon.clipsToBounds = true
        let iconWrap = YBHStack([icon], spacing: 0, alignment: .center)
        scroll.add(iconWrap)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 84),
            icon.heightAnchor.constraint(equalToConstant: 84)
        ])

        let name = YBLabel("音悦宝", size: 24, weight: .bold, color: YBTheme.ink, align: .center)
        let ver = YBLabel("版本号：\(YBLegal.version)", size: 13, color: YBTheme.ink2, align: .center)
        let rec = YBLabel("备案号：\(YBLegal.recordNo)", size: 12, color: YBTheme.ink2, align: .center)
        scroll.add(name)
        scroll.add(ver)
        scroll.add(rec)

        let intro = YBCard(YBTheme.surface)
        let introText = YBLabel("音悦宝是一款面向乐器与声乐爱好者的曲谱练习工具，支持五线谱 / 简谱显示、分手与分声部练习、变速变调、伴奏与唱谱、AB 与乐句循环、节拍器、调音器以及 AI 实时陪练。\n\n本版本为个人学习用途的 iOS 重制版：移除账号与付费相关功能，曲谱资源来自音悦宝在线接口与本地导入的 .ccmz 曲谱包，所有资源仅缓存在本机，不会上传或分发。", size: 13, color: YBTheme.ink2, lines: 0)
        intro.addSubview(introText)
        NSLayoutConstraint.activate([
            introText.leadingAnchor.constraint(equalTo: intro.leadingAnchor, constant: 16),
            introText.trailingAnchor.constraint(equalTo: intro.trailingAnchor, constant: -16),
            introText.topAnchor.constraint(equalTo: intro.topAnchor, constant: 16),
            introText.bottomAnchor.constraint(equalTo: intro.bottomAnchor, constant: -16)
        ])
        scroll.add(intro)

        let privacy = YBListRow(icon: "lock.shield", title: "隐私协议")
        privacy.onTap = { [weak self] in self?.openWeb(YBLegal.privacy) }
        let protocolRow = YBListRow(icon: "doc.text", title: "用户协议")
        protocolRow.onTap = { [weak self] in self?.openWeb(YBLegal.protocolURL) }
        let userInfo = YBListRow(icon: "list.bullet.rectangle", title: "个人信息收集清单")
        userInfo.onTap = { [weak self] in self?.openWeb(YBLegal.userInfo) }
        let third = YBListRow(icon: "person.2", title: "个人信息第三方合作共享")
        third.onTap = { [weak self] in self?.openWeb(YBLegal.thirdShare) }
        scroll.add(YBCardList([privacy, protocolRow, userInfo, third]))

        let copy = YBLabel("© 2026 音悦宝 · 个人学习版", size: 11, color: YBTheme.ink3, align: .center)
        scroll.add(copy)
    }

    private func openWeb(_ s: String) {
        guard let u = URL(string: s) else { return }
        ybPush(WebViewController(url: u))
    }
}
