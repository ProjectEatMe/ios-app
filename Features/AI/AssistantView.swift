import SwiftUI

struct AssistantView: View {
    var body: some View {
        Color.clear
        .navigationTitle("Assistant")
    }
}

struct AssistantView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            AssistantView()
        }
    }
}
