import SwiftUI
import UIKit
import PostHog

struct MainTabView: View {
    private let uploader = SupabaseMealService()
    let onAddTapped: () -> Void
    let onLogMealForDate: (Date) -> Void
    var onCameraTapped: (() -> Void)?

    @State private var selectedTab: MainTab = .home

    init(
        onAddTapped: @escaping () -> Void,
        onLogMealForDate: @escaping (Date) -> Void = { _ in },
        onCameraTapped: (() -> Void)? = nil
    ) {
        self.onAddTapped = onAddTapped
        self.onLogMealForDate = onLogMealForDate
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
                    StatsView(mealEditor: uploader, onLogMealForDate: onLogMealForDate)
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
        .toolbarBackground(.visible, for: .tabBar)
        .modifier(StableTabBarBehaviorModifier())
        .background(TabBarAppearanceUpdater())
        .background(TextInputWarmupView())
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
        AppTabBarStyle.configureAppearanceProxy()
    }

    fileprivate static func selectionIndicatorImage() -> UIImage {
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

private enum AppTabBarStyle {
    @MainActor
    static func configureAppearanceProxy() {
        let appearance = makeAppearance()
        let selectedColor = UIColor.white
        let normalColor = UIColor.white.withAlphaComponent(0.68)

        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        UITabBar.appearance().barStyle = .default
        UITabBar.appearance().isTranslucent = true
        UITabBar.appearance().overrideUserInterfaceStyle = .light
        UITabBar.appearance().tintColor = selectedColor
        UITabBar.appearance().unselectedItemTintColor = normalColor
    }

    @MainActor
    static func apply(to tabBar: UITabBar) {
        let appearance = makeAppearance()

        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.barStyle = .default
        tabBar.isTranslucent = true
        tabBar.overrideUserInterfaceStyle = .light
        tabBar.tintColor = .white
        tabBar.unselectedItemTintColor = UIColor.white.withAlphaComponent(0.68)
    }

    @MainActor
    private static func makeAppearance() -> UITabBarAppearance {
        let appearance = UITabBarAppearance()

        if #available(iOS 26.0, *) {
            appearance.configureWithDefaultBackground()
            appearance.backgroundColor = UIColor.white.withAlphaComponent(0.24)
        } else {
            appearance.configureWithTransparentBackground()
            appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialLight)
            appearance.backgroundColor = UIColor.white.withAlphaComponent(0.46)
        }

        appearance.shadowColor = UIColor(red: 0.44, green: 0.70, blue: 1.00, alpha: 0.16)
        appearance.selectionIndicatorImage = MainTabView.selectionIndicatorImage()

        [
            appearance.stackedLayoutAppearance,
            appearance.inlineLayoutAppearance,
            appearance.compactInlineLayoutAppearance
        ].forEach { itemAppearance in
            itemAppearance.selected.iconColor = .white
            itemAppearance.selected.titleTextAttributes = [
                .foregroundColor: UIColor.white,
                .font: UIFont.systemFont(ofSize: 11, weight: .heavy)
            ]

            itemAppearance.normal.iconColor = UIColor.white.withAlphaComponent(0.68)
            itemAppearance.normal.titleTextAttributes = [
                .foregroundColor: UIColor.white.withAlphaComponent(0.68),
                .font: UIFont.systemFont(ofSize: 11, weight: .semibold)
            ]
        }

        return appearance
    }
}

private struct StableTabBarBehaviorModifier: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .tabBarMinimizeBehavior(.never)
        } else {
            content
        }
    }
}

private struct TabBarAppearanceUpdater: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        applyWhenReady(from: view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        applyWhenReady(from: uiView)
    }

    private func applyWhenReady(from view: UIView) {
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window,
                  let tabBar = window.firstSubview(of: UITabBar.self) else {
                return
            }

            AppTabBarStyle.apply(to: tabBar)
        }
    }
}

private struct TextInputWarmupView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true

        Task { @MainActor in
            TextInputWarmup.shared.warmIfNeeded(from: view)
        }

        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

@MainActor
private final class TextInputWarmup {
    static let shared = TextInputWarmup()

    private var didWarm = false
    private var retryCount = 0

    func warmIfNeeded(from hostView: UIView) {
        guard !didWarm else { return }

        guard hostView.window != nil else {
            guard retryCount < 10 else { return }
            retryCount += 1

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak hostView] in
                guard let hostView else { return }
                Task { @MainActor in
                    self.warmIfNeeded(from: hostView)
                }
            }
            return
        }

        didWarm = true
        retryCount = 0

        let textField = UITextField(frame: CGRect(x: -1, y: -1, width: 1, height: 1))
        textField.alpha = 0.01
        textField.inputView = UIView(frame: .zero)
        textField.isAccessibilityElement = false

        hostView.addSubview(textField)
        textField.becomeFirstResponder()

        DispatchQueue.main.async {
            textField.resignFirstResponder()
            textField.removeFromSuperview()
        }
    }
}

private extension UIView {
    func firstSubview<T: UIView>(of type: T.Type) -> T? {
        if let view = self as? T {
            return view
        }

        for subview in subviews {
            if let match = subview.firstSubview(of: type) {
                return match
            }
        }

        return nil
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        MainTabView(onAddTapped: {})
            .environmentObject(NutritionStore.preview)
            .environmentObject(AuthManager.shared)
    }
}
