import UIKit

final class RootTabBarController: UITabBarController {
    private struct Tab {
        let title: String
        let symbol: String
        let url: String
    }

    private let tabItems: [Tab] = [
        Tab(title: "首页", symbol: "house.fill", url: "https://clwnb666.xyz/"),
        Tab(title: "AI 榜", symbol: "sparkles", url: "https://clwnb666.xyz/ai.html"),
        Tab(title: "我的", symbol: "person.crop.circle.fill", url: "https://clwnb666.xyz/profile.html")
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 8.0 / 255.0, green: 12.0 / 255.0, blue: 24.0 / 255.0, alpha: 1.0)
        tabBar.tintColor = UIColor(red: 94.0 / 255.0, green: 234.0 / 255.0, blue: 212.0 / 255.0, alpha: 1.0)
        tabBar.unselectedItemTintColor = UIColor.white.withAlphaComponent(0.55)
        viewControllers = tabItems.map { tab in
            let controller = WebViewController(urlString: tab.url)
            controller.tabBarItem = UITabBarItem(
                title: tab.title,
                image: UIImage(systemName: tab.symbol),
                selectedImage: UIImage(systemName: tab.symbol)
            )
            return controller
        }
    }
}
