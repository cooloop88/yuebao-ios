import UIKit
import WebKit

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    let url: URL
    private let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    private let progress = UIProgressView(progressViewStyle: .bar)
    private var progressObs: NSKeyValueObservation?
    private var titleObs: NSKeyValueObservation?
    private var stateView: YBStateView!

    init(url: URL) {
        self.url = url
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = YBTheme.ground
        ybSetupNav("加载中…")
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = UIBarButtonItem(image: UIImage(systemName: "arrow.clockwise"), style: .plain, target: self, action: #selector(reload))
        let refreshItem = navigationItem.rightBarButtonItem
        refreshItem?.accessibilityLabel = "刷新"

        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = YBTheme.ground
        webView.scrollView.backgroundColor = YBTheme.ground
        webView.allowsBackForwardNavigationGestures = true
        view.addSubview(webView)
        progress.translatesAutoresizingMaskIntoConstraints = false
        progress.progressTintColor = YBTheme.signal
        progress.trackTintColor = .clear
        view.addSubview(progress)
        stateView = YBStateView(icon: "exclamationmark.triangle", title: "页面加载失败", subtitle: "请检查网络连接后重试", actionTitle: "重新加载", onAction: { [weak self] in self?.load() })
        stateView.isHidden = true
        view.addSubview(stateView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            progress.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progress.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            progress.heightAnchor.constraint(equalToConstant: 2),
            stateView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stateView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        progressObs = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let p = Float(wv.estimatedProgress)
                self.progress.setProgress(p, animated: true)
                self.progress.isHidden = p >= 0.999
            }
        }
        titleObs = webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
            DispatchQueue.main.async {
                if let t = wv.title, !t.isEmpty { self?.navigationItem.title = t }
            }
        }
        load()
    }

    deinit {
        progressObs?.invalidate()
        titleObs?.invalidate()
    }

    private func load() {
        stateView.isHidden = true
        webView.isHidden = false
        progress.isHidden = false
        progress.setProgress(0, animated: false)
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        webView.load(req)
    }

    @objc private func reload() {
        load()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        progress.isHidden = true
        if let t = webView.title, !t.isEmpty { navigationItem.title = t }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showError(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        // 取消/重复请求不提示
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        showError(error)
    }

    private func showError(_ error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        progress.isHidden = true
        stateView.isHidden = false
        webView.isHidden = true
    }

    // 支持 target=_blank
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let u = navigationAction.request.url {
            webView.load(URLRequest(url: u))
        }
        return nil
    }
}
