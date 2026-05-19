import SwiftUI
import UIKit
import PostHog

struct MainTabView: View {
    @Environment(\.colorScheme) private var colorScheme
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
        .tint(colorScheme == .dark ? .white : Color(.label))
        .toolbarBackground(.visible, for: .tabBar)
        .modifier(StableTabBarBehaviorModifier())
        .background(TabBarAppearanceUpdater(colorScheme: colorScheme))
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

    fileprivate static func selectionIndicatorImage(isDark: Bool) -> UIImage {
        let size = CGSize(width: 64, height: 38)
        let renderer = UIGraphicsImageRenderer(size: size)

        let fillColor = isDark
            ? UIColor.white.withAlphaComponent(0.68)
            : UIColor.black.withAlphaComponent(0.08)
        let strokeColor = isDark
            ? UIColor.white.withAlphaComponent(0.92)
            : UIColor.black.withAlphaComponent(0.12)

        return renderer.image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            let path = UIBezierPath(
                roundedRect: rect,
                cornerRadius: rect.height / 2
            )

            fillColor.setFill()
            path.fill()

            strokeColor.setStroke()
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
        // Initial appearance - will be updated by TabBarAppearanceUpdater with actual color scheme
        let appearance = makeAppearance(isDark: true)
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        UITabBar.appearance().barStyle = .default
        UITabBar.appearance().isTranslucent = true
    }

    @MainActor
    static func apply(to tabBar: UITabBar, isDark: Bool) {
        let appearance = makeAppearance(isDark: isDark)
        let selectedColor = isDark ? UIColor.white : UIColor.label
        let normalColor = isDark ? UIColor.white.withAlphaComponent(0.68) : UIColor.secondaryLabel

        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.barStyle = .default
        tabBar.isTranslucent = true
        tabBar.tintColor = selectedColor
        tabBar.unselectedItemTintColor = normalColor
    }

    @MainActor
    private static func makeAppearance(isDark: Bool) -> UITabBarAppearance {
        let appearance = UITabBarAppearance()
        let selectedColor = isDark ? UIColor.white : UIColor.label
        let normalColor = isDark ? UIColor.white.withAlphaComponent(0.68) : UIColor.secondaryLabel

        if #available(iOS 26.0, *) {
            appearance.configureWithDefaultBackground()
            appearance.backgroundColor = isDark
                ? UIColor.white.withAlphaComponent(0.24)
                : UIColor.black.withAlphaComponent(0.06)
        } else {
            appearance.configureWithTransparentBackground()
            appearance.backgroundEffect = UIBlurEffect(style: isDark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
            appearance.backgroundColor = isDark
                ? UIColor.white.withAlphaComponent(0.46)
                : UIColor.black.withAlphaComponent(0.04)
        }

        appearance.shadowColor = UIColor(red: 0.44, green: 0.70, blue: 1.00, alpha: 0.16)
        appearance.selectionIndicatorImage = MainTabView.selectionIndicatorImage(isDark: isDark)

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
    let colorScheme: ColorScheme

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
        let isDark = colorScheme == .dark
        DispatchQueue.main.async { [weak view] in
            guard let window = view?.window,
                  let tabBar = window.firstSubview(of: UITabBar.self) else {
                return
            }

            AppTabBarStyle.apply(to: tabBar, isDark: isDark)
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
