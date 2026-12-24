import SwiftData
import Testing
@testable import MetroLogNYC

/// Consistency checks for the hand-maintained station, route and shape data.
/// Mistakes here don't fail a build: a station missing from a route still counts
/// toward the line's total but never appears on the line's page.
struct TransitDataTests {

    /// Stations that serve a line but are missing from its route today.
    /// Compared exactly, so fixing one means deleting it here too.
    private static let knownMissingFromRoute: [String: Set<String>] = [
        "B": ["West 4 St-Washington Sq"],
        "C": ["Broadway Junction"],
        "D": ["West 4 St-Washington Sq"],
        "E": ["Briarwood"],
        "F": ["Court Sq-23 St", "Lexington Av/53 St", "5 Av/53 St"],
        "M": ["West 4 St-Washington Sq", "Lexington Av/63 St", "21 St-Queensbridge", "Roosevelt Island"],
        "Z": ["Gates Av", "85 St-Forest Pkwy", "104 St"],
    ]

    @Test(arguments: SubwayLine.displayOrder)
    func everyStationOnALineIsInItsRoute(line: String) throws {
        let subwayLine = try #require(SubwayLine.from(line))
        var remaining = LineRouteData.route(for: line).allStations
        var missing: Set<String> = []

        // Consume each match, so a name used twice on a line must be in the route twice.
        for station in StationData.allStations where station.lines.contains(subwayLine) {
            if let index = remaining.firstIndex(of: station.name) {
                remaining.remove(at: index)
            } else {
                missing.insert(station.name)
            }
        }

        #expect(missing == Self.knownMissingFromRoute[line] ?? [])
    }

    @Test(arguments: SubwayLine.displayOrder)
    func branchPointsAreOnTheMainLine(line: String) {
        let route = LineRouteData.route(for: line)
        for branch in route.branches {
            #expect(route.mainLine.contains(branch.branchPoint), "\(branch.name)")
        }
    }

    @Test func stationsHaveLinesAndPlausibleCoordinates() {
        for station in StationData.allStations {
            #expect(!station.lines.isEmpty, "\(station.name)")
            #expect((40.49...40.92).contains(station.latitude), "\(station.name)")
            #expect((-74.26 ... -73.70).contains(station.longitude), "\(station.name)")
        }
    }

    @Test func complexesAndStationsReferToEachOther() {
        let defined = StationData.allComplexes.map(\.name)
        let used = Set(StationData.allStations.compactMap(\.complexName))
        #expect(Set(defined).count == defined.count, "Duplicate complex name")
        #expect(used == Set(defined))
    }

    @MainActor
    @Test func everyLineHasAMapShape() async {
        await SubwayShapeService.shared.waitForLoad()
        for line in SubwayLine.displayOrder {
            #expect(SubwayShapeService.shared.shapes(for: line)?.shapes.isEmpty == false, "\(line)")
        }
    }
}

@MainActor
struct SeedingTests {

    @Test func seedingIsCompleteAndOnlyHappensOnce() throws {
        let container = try ModelContainer(
            for: Station.self, StationComplex.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        StationData.seedIfNeeded(modelContext: context)
        StationData.seedIfNeeded(modelContext: context)

        let stations = try context.fetch(FetchDescriptor<Station>())
        let complexes = try context.fetch(FetchDescriptor<StationComplex>())
        #expect(stations.count == StationData.allStations.count)
        #expect(complexes.count == StationData.allComplexes.count)

        // Grouping into complexes must neither drop nor repeat a station.
        let items = StationDisplayItem.createDisplayItems(stations: stations, complexes: complexes)
        let grouped = items.flatMap(\.stations).map(\.id)
        #expect(grouped.count == stations.count)
        #expect(Set(grouped).count == stations.count)
    }

    @Test func togglingAPartlyVisitedComplexVisitsTheRest() throws {
        let container = try ModelContainer(
            for: Station.self, StationComplex.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        StationData.seedIfNeeded(modelContext: context)

        let complexes = try context.fetch(FetchDescriptor<StationComplex>())
        let item = StationDisplayItem(complex: try #require(complexes.first { $0.stations.count > 1 }))

        item.stations[0].toggleVisited()
        #expect(item.isPartiallyVisited)
        #expect(!item.isVisited)

        item.toggleVisited()
        #expect(item.isVisited)
        #expect(item.stations.allSatisfy { $0.visitedDate != nil })

        item.toggleVisited()
        #expect(item.visitedCount == 0)
        #expect(item.lastVisitedDate == nil)
    }
}
