import UIKit

// 临时占位（稍后替换为完整实现）
final class MainTabBarController: UITabBarController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        let defs: [(String, String)] = [("首页", "house.fill"), ("发现", "square.grid.2x2.fill"), ("下载", "arrow.down.circle.fill"), ("我的", "person.crop.circle.fill")]
        viewControllers = defs.map { (t, ic) in
            let vc = UIViewController()
            vc.view.backgroundColor = YBTheme.ground
            let l = YBLabel(t, size: 20, weight: .semibold, color: YBTheme.ink)
            vc.view.addSubview(l)
            NSLayoutConstraint.activate([
                l.centerXAnchor.constraint(equalTo: vc.view.centerXAnchor),
                l.centerYAnchor.constraint(equalTo: vc.view.centerYAnchor)
            ])
            vc.tabBarItem = UITabBarItem(title: t, image: UIImage(systemName: ic), selectedImage: nil)
            return UINavigationController(rootViewController: vc)
        }
    }
}
