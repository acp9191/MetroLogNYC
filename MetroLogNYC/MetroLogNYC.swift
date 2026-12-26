import SwiftUI
import SwiftData
import OSLog

private let logger = Logger(subsystem: "com.averypeterson.MetroLogNYC", category: "Database")

/// MetroLog NYC - Track your subway journey
@main
struct MetroLogNYCApp: App {
    @State private var database = Self.openDatabase()
    @State private var locationService = LocationService.shared

    /// Everything the app stores. The upgrade test opens an old database with it.
    static let schema = Schema([Station.self, StationComplex.self, Visit.self])

    /// Unit tests launch the app as their host. Keep those runs away from the
    /// real store and the location prompt.
    private static let isRunningTests =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    var body: some Scene {
        WindowGroup {
            switch database {
            case .success(let container):
                ContentView()
                    .onAppear {
                        guard !Self.isRunningTests else { return }
                        locationService.setModelContext(container.mainContext)
                    }
                    .environment(locationService)
                    .modelContainer(container)
            case .failure(let error):
                DatabaseErrorView(error: error) {
                    database = Self.openDatabase()
                }
            }
        }
    }

    /// Opens the database and brings its stations up to date in the background.
    ///
    /// Never delete or replace a database that fails to open: it holds the only copy of
    /// someone's visits, and a later version of the app may be able to read it.
    private static func openDatabase() -> Result<ModelContainer, Error> {
        let result = Result {
            try makeContainer(ModelConfiguration(schema: schema, isStoredInMemoryOnly: isRunningTests))
        }
        switch result {
        case .success(let container):
            Task { @MainActor in
                StationData.sync(modelContext: container.mainContext)
                LocationService.shared.stationsDidChange()
                SubwayShapeService.shared.preload()
            }
        case .failure(let error):
            logger.error("Failed to open the database: \(error)")
        }
        return result
    }

    static func makeContainer(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: configuration)
    }
}
