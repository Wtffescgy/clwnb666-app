import UIKit
import SwiftUI
import WebKit

extension Notification.Name {
    static let appLogoutRequested = Notification.Name("appLogoutRequested")
}

final class RootTabBarController: UITabBarController, UITabBarControllerDelegate {
    private var homeVC: WebViewController?
    private var aiVC: WebViewController?
    private var sessionTimer: Timer?
    private var lastSignedIn = false
    private var sessionInitialized = false

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        view.backgroundColor = .systemBackground

        let home = WebViewController(urlString: "https://clwnb666.xyz/", mode: .home)
        home.title = "首页"
        home.navigationItem.largeTitleDisplayMode = .always
        let homeNav = UINavigationController(rootViewController: home)
        homeNav.navigationBar.prefersLargeTitles = true
        homeNav.tabBarItem = UITabBarItem(
            title: "首页",
            image: UIImage(systemName: "house.fill"),
            selectedImage: UIImage(systemName: "house.fill")
        )

        let ai = WebViewController(urlString: "https://clwnb666.xyz/ai.html", mode: .ai)
        ai.title = "AI 榜"
        ai.navigationItem.largeTitleDisplayMode = .always
        let aiNav = UINavigationController(rootViewController: ai)
        aiNav.navigationBar.prefersLargeTitles = true
        aiNav.tabBarItem = UITabBarItem(
            title: "AI 榜",
            image: UIImage(systemName: "sparkles"),
            selectedImage: UIImage(systemName: "sparkles")
        )

        let me = UIHostingController(rootView: MeView())
        me.tabBarItem = UITabBarItem(
            title: "我的",
            image: UIImage(systemName: "person.crop.circle.fill"),
            selectedImage: UIImage(systemName: "person.crop.circle.fill")
        )

        setViewControllers([homeNav, aiNav, me], animated: false)
        homeVC = home
        aiVC = ai

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onLogoutRequested),
            name: .appLogoutRequested,
            object: nil
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startSessionPolling()
    }

    private func startSessionPolling() {
        guard sessionTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.pollSession()
        }
        RunLoop.main.add(timer, forMode: .common)
        sessionTimer = timer
        pollSession()
    }

    private func pollSession() {
        guard let webView = homeVC?.webView else { return }
        webView.evaluateJavaScript("localStorage.getItem('clw_auth_v1')") { [weak self] result, _ in
            guard let self = self else { return }
            let raw = result as? String
            DispatchQueue.main.async {
                AppSession.shared.update(raw: raw)
                let signed = AppSession.shared.signedIn
                if !self.sessionInitialized {
                    self.sessionInitialized = true
                    self.lastSignedIn = signed
                    return
                }
                if signed != self.lastSignedIn {
                    self.lastSignedIn = signed
                    self.resetWebTabs()
                }
            }
        }
    }

    private func resetWebTabs() {
        homeVC?.resetToRoot()
        aiVC?.resetToRoot()
    }

    private func removeSessionStorage(completion: @escaping () -> Void) {
        let js = "localStorage.removeItem('clw_auth_v1');"
        let group = DispatchGroup()
        for controller in [homeVC, aiVC].compactMap({ $0 }) {
            controller.loadViewIfNeeded()
            group.enter()
            controller.webView.evaluateJavaScript(js) { _, _ in
                group.leave()
            }
        }
        group.notify(queue: .main) {
            completion()
        }
    }

    @objc private func onLogoutRequested() {
        removeSessionStorage { [weak self] in
            AppSession.shared.clear()
            AppProfile.shared.reset()
            self?.lastSignedIn = false
            self?.resetWebTabs()
        }
    }

    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        if tabBarController.selectedViewController === viewController,
           let nav = viewController as? UINavigationController,
           let web = nav.viewControllers.first as? WebViewController {
            web.handleReselect()
        }
        return true
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
