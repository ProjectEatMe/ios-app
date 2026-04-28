import SwiftUI

struct ProfileView: View {
    var body: some View {
        Color.clear
        .navigationTitle("Profile")
    }
}

struct ProfileView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            ProfileView()
        }
    }
}
