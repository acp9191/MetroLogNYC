import Foundation
import SwiftData
import Testing
@testable import MetroLogNYC

@MainActor
struct VisitBackupTests {

    private func makeContext() throws -> ModelContext {
        let container = try MetroLogNYCApp.makeContainer(
            ModelConfiguration(UUID().uuidString, schema: MetroLogNYCApp.schema, isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        StationData.sync(modelContext: context)
        return context
    }

    private func stations(_ context: ModelContext) throws -> [Station] {
        try context.fetch(FetchDescriptor<Station>())
    }

    /// Station IDs with the second of each visit
    private func visits(_ context: ModelContext) throws -> Set<String> {
        Set(try stations(context).flatMap { station in
            station.visits.map { "\(station.stopID ?? station.name) \(Int($0.date.timeIntervalSince1970))" }
        })
    }

    @Test func aBackupRestoresEveryVisitOnANewDevice() throws {
        let old = try makeContext()
        for (index, station) in try stations(old).enumerated() where index.isMultiple(of: 3) {
            station.visits.append(Visit(date: Date(timeIntervalSince1970: 1_770_000_000.75 + Double(index))))
            if index.isMultiple(of: 2) { station.visits.append(Visit(date: Date(timeIntervalSince1970: 1_760_000_000))) }
        }
        try old.save()
        let expected = try visits(old)
        let file = try VisitBackup(stations: stations(old)).data()

        let new = try makeContext()
        let result = try VisitBackup(data: file).restore(to: new)

        #expect(result == .init(added: expected.count))
        #expect(try visits(new) == expected)
        #expect(!new.hasChanges, "Restored visits should be saved right away")

        let again = try VisitBackup(data: file).restore(to: new)
        #expect(again == .init(alreadySaved: expected.count), "Restoring twice shouldn't repeat visits")
        #expect(try visits(new) == expected)
    }

    @Test func restoringKeepsVisitsThatArentInTheBackup() throws {
        let context = try makeContext()
        let station = try #require(try stations(context).first { $0.stopID == "127" })
        station.visits.append(Visit(date: Date(timeIntervalSince1970: 1_770_000_000)))
        try context.save()

        let file = Data("""
            {"version": 1, "visits": [
              {"stationID": "127", "stationName": "Old Name", "date": "2026-01-02T03:04:05Z"},
              {"stationID": "nope", "stationName": "Gone", "date": "2026-01-02T03:04:05Z"}
            ]}
            """.utf8)
        let result = try VisitBackup(data: file).restore(to: context)

        #expect(result == .init(added: 1, unknownStation: 1))
        #expect(station.visits.count == 2)
    }

    @Test func otherFilesAreRefused() {
        #expect(throws: VisitBackup.ReadError.notABackup) { try VisitBackup(data: Data("hello".utf8)) }
        #expect(throws: VisitBackup.ReadError.notABackup) { try VisitBackup(data: Data(#"{"version": 1}"#.utf8)) }
        #expect(throws: VisitBackup.ReadError.newerVersion) { try VisitBackup(data: Data(#"{"version": 2}"#.utf8)) }
    }
}
