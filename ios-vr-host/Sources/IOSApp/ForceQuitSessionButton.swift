import SwiftUI
import Darwin

/// iOS fallback for a guest session that cannot be recovered in-process.
@MainActor
struct ForceQuitSessionButton: View {
    @State private var confirming = false

    var body: some View {
        Button(role: .destructive) { confirming = true } label: {
            Label("Force quit app", systemImage: "xmark.circle")
        }
        .confirmationDialog("Quit WineVision VR?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Force quit app", role: .destructive) {
                Darwin._exit(0)
            }
        } message: {
            Text("This closes the app immediately. Unsaved Windows work will be lost. Reopen it to start another session.")
        }
    }
}
