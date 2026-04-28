import SwiftUI

struct StatsView: View {
    var body: some View {
        Color.clear
        .navigationTitle("Stats")
    }
}

struct StatsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            StatsView()
        }
    }
}
