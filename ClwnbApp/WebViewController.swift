import UIKit
import WebKit

enum AppWebMode {
    case plain
    case home
    case ai
}

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, UISearchResultsUpdating {
    private let startURLString: String
    private let mode: AppWebMode
    private(set) var webView: WKWebView!
    private let loadingOverlay = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let loadingLabel = UILabel()
    private let errorLabel = UILabel()
    private var searchController: UISearchController?
    private var searchWork: DispatchWorkItem?
    private var filterCats: [(key: String, label: String)] = []
    private var filterLinks: [(key: String, label: String)] = []
    private var filterMode = "cat"
    private var filterKey = "all"

    private static let injectionJS = """
    (function () {
      if (document.getElementById('clw-app-shell-style')) { return; }
      var isLoginPage = location.search.indexOf('login=1') >= 0;
      var p = location.pathname;
      var isAI = p.indexOf('/ai.html') >= 0;
      var isHome = p === '' || p === '/' || p.indexOf('/index.html') >= 0;
      var isDetail = p.indexOf('/app.html') >= 0;
      var appStyle = (isHome || isAI) && !isLoginPage ? (
        '.login-top, .menu-btn, .scroll-brand, .ip-badge, .orbs, .app-promo, .drawer, .drawer-mask, .contact, footer { display: none !important; } ' +
        '.wrap { padding: 10px 16px 20px !important; } ' +
        '.hero { margin: 0 !important; } ' +
        '.hero > .hero-top, .hero > .hero-about { display: none !important; } ' +
        '.hero .now { display: flex !important; margin: 0 0 8px !important; padding: 0 0 10px !important; border-top: 0 !important; border-bottom: 1px solid var(--separator) !important; font-size: .75rem !important; color: var(--label-2) !important; } ' +
        '.net-tip { margin: 0 0 12px !important; padding: 0 !important; background: transparent !important; border: 0 !important; font-size: .75rem !important; line-height: 1.45 !important; color: var(--label-3) !important; } ' +
        '.card { cursor: pointer; -webkit-tap-highlight-color: transparent; transition: transform .18s ease, opacity .18s ease; border-radius: 18px; } ' +
        '.card:active { transform: scale(.985); opacity: .92; } ' +
        '.card .more { display: none !important; } ' +
        '.card .use { background: transparent !important; border-left: 0 !important; padding: 0 !important; margin-top: -2px !important; color: var(--label-2) !important; font-size: .8125rem !important; line-height: 1.55 !important; } ' +
        '.card .use b { color: var(--accent-text) !important; margin-right: 4px !important; font-weight: 600 !important; } ' +
        '.card .use code, .card .desc code { background: var(--fill-2) !important; } ' +
        '.card-foot { justify-content: flex-end; } ' +
        (isAI ? '.wrap > h1 { display: none !important; } ' : '')
      ) : '';
      var style = document.createElement('style');
      style.id = 'clw-app-shell-style';
      style.textContent = '.drawer-profile, .acct-row, .drawer-admin { display: none !important; } ' +
        '.drawer { padding-bottom: 118px !important; } ' +
        '@media (max-width: 720px) { .hero-id { padding-right: 56px !important; } } ' +
        '@media (prefers-color-scheme: dark) { html, body { background: #000 !important; background-image: none !important; } } ' +
        '@media (prefers-color-scheme: light) { html, body { background: #fff !important; background-image: none !important; } }' +
        appStyle +
        (isLoginPage ? '' : ' .auth-gate { display: none !important; } body.locked { overflow: auto !important; }');
      (document.head || document.documentElement).appendChild(style);

      if (isAI || isDetail || p.indexOf('/profile.html') >= 0 || location.search.indexOf('inApp=1') >= 0) {
        document.querySelectorAll('.topbar').forEach(function (el) { el.style.display = 'none'; });
      }

      if (!isLoginPage) {
        if (isHome) document.addEventListener('click', function (e) {
          if (e.defaultPrevented) return;
          var t = e.target;
          if (!t || !t.closest) return;
          if (t.closest('a, button, input, textarea, select')) return;
          var card = t.closest('.card');
          if (!card) return;
          var a = card.querySelector('a[href*="app.html"]');
          if (a) a.click();
        }, false);

        document.addEventListener('click', function (e) {
          var a = e.target && e.target.closest ? e.target.closest('a') : null;
          if (!a) return;
          var href = a.getAttribute('href') || '';
          if (href.indexOf('app.html') < 0) return;
          var signed = false;
          try {
            var raw = localStorage.getItem('clw_auth_v1');
            var s = raw ? JSON.parse(raw) : null;
            signed = !!(s && s.access_token && (!s.keep_until || s.keep_until > Date.now()));
          } catch (err) {}
          if (signed) return;
          e.preventDefault();
          e.stopImmediatePropagation();
          try { window.webkit.messageHandlers.clw.postMessage({ type: 'needLogin' }); } catch (err) {}
        }, true);
      }
    })();
    """

    init(urlString: String, mode: AppWebMode = .plain) {
        self.startURLString = urlString
        self.mode = mode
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
            WKUserScript(source: "window.__CLWN_APP__ = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )
        config.userContentController.addUserScript(
            WKUserScript(source: Self.injectionJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        config.userContentController.add(WeakScriptMessageHandler(self), name: "clw")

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
        if mode == .home { setupHomeSearch() }

        if let url = URL(string: startURLString) {
            webView.load(URLRequest(url: url))
        }
    }

    private func setupHomeSearch() {
        let sc = UISearchController(searchResultsController: nil)
        sc.searchResultsUpdater = self
        sc.obscuresBackgroundDuringPresentation = false
        sc.searchBar.placeholder = "搜索 App、项目或用法"
        sc.searchBar.autocapitalizationType = .none
        sc.searchBar.autocorrectionType = .no
        sc.searchBar.spellCheckingType = .no
        sc.searchBar.searchTextField.clearButtonMode = .whileEditing
        navigationItem.searchController = sc
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
        searchController = sc
    }

    func updateSearchResults(for searchController: UISearchController) {
        let q = searchController.searchBar.text ?? ""
        searchWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.applySearchToPage(q) }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (q.isEmpty ? 0.0 : 0.16), execute: work)
    }

    private func jsLiteral(_ value: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [value]),
           let text = String(data: data, encoding: .utf8) {
            return String(text.dropFirst().dropLast())
        }
        return "\"\""
    }

    private func applySearchToPage(_ q: String) {
        loadViewIfNeeded()
        guard let webView = webView else { return }
        let lit = jsLiteral(q)
        let scroll = q.isEmpty ? "false" : "true"
        let js = "try{var i=document.getElementById('searchInput');if(i)i.value=\(lit);if(typeof setSearch==='function')setSearch(\(lit));if(\(scroll))window.scrollTo(0,0);}catch(e){}"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func syncSearchAfterLoad() {
        guard let sc = searchController else { return }
        if let text = sc.searchBar.text, !text.isEmpty {
            applySearchToPage(text)
        }
    }

    private var isHomeRoot: Bool {
        guard let path = webView.url?.path else { return true }
        return path.isEmpty || path == "/" || path.hasSuffix("/index.html")
    }

    private func makeBackItem() -> UIBarButtonItem {
        let item = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(goBackNative))
        item.accessibilityLabel = "返回"
        return item
    }

    @objc private func goBackNative() {
        webView.goBack()
    }

    private func updateHomeNavigation() {
        guard mode == .home else { return }
        if isHomeRoot {
            navigationItem.title = "首页"
            navigationItem.largeTitleDisplayMode = .always
            if let sc = searchController, navigationItem.searchController == nil {
                navigationItem.searchController = sc
                navigationItem.hidesSearchBarWhenScrolling = false
                definesPresentationContext = true
            }
            navigationItem.leftBarButtonItem = nil
        } else {
            navigationItem.title = "详情"
            navigationItem.largeTitleDisplayMode = .never
            navigationItem.searchController = nil
            navigationItem.rightBarButtonItem = nil
            navigationItem.leftBarButtonItem = makeBackItem()
        }
    }

    private func loadFilterStateFromPage() {
        let js = "JSON.stringify({cats:(typeof CATS!=='undefined'?CATS:[]),links:(typeof LTYPES!=='undefined'?LTYPES:[]),mode:(typeof filterMode!=='undefined'?filterMode:'cat'),key:(typeof activeKey!=='undefined'?activeKey:'all')})"
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self,
                  let text = result as? String,
                  let data = text.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let cats = (obj["cats"] as? [[String: Any]] ?? []).compactMap { row -> (key: String, label: String)? in
                guard let k = row["k"] as? String, let l = row["l"] as? String else { return nil }
                return (key: k, label: l)
            }
            let links = (obj["links"] as? [[String: Any]] ?? []).compactMap { row -> (key: String, label: String)? in
                guard let k = row["k"] as? String, let l = row["l"] as? String else { return nil }
                return (key: k, label: l)
            }
            let mode = obj["mode"] as? String ?? "cat"
            let key = obj["key"] as? String ?? "all"
            DispatchQueue.main.async {
                self.filterCats = cats
                self.filterLinks = links
                self.filterMode = mode
                self.filterKey = key
                self.updateFilterMenu()
            }
        }
    }

    private func updateFilterMenu() {
        guard !filterCats.isEmpty else {
            navigationItem.rightBarButtonItem = nil
            return
        }
        let catActions = filterCats.map { item in
            UIAction(title: item.label, state: (filterMode == "cat" && filterKey == item.key) ? .on : .off) { [weak self] _ in
                self?.chooseFilter(mode: "cat", key: item.key)
            }
        }
        var children: [UIMenuElement] = [
            UIMenu(title: "按应用类型", options: .displayInline, children: catActions)
        ]
        if !filterLinks.isEmpty {
            let linkActions = filterLinks.map { item in
                UIAction(title: item.label, state: (filterMode == "link" && filterKey == item.key) ? .on : .off) { [weak self] _ in
                    self?.chooseFilter(mode: "link", key: item.key)
                }
            }
            children.append(UIMenu(title: "按跳转类型", options: .displayInline, children: linkActions))
        }
        let menu = UIMenu(title: "", children: children)
        let active = !(filterMode == "cat" && filterKey == "all")
        let image = UIImage(systemName: active ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        let item = UIBarButtonItem(image: image, menu: menu)
        item.accessibilityLabel = "筛选分类"
        navigationItem.rightBarButtonItem = item
    }

    private func chooseFilter(mode: String, key: String) {
        filterMode = mode
        filterKey = key
        UISelectionFeedbackGenerator().selectionChanged()
        let m = jsLiteral(mode)
        let k = jsLiteral(key)
        let js = "try{if(typeof setFilter==='function')setFilter(\(m),\(k));window.scrollTo(0,0);}catch(e){}"
        webView.evaluateJavaScript(js, completionHandler: nil)
        updateFilterMenu()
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
        if mode == .home, let sc = searchController, !(sc.searchBar.text ?? "").isEmpty {
            sc.searchBar.text = ""
        }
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
        if mode == .home {
            updateHomeNavigation()
            if isHomeRoot {
                syncSearchAfterLoad()
                loadFilterStateFromPage()
            }
        }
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

    private func authStored(_ webView: WKWebView, completion: @escaping (Bool) -> Void) {
        let js = "(function(){try{var s=JSON.parse(localStorage.getItem('clw_auth_v1')||'null');return !!(s&&s.access_token&&(!s.keep_until||s.keep_until>Date.now()));}catch(e){return false;}})()"
        webView.evaluateJavaScript(js) { result, _ in
            let ok = (result as? Bool) ?? ((result as? NSNumber)?.boolValue ?? false)
            completion(ok)
        }
    }

    private func presentLoginPrompt() {
        guard presentedViewController == nil else { return }
        let alert = UIAlertController(
            title: "需要登录",
            message: "登录后才能查看详情和跳转链接，可以到「我的」里登录。",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "去登录", style: .default) { [weak self] _ in
            self?.tabBarController?.selectedIndex = 2
        })
        present(alert, animated: true)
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
                let isLoginSheet = startURLString.contains("login=1")
                if !isLoginSheet,
                   navigationAction.targetFrame?.isMainFrame == true,
                   url.path.lowercased().hasSuffix("/app.html"),
                   !AppSession.shared.signedIn {
                    authStored(webView) { [weak self] signed in
                        DispatchQueue.main.async {
                            if signed {
                                decisionHandler(.allow)
                            } else {
                                decisionHandler(.cancel)
                                self?.presentLoginPrompt()
                            }
                        }
                    }
                    return
                }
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

extension WebViewController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "clw",
              let body = message.body as? [String: Any],
              let type = body["type"] as? String,
              type == "needLogin" else { return }
        DispatchQueue.main.async { [weak self] in
            self?.presentLoginPrompt()
        }
    }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var delegate: WKScriptMessageHandler?

    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}
