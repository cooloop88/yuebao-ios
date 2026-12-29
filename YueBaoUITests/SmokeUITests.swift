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
        _ = app.staticTexts["全部曲谱"].waitForExistence(timeout: 8)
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
        let inTabBar = app.tabBars.buttons[title].firstMatch
        if inTabBar.waitForExistence(timeout: 4) {
            inTabBar.tap()
        } else {
            let b = app.buttons[title].firstMatch
            if b.waitForExistence(timeout: 3) { b.tap() }
        }
        sleep(2)
    }

    @discardableResult
    private func tapText(_ text: String, timeout: TimeInterval = 5) -> Bool {
        let el = app.staticTexts[text].firstMatch
        guard el.waitForExistence(timeout: timeout) else { return false }
        var tries = 0
        while !el.isHittable && tries < 4 {
            app.swipeUp()
            tries += 1
        }
        guard el.isHittable else { return false }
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
        if sw.waitForExistence(timeout: 4) {
            if !sw.isHittable { app.swipeUp() }
            if sw.isHittable {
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
