import Foundation
import SwiftData
import Testing
@testable import MetroLogNYC

/// Opens a database written by a released version, the way an update on someone's phone does.
/// A failure here means people would lose visits, and there is no other copy of them.
@MainActor
struct UpgradeTests {
    private final class BundleMarker {}

    @Test(arguments: ["v1.2.6"])
    func everyVisitSurvivesAnUpgrade(version: String) throws {
        let bundle = Bundle(for: BundleMarker.self)
        let original = try #require(bundle.url(forResource: version, withExtension: "store"))
        let visitsFile = try #require(bundle.url(forResource: "\(version)-visits", withExtension: "json"))
        // When each station was visited, by station ID
        let expected = try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: visitsFile))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appendingPathComponent("copy.store")
        try FileManager.default.copyItem(at: original, to: store)

        // The first launch upgrades the database. The next ones must leave it alone.
        for launch in 1...3 {
            let schema = MetroLogNYCApp.schema
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: store))
            StationData.sync(modelContext: container.mainContext)

            // A new context reads what was saved rather than what's in memory.
            let stations = try ModelContext(container).fetch(FetchDescriptor<Station>())
            let visited = stations.filter(\.isVisited)
            let found = Dictionary(
                visited.map { ($0.stopID ?? $0.name, Int($0.visitedDate?.timeIntervalSince1970 ?? 0)) },
                uniquingKeysWith: { first, _ in first }
            )
            #expect(found == expected, "Launch \(launch)")
            #expect(visited.count == expected.count, "Launch \(launch)")
            #expect(visited.allSatisfy { $0.visits.count == 1 }, "Launch \(launch)")
        }
    }
}
