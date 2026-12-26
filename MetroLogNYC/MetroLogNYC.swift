import SwiftUI
import SwiftData

/// MetroLog NYC - Track your subway journey
@main
struct MetroLogNYCApp: App {
    let modelContainer: ModelContainer
    @State private var locationService = LocationService.shared

    /// Everything the app stores. The upgrade test opens an old database with it.
    static let schema = Schema([Station.self, StationComplex.self, Visit.self])

    /// Unit tests launch the app as their host. Keep those runs away from the
    /// real store and the location prompt.
    private static let isRunningTests =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    init() {
        do {
            let modelConfiguration = ModelConfiguration(schema: Self.schema, isStoredInMemoryOnly: Self.isRunningTests)
            modelContainer = try ModelContainer(for: Self.schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }

        // Preload subway shapes and sync station data in background at startup
        let context = modelContainer.mainContext
        Task { @MainActor in
            StationData.sync(modelContext: context)
            LocationService.shared.stationsDidChange()
            SubwayShapeService.shared.preload()
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onAppear {
                    guard !Self.isRunningTests else { return }
                    locationService.setModelContext(modelContainer.mainContext)
                }
                .environment(locationService)
        }
        .modelContainer(modelContainer)
    }
}
