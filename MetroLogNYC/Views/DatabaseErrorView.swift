import SwiftUI

/// Shown instead of the app when its database can't be opened
struct DatabaseErrorView: View {
    let error: Error
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Can't Open Your Visits", systemImage: "exclamationmark.triangle")
        } description: {
            Text("""
                MetroLog NYC hasn't deleted anything. Please don't delete the app, because that \
                would erase your visits.

                Try again, or restart your device. If that doesn't help, check the App Store for an update.
                """)
        } actions: {
            Button("Try Again", action: onRetry)
                .buttonStyle(.borderedProminent)

            Text(error.localizedDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

#Preview {
    DatabaseErrorView(error: CocoaError(.fileReadCorruptFile), onRetry: {})
}
