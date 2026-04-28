import SwiftUI

struct HomeView: View {
    var body: some View {
        Color.clear
        .navigationTitle("EatMe")
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            HomeView()
        }
    }
}
