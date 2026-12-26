import Foundation
import SwiftData
import CoreLocation

/// MetroLog NYC - Station model using SwiftData for persistence
@Model
final class Station {
    /// Unique identifier for the station
    var id: UUID

    /// The MTA's permanent ID. Nil only for stations saved by version 1.2, until the next launch.
    var stopID: String?

    /// Station name (e.g., "Times Sq-42 St")
    var name: String

    /// Subway lines serving this station (e.g., ["1", "2", "3", "7", "N", "Q", "R", "W", "S"])
    var lines: [String]

    /// Station latitude
    var latitude: Double

    /// Station longitude
    var longitude: Double

    /// Borough where the station is located (stored as raw value for SwiftData)
    private var boroughRawValue: String

    /// Type-safe borough accessor
    var borough: Borough {
        get { Borough(rawValue: boroughRawValue) ?? .manhattan }
        set { boroughRawValue = newValue.rawValue }
    }

    /// The user's visits, kept apart from the station's own details
    @Relationship(deleteRule: .nullify, inverse: \Visit.station)
    var visits: [Visit] = []

    /// Where version 1.2 kept the visit. Only read by `moveLegacyVisit()`.
    @Attribute(originalName: "isVisited") private var legacyIsVisited: Bool = false
    @Attribute(originalName: "visitedDate") private var legacyVisitedDate: Date?

    /// Whether the user has visited this station
    var isVisited: Bool { !visits.isEmpty }

    /// Visit status in words, for VoiceOver
    var visitStatus: String { isVisited ? String(localized: "Visited") : String(localized: "Not visited") }

    /// Date of the most recent visit
    var visitedDate: Date? { visits.map(\.date).max() }

    /// Optional station complex this station belongs to
    var complex: StationComplex?

    init(
        id: UUID = UUID(),
        stopID: String? = nil,
        name: String,
        lines: [SubwayLine],
        latitude: Double,
        longitude: Double,
        borough: Borough,
        isVisited: Bool = false,
        visitedDate: Date? = nil
    ) {
        self.id = id
        self.stopID = stopID
        self.name = name
        self.lines = lines.map { $0.rawValue }
        self.latitude = latitude
        self.longitude = longitude
        self.boroughRawValue = borough.rawValue
        if isVisited {
            visits = [Visit(date: visitedDate ?? .now)]
        }
    }

    /// CLLocationCoordinate2D for MapKit
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Toggle visited status
    func toggleVisited() {
        if isVisited {
            let removed = visits
            visits = []
            removed.forEach { modelContext?.delete($0) }
        } else {
            visits.append(Visit(date: .now))
        }
    }

    /// Turns a visit saved by version 1.2 into a `Visit`. Does nothing once that's done.
    func moveLegacyVisit() {
        guard legacyIsVisited else { return }
        if visits.isEmpty {
            visits.append(Visit(date: legacyVisitedDate ?? .now))
        }
        legacyIsVisited = false
        legacyVisitedDate = nil
    }
}

/// One visit to a station
@Model
final class Visit {
    var date: Date
    var station: Station?

    init(date: Date) {
        self.date = date
    }
}

// MARK: - Borough Enum
enum Borough: String, CaseIterable, Identifiable {
    case manhattan = "Manhattan"
    case brooklyn = "Brooklyn"
    case queens = "Queens"
    case bronx = "Bronx"
    case statenIsland = "Staten Island"

    var id: String { rawValue }

    /// Name to show. The raw value is stored in the database, so it's never translated.
    var name: String {
        switch self {
        case .manhattan: String(localized: "Manhattan")
        case .brooklyn: String(localized: "Brooklyn")
        case .queens: String(localized: "Queens")
        case .bronx: String(localized: "Bronx")
        case .statenIsland: String(localized: "Staten Island")
        }
    }
}

// MARK: - Filter Options
enum StationFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case visited = "Visited"
    case unvisited = "Unvisited"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .all: String(localized: "filter.all", defaultValue: "All", comment: "Shows every stop")
        case .visited: String(localized: "filter.visited", defaultValue: "Visited", comment: "Shows only visited stops")
        case .unvisited: String(localized: "filter.unvisited", defaultValue: "Unvisited", comment: "Shows only unvisited stops")
        }
    }
}

enum StationSort: String, CaseIterable, Identifiable {
    case name = "Name"
    case borough = "Borough"
    case recentlyVisited = "Recently Visited"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .name: String(localized: "sort.name", defaultValue: "Name", comment: "Sorts stops by name")
        case .borough: String(localized: "sort.borough", defaultValue: "Borough", comment: "Sorts stops by borough")
        case .recentlyVisited: String(localized: "sort.recent", defaultValue: "Recently Visited", comment: "Sorts stops by last visit")
        }
    }
}

extension Double {
    /// Converts a [0,1] progress fraction to a display percentage,
    /// showing at least 1% when visited > 0 and the true value rounds to 0.
    func displayPercent(visited: Int) -> Int {
        let pct = Int(self * 100)
        return visited > 0 && pct == 0 ? 1 : pct
    }
}
