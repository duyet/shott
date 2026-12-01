import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 24) {
            Text("Shott")
                .font(.largeTitle.bold())
            Button("Edit latest screenshot") {
                // Wired in the UI lane.
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
