import SwiftUI

struct AppRootView: View {
    var body: some View {
        MainTabView()
            .tint(Color("AccentColor"))
    }
}

struct AppRootView_Previews: PreviewProvider {
    static var previews: some View {
        AppRootView()
    }
}
