import CoreLocation
import SwiftData
import Testing
@testable import MetroLogNYC

@MainActor
struct NearbyStopTests {

    /// Standing at any station should suggest it, even in a complex too big to be near its center.
    @Test func everyStationSuggestsItsOwnStop() throws {
        let container = try MetroLogNYCApp.makeContainer(
            ModelConfiguration(schema: MetroLogNYCApp.schema, isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        StationData.sync(modelContext: context)
        let items = StationDisplayItem.createDisplayItems(
            stations: try context.fetch(FetchDescriptor<Station>()),
            complexes: try context.fetch(FetchDescriptor<StationComplex>())
        )
        let stops = items.map(NearbyStop.init)

        for item in items {
            for station in item.stations {
                let suggestion = NearbyStop.nearestUnvisited(
                    in: stops,
                    to: CLLocation(latitude: station.latitude, longitude: station.longitude),
                    within: LocationService.proximityRadius
                )
                #expect(suggestion == item, "\(station.name) in \(item.name)")
            }
        }
    }

    @Test func visitedAndDistantStopsAreNotSuggested() {
        let station = Station(name: "Stop", lines: [.a], latitude: 40.7, longitude: -73.9, borough: .manhattan)
        let stops = [NearbyStop(item: StationDisplayItem(station: station))]
        func suggestion(latitude: Double) -> StationDisplayItem? {
            NearbyStop.nearestUnvisited(in: stops, to: CLLocation(latitude: latitude, longitude: -73.9), within: 75)
        }
        #expect(suggestion(latitude: 40.7005) != nil) // About 55 m away
        #expect(suggestion(latitude: 40.701) == nil) // About 110 m away
        station.toggleVisited()
        #expect(suggestion(latitude: 40.7) == nil)
    }
}
