import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Every visit in a file people can keep, and load on this or another device.
///
/// Files stay around for years, so keep reading old ones: only add optional properties,
/// and raise `currentVersion` if older versions of the app would misread the file.
struct VisitBackup: Codable, Equatable {
    static let currentVersion = 1

    struct Entry: Codable, Equatable {
        /// The MTA's ID. Nil for a closed station saved before the app stored IDs.
        let stationID: String?
        /// For people reading the file, and to find a station that has no ID
        let stationName: String
        let date: Date
    }

    struct Result: Equatable {
        var added = 0
        var alreadySaved = 0
        var unknownStation = 0
    }

    enum ReadError: LocalizedError {
        case notABackup
        case newerVersion

        var errorDescription: String? {
            switch self {
            case .notABackup: String(localized: "This file isn't a MetroLog NYC backup.")
            case .newerVersion: String(localized: "This backup is from a newer version of MetroLog NYC. Update the app, then try again.")
            }
        }
    }

    let version: Int
    let visits: [Entry]

    init(stations: [Station]) {
        version = Self.currentVersion
        visits = stations
            .flatMap { station in
                station.visits.map { Entry(stationID: station.stopID, stationName: station.name, date: $0.date) }
            }
            .sorted { ($0.date, $0.stationName) < ($1.date, $1.stationName) }
    }

    init(data: Data) throws {
        struct Header: Decodable { let version: Int }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let header = try? decoder.decode(Header.self, from: data) else { throw ReadError.notABackup }
        guard header.version <= Self.currentVersion else { throw ReadError.newerVersion }
        guard let backup = try? decoder.decode(Self.self, from: data) else { throw ReadError.notABackup }
        self = backup
    }

    func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Adds the visits that aren't saved yet. Never changes or removes one that is.
    @MainActor
    func restore(to context: ModelContext) throws -> Result {
        let stations = try context.fetch(FetchDescriptor<Station>())
        let byID = Dictionary(stations.compactMap { station in station.stopID.map { ($0, station) } }, uniquingKeysWith: { first, _ in first })
        let withoutID = Dictionary(stations.filter { $0.stopID == nil }.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        var result = Result()
        for entry in visits {
            guard let station = entry.stationID.map({ byID[$0] }) ?? withoutID[entry.stationName] else {
                result.unknownStation += 1
                continue
            }
            // The file keeps whole seconds
            let second = Int(entry.date.timeIntervalSince1970)
            if station.visits.contains(where: { Int($0.date.timeIntervalSince1970) == second }) {
                result.alreadySaved += 1
            } else {
                station.visits.append(Visit(date: entry.date))
                result.added += 1
            }
        }

        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return result
    }
}

/// Lets the system's save dialog write a backup
struct VisitBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
