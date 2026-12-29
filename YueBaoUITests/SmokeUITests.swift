import XCTest

/// 模拟器冒烟测试：只验证 App 能启动，并通过真实点击走一遍主要页面，
/// 把每个页面截图作为 XCTAttachment 上传（由 CI 导出为 PNG）。
final class SmokeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launch()
        // 等启动和首页网络请求稳定（超时也不影响截图）
        _ = app.staticTexts["全部曲谱"].waitForExistence(timeout: 10)
        sleep(3)
    }

    // MARK: - 工具

    private func shot(_ name: String) {
        let att = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    private func tapTab(_ title: String) {
        let candidates = [
            app.tabBars.buttons[title].firstMatch,
            app.buttons[title].firstMatch
        ]
        for b in candidates where b.exists && b.isHittable {
            b.tap()
            sleep(2)
            return
        }
        // 某些 iPadOS 版本 tab 栏不在 tabBars / buttons 直接层级里，扩大搜索
        let any = app.descendants(matching: .any).matching(identifier: title).firstMatch
        if any.exists && any.isHittable {
            any.tap()
        }
        sleep(2)
    }

    /// 把元素滚动到可点击位置（最多 6 次滑动，先上后下）
    @discardableResult
    private func scrollToHittable(_ el: XCUIElement) -> Bool {
        if el.exists && el.isHittable { return true }
        for _ in 0..<4 {
            app.swipeUp()
            if el.exists && el.isHittable { return true }
        }
        for _ in 0..<4 {
            app.swipeDown()
            if el.exists && el.isHittable { return true }
        }
        return el.exists && el.isHittable
    }

    @discardableResult
    private func tapText(_ text: String, timeout: TimeInterval = 5) -> Bool {
        let el = app.staticTexts[text].firstMatch
        guard el.waitForExistence(timeout: timeout) else { return false }
        guard scrollToHittable(el) else { return false }
        el.tap()
        return true
    }

    private func goBack() {
        let nb = app.navigationBars.firstMatch
        let btn = nb.buttons["返回"].firstMatch
        if btn.exists && btn.isHittable {
            btn.tap()
        } else if nb.buttons.firstMatch.exists {
            nb.buttons.firstMatch.tap()
        }
        sleep(1)
    }

    // MARK: - 用例

    func testLayoutScreens() {
        // 01 首页（浅色，竖屏）
        shot("01-home-light")

        // 02 课程中心（点击首页 AI 陪练 Banner）
        if tapText("AI 陪练") {
            sleep(2)
            shot("02-course-center")
            goBack()
        }

        // 03 搜索页（点击首页搜索入口）
        if tapText("搜索你想要的内容") {
            sleep(1)
            shot("03-search")
            goBack()
        }

        // 04 发现
        tapTab("发现")
        shot("04-discover")

        // 05 下载
        tapTab("下载")
        shot("05-download")

        // 06 我的
        tapTab("我的")
        shot("06-mine-light")

        // 07 关于我们
        if tapText("关于我们") {
            sleep(1)
            shot("07-about")
            goBack()
        }

        // 08 深色模式（我的页开关）
        let sw = app.switches.firstMatch
        if sw.waitForExistence(timeout: 4) && scrollToHittable(sw) {
            sw.tap()
            sleep(1)
            shot("08-mine-dark")
            tapTab("首页")
            shot("09-home-dark")
            tapTab("发现")
            shot("10-discover-dark")
            tapTab("我的")
            if sw.exists && sw.isHittable { sw.tap() }
            sleep(1)
        }

        // 11 横屏（首页 / 发现 / 我的）
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        tapTab("首页")
        shot("11-home-landscape")
        tapTab("发现")
        shot("12-discover-landscape")
        tapTab("我的")
        shot("13-mine-landscape")
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }
}
