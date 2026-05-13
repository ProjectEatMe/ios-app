import SwiftUI
import PostHog

struct MainTabView: View {
    private let uploader = SupabaseMealService()
    let onAddTapped: () -> Void
    var onCameraTapped: (() -> Void)?

    @State private var selectedTab: MainTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(MainTab.home.title, systemImage: MainTab.home.systemImage, value: .home) {
                NavigationStack {
                    HomeView(mealEditor: uploader, onLogFirstMealTapped: onCameraTapped)
                }
            }

            Tab(MainTab.stats.title, systemImage: MainTab.stats.systemImage, value: .stats) {
                NavigationStack {
                    StatsView(mealEditor: uploader)
                }
            }

            Tab(MainTab.assistant.title, systemImage: MainTab.assistant.systemImage, value: .assistant) {
                NavigationStack {
                    AssistantView()
                }
            }

            Tab(MainTab.profile.title, systemImage: MainTab.profile.systemImage, value: .profile) {
                NavigationStack {
                    ProfileView()
                }
            }

            // This creates a floating button to the right of the tab bar
            Tab("Add", systemImage: "plus", value: .add, role: .search) {
                // Empty view - we handle the action via onChange
                Color.clear
            }
        }
        .onChange(of: selectedTab) { oldValue, newValue in
            if newValue == .add {
                // Reset to previous tab and trigger the action
                selectedTab = oldValue
                onAddTapped()
            } else if newValue != oldValue {
                // Track tab switch (excluding .add which is handled above)
                PostHogSDK.shared.capture("tab_switched", properties: [
                    "from_tab": oldValue.rawValue,
                    "to_tab": newValue.rawValue
                ])
            }
        }
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        MainTabView(onAddTapped: {})
            .environmentObject(NutritionStore.preview)
            .environmentObject(AuthManager.shared)
    }
}
