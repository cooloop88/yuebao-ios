import UIKit

final class MainTabBarController: UITabBarController {

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        YBAppearance.setup()

        let home = UINavigationController(rootViewController: HomeViewController())
        let discover = UINavigationController(rootViewController: DiscoverViewController())
        let download = UINavigationController(rootViewController: DownloadViewController())
        let mine = UINavigationController(rootViewController: MineViewController())

        let defs: [(UINavigationController, String, String, String)] = [
            (home, "首页", "house", "house.fill"),
            (discover, "发现", "square.grid.2x2", "square.grid.2x2.fill"),
            (download, "下载", "arrow.down.circle", "arrow.down.circle.fill"),
            (mine, "我的", "person.crop.circle", "person.crop.circle.fill")
        ]
        for (nav, title, img, sel) in defs {
            nav.tabBarItem = UITabBarItem(title: title, image: UIImage(systemName: img), selectedImage: UIImage(systemName: sel))
        }
        viewControllers = [home, discover, download, mine]

        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: .ybThemeChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(openOpernId(_:)), name: .ybOpenOpernId, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(openWeb(_:)), name: .ybOpenWeb, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(importFile(_:)), name: .ybImportFile, object: nil)

        // 预取首页配置（配色、发现页标题等）
        ApiClient.shared.fetchHomeConfig { _ in
            NotificationCenter.default.post(name: .ybHomeConfigChanged, object: nil)
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return Skin.dark ? .lightContent : .darkContent
    }

    private var currentNav: UINavigationController? {
        return selectedViewController as? UINavigationController
    }

    private func topVC() -> UIViewController? {
        guard let nav = currentNav else { return nil }
        var top: UIViewController = nav
        if let p = nav.presentedViewController { top = p }
        return top
    }

    @objc private func themeChanged() {
        YBAppearance.setup()
        tabBar.setNeedsLayout()
        tabBar.setNeedsDisplay()
        view.backgroundColor = YBTheme.ground
        setNeedsStatusBarAppearanceUpdate()
        viewControllers?.forEach { $0.setNeedsStatusBarAppearanceUpdate() }
    }

    @objc private func openOpernId(_ n: Notification) {
        guard let id = n.object as? String, let nav = currentNav else { return }
        nav.popToRootViewController(animated: false)
        topVC()?.dismiss(animated: false, completion: nil)
        let hud = YBHUD.show("正在查找曲谱…", in: nav.view)
        ApiClient.shared.findOpern(learningId: id) { [weak self, weak nav] item in
            hud.hide()
            guard let nav = nav else { return }
            guard let item = item else {
                nav.viewControllers.first?.ybAlert("未找到曲谱", "没有找到编号为 \(id) 的曲谱，可能已下架或链接无效")
                return
            }
            self?.selectedIndex = 0
            PlayerLauncher.open(item: item, from: nav.viewControllers.first ?? nav)
        }
    }

    @objc private func openWeb(_ n: Notification) {
        guard let url = n.object as? URL, let nav = currentNav else { return }
        let top = topVC() ?? nav
        top.ybPush(WebViewController(url: url))
    }

    @objc private func importFile(_ n: Notification) {
        guard let url = n.object as? URL, let nav = currentNav else { return }
        let top = topVC() ?? nav
        if let presented = nav.presentedViewController {
            presented.dismiss(animated: false) {
                PlayerLauncher.importFile(url: url, from: nav.viewControllers.first ?? nav)
            }
            return
        }
        _ = top
        PlayerLauncher.importFile(url: url, from: nav.viewControllers.first ?? nav)
    }
}
