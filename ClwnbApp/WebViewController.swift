import UIKit
import WebKit

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private let startURLString: String
    private(set) var webView: WKWebView!
    private let loadingOverlay = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let loadingLabel = UILabel()
    private let errorLabel = UILabel()

    private static let injectionJS = """
    (function () {
      if (document.getElementById('clw-app-shell-style')) { return; }
      var style = document.createElement('style');
      style.id = 'clw-app-shell-style';
      style.textContent = '.drawer-profile, .acct-row, .drawer-admin { display: none !important; } ' +
        '.orbs { display: none !important; } ' +
        '.drawer { padding-bottom: 118px !important; } ' +
        '.app-promo { display: none !important; } ' +
        '@media (prefers-color-scheme: dark) { html, body { background: #000 !important; background-image: none !important; } } ' +
        '@media (prefers-color-scheme: light) { html, body { background: #fff !important; background-image: none !important; } }';
      (document.head || document.documentElement).appendChild(style);

      var p = location.pathname;
      if (p.endsWith('/ai.html') || p.endsWith('/profile.html') || location.search.indexOf('inApp=1') >= 0) {
        document.querySelectorAll('.topbar').forEach(function (el) { el.style.display = 'none'; });
      }
    })();
    """

    init(urlString: String) {
        self.startURLString = urlString
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true
        config.userContentController.addUserScript(
            WKUserScript(source: Self.injectionJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        webView.scrollView.backgroundColor = .systemBackground
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        self.webView = webView

        let refresh = UIRefreshControl()
        refresh.tintColor = .label
        refresh.addTarget(self, action: #selector(refreshPulled), for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        setupLoadingOverlay()
        setupErrorLabel()

        if let url = URL(string: startURLString) {
            webView.load(URLRequest(url: url))
        }
    }

    private func setupLoadingOverlay() {
        loadingOverlay.translatesAutoresizingMaskIntoConstraints = false
        loadingOverlay.layer.cornerRadius = 20
        loadingOverlay.layer.cornerCurve = .continuous
        loadingOverlay.clipsToBounds = true
        view.addSubview(loadingOverlay)

        spinner.translatesAutoresizingMaskIntoConstraints = false
        spinner.color = .label
        spinner.startAnimating()
        loadingOverlay.contentView.addSubview(spinner)

        loadingLabel.translatesAutoresizingMaskIntoConstraints = false
        loadingLabel.text = "正在打开 陈LWの小站…"
        loadingLabel.textColor = .secondaryLabel
        loadingLabel.font = .systemFont(ofSize: 13, weight: .medium)
        loadingLabel.textAlignment = .center
        loadingOverlay.contentView.addSubview(loadingLabel)

        NSLayoutConstraint.activate([
            loadingOverlay.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingOverlay.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            loadingOverlay.widthAnchor.constraint(greaterThanOrEqualToConstant: 176),
            spinner.topAnchor.constraint(equalTo: loadingOverlay.contentView.topAnchor, constant: 18),
            spinner.centerXAnchor.constraint(equalTo: loadingOverlay.contentView.centerXAnchor),
            loadingLabel.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 10),
            loadingLabel.leadingAnchor.constraint(equalTo: loadingOverlay.contentView.leadingAnchor, constant: 18),
            loadingLabel.trailingAnchor.constraint(equalTo: loadingOverlay.contentView.trailingAnchor, constant: -18),
            loadingLabel.bottomAnchor.constraint(equalTo: loadingOverlay.contentView.bottomAnchor, constant: -16)
        ])
    }

    private func setupErrorLabel() {
        errorLabel.translatesAutoresizingMaskIntoConstraints = false
        errorLabel.isHidden = true
        errorLabel.text = "打不开，检查一下网络后再下拉刷新"
        errorLabel.textColor = .secondaryLabel
        errorLabel.font = .systemFont(ofSize: 14, weight: .medium)
        errorLabel.textAlignment = .center
        errorLabel.numberOfLines = 0
        view.addSubview(errorLabel)
        NSLayoutConstraint.activate([
            errorLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            errorLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            errorLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            errorLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24)
        ])
    }

    func resetToRoot() {
        loadViewIfNeeded()
        guard let url = URL(string: startURLString) else { return }
        errorLabel.isHidden = true
        loadingOverlay.isHidden = false
        loadingOverlay.alpha = 1
        spinner.startAnimating()
        webView.stopLoading()
        webView.load(URLRequest(url: url))
    }

    func handleReselect() {
        loadViewIfNeeded()
        if webView.canGoBack {
            resetToRoot()
            return
        }
        let js = "(function(){var r=window.matchMedia&&window.matchMedia('(prefers-reduced-motion: reduce)').matches;window.scrollTo({top:0,left:0,behavior:r?'auto':'smooth'});})();"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorLabel.isHidden = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        hideLoading()
        webView.scrollView.refreshControl?.endRefreshing()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fail(with: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        fail(with: error)
    }

    private func fail(with error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        loadingOverlay.isHidden = true
        errorLabel.isHidden = false
        webView.scrollView.refreshControl?.endRefreshing()
    }

    private func hideLoading() {
        guard !loadingOverlay.isHidden else { return }
        UIView.animate(withDuration: 0.2, animations: {
            self.loadingOverlay.alpha = 0
        }, completion: { _ in
            self.loadingOverlay.isHidden = true
        })
    }

    @objc private func refreshPulled() {
        errorLabel.isHidden = true
        webView.reload()
    }

    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "clwnb666.xyz" || host.hasSuffix(".clwnb666.xyz")
    }

    private func isWeb(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        return scheme == "http" || scheme == "https"
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if isWeb(url) {
            if isInternal(url) {
                decisionHandler(.allow)
            } else {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                decisionHandler(.cancel)
            }
            return
        }
        if ["mailto", "tel", "sms", "itms-services", "shortcuts"].contains(scheme) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            if isWeb(url), isInternal(url) {
                webView.load(URLRequest(url: url))
            } else {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }
        return nil
    }
}
