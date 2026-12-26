import SwiftData
import Testing
@testable import MetroLogNYC

/// Consistency checks for the hand-maintained station, route and shape data.
/// Mistakes here don't fail a build: a station missing from a route still counts
/// toward the line's total but never appears on the line's page.
struct TransitDataTests {

    @Test(arguments: SubwayLine.displayOrder)
    func routeListsExactlyTheStationsOnTheLine(line: String) throws {
        let subwayLine = try #require(SubwayLine.from(line))
        let served = StationData.allStations.filter { $0.lines.contains(subwayLine) }.map(\.name)
        #expect(LineRouteData.route(for: line).allStations.sorted() == served.sorted())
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
struct StoredDataTests {

    @Test func seedingIsCompleteAndOnlyHappensOnce() throws {
        let container = try ModelContainer(
            for: Station.self, StationComplex.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        StationData.sync(modelContext: context)
        StationData.sync(modelContext: context)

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
        StationData.sync(modelContext: context)

        let complexes = try context.fetch(FetchDescriptor<StationComplex>())
        let item = StationDisplayItem(complex: try #require(complexes.first { $0.stations.count > 1 }))

        item.stations[0].toggleVisited()
        #expect(item.isPartiallyVisited)
        #expect(!item.isVisited)

        item.toggleVisited()
        #expect(item.isVisited)
        #expect(!context.hasChanges, "Visits should be saved right away")
        #expect(item.stations.allSatisfy { $0.visitedDate != nil })

        item.toggleVisited()
        #expect(item.visitedCount == 0)
        #expect(item.lastVisitedDate == nil)
    }

    @Test func correctionsReachExistingUsersWithoutLosingVisits() throws {
        typealias Info = StationData.StationInfo
        let container = try ModelContainer(
            for: Station.self, StationComplex.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        func info(_ name: String, _ lines: [SubwayLine], _ latitude: Double, complex: String? = nil) -> Info {
            Info(name: name, lines: lines, latitude: latitude, longitude: -73.95, borough: .queens, complexName: complex)
        }
        let old = [
            info("Relined", [.f], 40.70),
            info("Moved", [.a], 40.71),
            info("Old Name", [.g], 40.72),
            info("Joins Complex", [.l], 40.73, complex: "Old Complex"),
            info("Closed, visited", [.b], 40.74),
            info("Closed, unvisited", [.b], 40.75),
        ]
        StationData.sync(modelContext: context, stations: old, complexes: [.init(name: "Old Complex", borough: .queens)])
        for station in try context.fetch(FetchDescriptor<Station>()) where station.name != "Closed, unvisited" {
            station.toggleVisited()
        }

        let new = [
            info("Relined", [.m], 40.70),
            info("Moved", [.a, .c], 40.715),
            info("New Name", [.g], 40.7201),
            info("Joins Complex", [.l], 40.73, complex: "New Complex"),
            info("Opened", [.q], 40.80),
        ]
        StationData.sync(modelContext: context, stations: new, complexes: [.init(name: "New Complex", borough: .queens)])

        let stations = try context.fetch(FetchDescriptor<Station>())
        let visited = Set(stations.filter { $0.isVisited && $0.visitedDate != nil }.map(\.name))
        #expect(visited == ["Relined", "Moved", "New Name", "Joins Complex", "Closed, visited"])
        #expect(Set(stations.filter { !$0.isVisited }.map(\.name)) == ["Opened"])
        #expect(stations.first { $0.name == "Relined" }?.lines == ["M"])
        #expect(stations.first { $0.name == "Moved" }?.latitude == 40.715)
        #expect(stations.first { $0.name == "Joins Complex" }?.complex?.name == "New Complex")
        #expect(try context.fetch(FetchDescriptor<StationComplex>()).map(\.name) == ["New Complex"])
    }
}

@MainActor
struct LineSectionTests {

    @Test func enteringABoroughTwiceMakesTwoDistinctSections() {
        // Like the M, which starts and ends in Queens
        let boroughs: [Borough] = [.queens, .queens, .brooklyn, .manhattan, .queens]
        let stations = boroughs.map { Station(name: "Stop", lines: [.m], latitude: 40.7, longitude: -73.9, borough: $0) }

        let sections = LineRouteData.sections(of: stations)

        #expect(sections.map(\.borough) == [.queens, .brooklyn, .manhattan, .queens])
        #expect(sections.flatMap(\.stations).map(\.id) == stations.map(\.id))
        #expect(Set(sections.map(\.id)).count == sections.count)
    }

    @Test(arguments: SubwayLine.displayOrder)
    func everyLinePageShowsEachStationOnceInRouteOrder(line: String) throws {
        let container = try ModelContainer(
            for: Station.self, StationComplex.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        StationData.sync(modelContext: container.mainContext)
        let served = try container.mainContext.fetch(FetchDescriptor<Station>()).filter { $0.lines.contains(line) }
        let route = LineRouteData.route(for: line).allStations

        let shown = LineRouteData.stations(named: route, from: served)

        #expect(shown.map(\.name) == route)
        #expect(Set(shown.map(\.id)) == Set(served.map(\.id)))
    }

    @Test func aRepeatedNameTakesTheClosestStation() {
        func station(_ name: String, _ latitude: Double) -> Station {
            Station(name: name, lines: [.b], latitude: latitude, longitude: -73.9, borough: .manhattan)
        }
        let stations = [station("7 Av", 40.67), station("Start", 40.77), station("7 Av", 40.76), station("End", 40.66)]
        let shown = LineRouteData.stations(named: ["Start", "7 Av", "7 Av", "Unknown", "End"], from: stations)
        #expect(shown.map(\.latitude) == [40.77, 40.76, 40.67, 40.66])
    }
}
