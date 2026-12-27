import UIKit
import SwiftUI
import WebKit

extension Notification.Name {
    static let appLogoutRequested = Notification.Name("appLogoutRequested")
    static let appGoToLoginRequested = Notification.Name("appGoToLoginRequested")
    static let appReselectTab = Notification.Name("appReselectTab")
    static let favoritesChanged = Notification.Name("favoritesChanged")
}

final class RootTabBarController: UITabBarController, UITabBarControllerDelegate {
    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = self
        view.backgroundColor = .systemBackground

        let home = UIHostingController(rootView: HomeView())
        home.tabBarItem = UITabBarItem(
            title: "首页",
            image: UIImage(systemName: "house.fill"),
            selectedImage: UIImage(systemName: "house.fill")
        )

        let ai = UIHostingController(rootView: AIBoardView())
        ai.tabBarItem = UITabBarItem(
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

        setViewControllers([home, ai, me], animated: false)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onLogoutRequested),
            name: .appLogoutRequested,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onGoToLoginRequested),
            name: .appGoToLoginRequested,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        AppSession.shared.refreshIfNeeded { _ in }
    }

    @objc private func onForeground() {
        AppSession.shared.refreshIfNeeded { _ in }
    }

    @objc private func onGoToLoginRequested() {
        selectedIndex = 2
    }

    @objc private func onLogoutRequested() {
        AppSession.shared.clear()
        AppProfile.shared.reset()
        WKWebsiteDataStore.default().removeData(
            ofTypes: [WKWebsiteDataTypeLocalStorage],
            modifiedSince: .distantPast
        ) {}
    }

    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        if tabBarController.selectedViewController === viewController {
            NotificationCenter.default.post(name: .appReselectTab, object: tabBarController.selectedIndex)
            UISelectionFeedbackGenerator().selectionChanged()
        }
        return true
    }

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
