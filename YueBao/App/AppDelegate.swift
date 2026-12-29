import UIKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 应用级设置：深浅色皮肤、音频会话
        Skin.apply()
        AudioSessionManager.configure()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let cfg = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        cfg.delegateClass = SceneDelegate.self
        return cfg
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        return DeepLink.handle(url: url)
    }
}

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let win = UIWindow(windowScene: windowScene)
        win.backgroundColor = YBTheme.ground
        win.rootViewController = MainTabBarController()
        win.makeKeyAndVisible()
        self.window = win
        Skin.apply()
        // 冷启动通过文件打开（.ccmz）由 scene openURLContexts 处理
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url {
            _ = DeepLink.handle(url: url)
        }
    }
}

enum DeepLink {
    /// 处理外部链接，例如 yuebao://... 或扫码得到的曲谱链接 http://t.lzjoy.com/c/opern/id/<id>
    @discardableResult
    static func handle(url: URL) -> Bool {
        if url.isFileURL {
            NotificationCenter.default.post(name: .ybImportFile, object: url)
            return true
        }
        let s = url.absoluteString
        if let id = DeepLink.opernId(from: s) {
            NotificationCenter.default.post(name: .ybOpenOpernId, object: id)
            return true
        }
        if url.scheme == "yuebao", url.host == "web", let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let target = comps.queryItems?.first(where: { $0.name == "url" })?.value, let u = URL(string: target) {
            NotificationCenter.default.post(name: .ybOpenWeb, object: u)
            return true
        }
        return false
    }

    /// 从曲谱二维码链接中解析 learning_id，支持 t.lzjoy.com/c/opern/id/<id> 以及纯数字
    static func opernId(from string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if trimmed.range(of: "^[0-9]{4,}$", options: .regularExpression) != nil { return trimmed }
        if let r = trimmed.range(of: "/c/opern/id/([0-9]+)", options: .regularExpression) {
            let sub = String(trimmed[r])
            if let n = sub.range(of: "[0-9]+$", options: .regularExpression) { return String(sub[n]) }
        }
        if let comps = URLComponents(string: trimmed), let id = comps.queryItems?.first(where: { $0.name == "learning_id" || $0.name == "id" })?.value, !id.isEmpty {
            return id
        }
        return nil
    }
}

extension Notification.Name {
    static let ybImportFile = Notification.Name("yb.importFile")
    static let ybOpenOpernId = Notification.Name("yb.openOpernId")
    static let ybOpenWeb = Notification.Name("yb.openWeb")
    static let ybThemeChanged = Notification.Name("yb.themeChanged")
    static let ybDownloadChanged = Notification.Name("yb.downloadChanged")
    static let ybLibraryChanged = Notification.Name("yb.libraryChanged")
    static let ybPlayerPrefsChanged = Notification.Name("yb.playerPrefsChanged")
    static let ybAudioInterrupted = Notification.Name("yb.audioInterrupted")
    static let ybHomeConfigChanged = Notification.Name("yb.homeConfigChanged")
    static let ybTabsChanged = Notification.Name("yb.tabsChanged")
}

enum AudioSessionManager {
    static func configure() {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try s.setActive(true)
        } catch {
            // 音频会话配置失败不影响界面浏览
        }
    }

    static func setRecordCategory() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try? s.setActive(true)
    }

    static func setPlaybackCategory() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? s.setActive(true)
    }
}

import AVFoundation
