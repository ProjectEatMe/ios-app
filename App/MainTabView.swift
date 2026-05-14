import SwiftUI
import UIKit
import PostHog

struct MainTabView: View {
    private let uploader = SupabaseMealService()
    let onAddTapped: () -> Void
    var onCameraTapped: (() -> Void)?

    @State private var selectedTab: MainTab = .home

    init(onAddTapped: @escaping () -> Void, onCameraTapped: (() -> Void)? = nil) {
        self.onAddTapped = onAddTapped
        self.onCameraTapped = onCameraTapped
        configureTabBarAppearance()
    }

    var body: some View {
        TabView(selection: tabSelection) {
            Tab(value: MainTab.home) {
                NavigationStack {
                    HomeView(mealEditor: uploader, onLogFirstMealTapped: onCameraTapped)
                }
            } label: {
                tabIcon(.home)
            }

            Tab(value: MainTab.stats) {
                NavigationStack {
                    StatsView(mealEditor: uploader)
                }
            } label: {
                tabIcon(.stats)
            }

            Tab(value: MainTab.assistant) {
                NavigationStack {
                    AssistantView()
                }
            } label: {
                tabIcon(.assistant)
            }

            Tab(value: MainTab.profile) {
                NavigationStack {
                    ProfileView()
                }
            } label: {
                tabIcon(.profile)
            }

            // Separate add action tab; tabSelection intercepts this before selection changes.
            Tab(value: MainTab.add, role: .search) {
                // Empty view - tabSelection intercepts this before selection changes
                Color.clear
            } label: {
                tabIcon(.add, size: 30, weight: .black)
            }
        }
        .tint(.white)
    }

    private var tabSelection: Binding<MainTab> {
        Binding {
            selectedTab
        } set: { newValue in
            guard newValue != .add else {
                onAddTapped()
                return
            }

            guard newValue != selectedTab else {
                return
            }

            let oldValue = selectedTab
            selectedTab = newValue
            PostHogSDK.shared.capture("tab_switched", properties: [
                "from_tab": oldValue.rawValue,
                "to_tab": newValue.rawValue
            ])
        }
    }

    private func tabIcon(_ tab: MainTab, size: CGFloat = 25, weight: Font.Weight = .heavy) -> some View {
        Image(systemName: tab.systemImage)
            .font(.system(size: size, weight: weight, design: .rounded))
            .symbolRenderingMode(.hierarchical)
            .accessibilityLabel(tab.title)
    }

    private func configureTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialLight)
        appearance.backgroundColor = UIColor.white.withAlphaComponent(0.46)
        appearance.shadowColor = UIColor(red: 0.44, green: 0.70, blue: 1.00, alpha: 0.16)
        appearance.selectionIndicatorImage = Self.selectionIndicatorImage()

        let selectedColor = UIColor.white
        let normalColor = UIColor.white.withAlphaComponent(0.66)

        [
            appearance.stackedLayoutAppearance,
            appearance.inlineLayoutAppearance,
            appearance.compactInlineLayoutAppearance
        ].forEach { itemAppearance in
            itemAppearance.selected.iconColor = selectedColor
            itemAppearance.selected.titleTextAttributes = [
                .foregroundColor: selectedColor,
                .font: UIFont.systemFont(ofSize: 11, weight: .heavy)
            ]

            itemAppearance.normal.iconColor = normalColor
            itemAppearance.normal.titleTextAttributes = [
                .foregroundColor: normalColor,
                .font: UIFont.systemFont(ofSize: 11, weight: .semibold)
            ]
        }

        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        UITabBar.appearance().tintColor = selectedColor
        UITabBar.appearance().unselectedItemTintColor = normalColor
    }

    private static func selectionIndicatorImage() -> UIImage {
        let size = CGSize(width: 64, height: 38)
        let renderer = UIGraphicsImageRenderer(size: size)

        return renderer.image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            let path = UIBezierPath(
                roundedRect: rect,
                cornerRadius: rect.height / 2
            )

            UIColor.white.withAlphaComponent(0.68).setFill()
            path.fill()

            UIColor.white.withAlphaComponent(0.92).setStroke()
            path.lineWidth = 1
            path.stroke()

            context.cgContext.setShadow(
                offset: CGSize(width: 0, height: 6),
                blur: 12,
                color: UIColor(red: 0.44, green: 0.70, blue: 1.00, alpha: 0.18).cgColor
            )
        }.resizableImage(withCapInsets: UIEdgeInsets(top: 18, left: 30, bottom: 18, right: 30))
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        MainTabView(onAddTapped: {})
            .environmentObject(NutritionStore.preview)
            .environmentObject(AuthManager.shared)
    }
}
