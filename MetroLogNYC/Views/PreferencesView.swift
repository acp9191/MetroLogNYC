import SwiftUI
import SwiftData

/// Preferences, backups and information about the app
struct PreferencesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(LocationService.self) private var locationService
    @Query private var visits: [Visit]

    @State private var backup: VisitBackupDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var message: Message?

    private struct Message {
        let title: LocalizedStringKey
        let text: String
    }

    var body: some View {
        NavigationStack {
            Form {
                suggestionsSection
                languageSection
                backupSection
                aboutSection
            }
            .navigationTitle("Preferences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileExporter(
                isPresented: $isExporting,
                document: backup,
                contentType: .json,
                defaultFilename: "MetroLog NYC \(Date.now.formatted(.iso8601.year().month().day()))"
            ) { result in
                if case .failure(let error) = result {
                    message = Message(title: "Couldn't Save the Backup", text: error.localizedDescription)
                }
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                restore(from: result)
            }
            .alert(
                message?.title ?? "",
                isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } }),
                presenting: message
            ) { _ in
                Button("OK") {}
            } message: { message in
                Text(message.text)
            }
        }
    }

    // MARK: - Nearby Suggestions

    private var isLocationDenied: Bool {
        locationService.authorizationStatus == .denied || locationService.authorizationStatus == .restricted
    }

    private var suggestionsSection: some View {
        @Bindable var locationService = locationService
        return Section {
            Toggle("Nearby Suggestions", isOn: $locationService.suggestsNearbyStops)
            if locationService.suggestsNearbyStops && isLocationDenied {
                Button("Allow Location in Settings", action: openSettings)
            }
        } footer: {
            Text("Suggests marking a stop as visited when you're at one you haven't been to. Only works while the app is open.")
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    // MARK: - Language

    /// iOS lets people choose each app's language, so this only shows the current one and links there.
    private var languageSection: some View {
        Section {
            Button(action: openSettings) {
                LabeledContent("Language", value: currentLanguage)
            }
            .foregroundStyle(.primary)
        } footer: {
            Text("Choose a language on MetroLog NYC's page in Settings. If there's no Language option there, first add the language in General, Language & Region.")
        }
    }

    private var currentLanguage: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: code).localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
    }

    // MARK: - Backup

    private var backupSection: some View {
        Section {
            Button("Save a Backup") { export() }
                .disabled(visits.isEmpty)
            Button("Restore from a Backup") { isImporting = true }
        } header: {
            Text("Your Visits")
        } footer: {
            Text("Your visits are only stored in this app, so deleting it erases them. A backup is a file you can keep anywhere. Restoring adds any missing visits and never removes one.")
        }
    }

    private func export() {
        do {
            let stations = try modelContext.fetch(FetchDescriptor<Station>())
            backup = VisitBackupDocument(data: try VisitBackup(stations: stations).data())
            isExporting = true
        } catch {
            message = Message(title: "Couldn't Save the Backup", text: error.localizedDescription)
        }
    }

    private func restore(from selection: Result<URL, Error>) {
        do {
            let url = try selection.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let result = try VisitBackup(data: Data(contentsOf: url)).restore(to: modelContext)

            var lines = [String(localized: "Visits added: \(result.added)"), String(localized: "Already saved: \(result.alreadySaved)")]
            if result.unknownStation > 0 { lines.append(String(localized: "Skipped, station not found: \(result.unknownStation)")) }
            message = Message(title: "Backup Restored", text: lines.joined(separator: "\n"))
        } catch {
            message = Message(title: "Couldn't Restore the Backup", text: error.localizedDescription)
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            Link("Rate on the App Store", destination: URL(string: "https://apps.apple.com/app/id6757987752?action=write-review")!)
            Link("Send Feedback on GitHub", destination: URL(string: "https://github.com/acp9191/MetroLogNYC/issues")!)
            Link("Privacy Policy", destination: URL(string: "https://acp9191.github.io/MetroLogNYC/PRIVACY")!)
        }
    }
}

#Preview {
    PreferencesView()
        .modelContainer(for: Station.self, inMemory: true)
        .environment(LocationService.shared)
}
