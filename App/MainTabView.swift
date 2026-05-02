import SwiftUI

struct MainTabView: View {
    private let uploader = OpenAIImageUploader()

    var body: some View {
        TabView {
            NavigationStack {
                HomeView(mealEditor: uploader)
            }
            .tabItem {
                Image(systemName: MainTab.home.systemImage)
            }

            NavigationStack {
                StatsView(mealEditor: uploader)
            }
            .tabItem {
                Image(systemName: MainTab.stats.systemImage)
            }

            NavigationStack {
                AssistantView()
            }
            .tabItem {
                Image(systemName: MainTab.assistant.systemImage)
            }

            NavigationStack {
                ProfileView()
            }
            .tabItem {
                Image(systemName: MainTab.profile.systemImage)
            }
        }
    }
}

struct MainTabView_Previews: PreviewProvider {
    static var previews: some View {
        MainTabView()
            .environmentObject(NutritionStore.preview)
    }
}
