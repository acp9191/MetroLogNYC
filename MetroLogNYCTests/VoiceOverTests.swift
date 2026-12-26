import Testing
@testable import MetroLogNYC

@MainActor
struct VoiceOverTests {

    @Test func everyLineIsSpokenDifferently() {
        let names = SubwayLine.displayOrder.compactMap { SubwayLine.from($0)?.spokenName }
        #expect(names.count == SubwayLine.displayOrder.count)
        #expect(Set(names).count == names.count, "The three shuttles all show an S")
    }

    @Test func linesAreReadAsAList() {
        #expect(SubwayLine.spokenList(["1"]) == "1 train")
        #expect(SubwayLine.spokenList(["FS", "C", "A"]) == "A, C trains, Franklin Av Shuttle")
        #expect(SubwayLine.spokenList(["SIR"]) == "Staten Island Railway")
    }

    @Test func visitStatusCoversPartlyVisitedComplexes() {
        func station() -> Station {
            Station(name: "Stop", lines: [.a], latitude: 40.7, longitude: -73.9, borough: .manhattan)
        }
        let first = station(), second = station()
        let item = StationDisplayItem(complex: StationComplex(name: "Complex", borough: .manhattan, stations: [first, second]))
        #expect(item.visitStatus == "Not visited")
        first.toggleVisited()
        #expect(item.visitStatus == "1 of 2 stations visited")
        second.toggleVisited()
        #expect(item.visitStatus == "Visited")
    }
}
