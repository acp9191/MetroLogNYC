import Foundation
import SwiftData
import Testing
@testable import MetroLogNYC

@MainActor
struct DatabaseErrorTests {

    /// The app shows an error screen when this throws, so it must throw rather than crash,
    /// and it must leave the file alone in case a later version can read it.
    @Test func aDamagedDatabaseIsReportedAndLeftAlone() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appendingPathComponent("damaged.store")
        let contents = Data(repeating: 0x5A, count: 50_000)
        try contents.write(to: store)

        #expect(throws: (any Error).self) {
            try MetroLogNYCApp.makeContainer(ModelConfiguration(schema: MetroLogNYCApp.schema, url: store))
        }
        #expect(try Data(contentsOf: store) == contents)
    }
}
