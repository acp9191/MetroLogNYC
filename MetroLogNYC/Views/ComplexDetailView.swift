import SwiftUI
import SwiftData
import MapKit

/// Detail view for a station complex or standalone station
struct ComplexDetailView: View {
    let item: StationDisplayItem
    @Environment(\.dismiss) private var dismiss
    @State private var cameraPosition: MapCameraPosition = .automatic

    private var sortedLines: [String] {
        SubwayLine.sortedByDisplayOrder(item.lines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    mapSection
                    contentSection
                }
                .padding(.vertical)
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Map Section

    private var mapSection: some View {
        Map(position: $cameraPosition) {
            ForEach(item.stations) { station in
                Annotation(station.name, coordinate: station.coordinate) {
                    stationMarker(for: station)
                }
            }
        }
        .onAppear {
            cameraPosition = .region(MKCoordinateRegion(
                center: item.centerCoordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
            ))
        }
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }

    private func stationMarker(for station: Station) -> some View {
        Circle()
            .fill(station.isVisited ? Color.blue : Color.red)
            .frame(width: 12, height: 12)
            .overlay {
                Circle().stroke(Color.white, lineWidth: 2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(station.name)
            .accessibilityValue(station.visitStatus)
    }

    // MARK: - Content Section

    private var contentSection: some View {
        VStack(spacing: 16) {
            linesSection
            boroughSection
            visitStatusSection
            if item.stationCount > 1 {
                entrancesSection
            }
            directionsButton
        }
        .padding(.horizontal)
    }

    // MARK: - Lines Section

    private var linesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Subway Lines")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40))], spacing: 8) {
                ForEach(sortedLines, id: \.self) { line in
                    LineBadge(line: line, size: 36)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Borough Section

    private var boroughSection: some View {
        HStack {
            Label {
                Text(item.borough.rawValue)
                    .font(.body)
            } icon: {
                Image(systemName: "building.2")
            }
            Spacer()
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Visit Status Section

    private var visitStatusSection: some View {
        VStack(spacing: 12) {
            HStack {
                visitStatusLabel
                Spacer()
                visitButton
            }

            if item.isVisited, let date = item.lastVisitedDate {
                HStack {
                    Text("Visited on")
                    Text(date, style: .date)
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var visitStatusLabel: some View {
        Label {
            Text("Visited")
                .font(.headline)
        } icon: {
            Image(systemName: item.isVisited ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(item.isVisited ? .blue : .gray)
        }
        .accessibilityLabel(item.visitStatus)
    }

    private var visitButton: some View {
        Button {
            item.toggleVisited()
        } label: {
            Text(item.isVisited ? "Unvisit" : "Visit")
                .font(.subheadline.bold())
        }
        .buttonStyle(.borderedProminent)
        .tint(item.isVisited ? .orange : .blue)
    }

    // MARK: - Entrances Section

    private var entrancesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Entrances")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(.secondary)

            ForEach(item.stations) { station in
                EntranceRow(station: station)
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Directions Button

    private var directionsButton: some View {
        Button {
            openInMaps()
        } label: {
            Label("Get Directions", systemImage: "arrow.triangle.turn.up.right.diamond")
                .frame(maxWidth: .infinity)
                .padding()
        }
        .buttonStyle(.borderedProminent)
        .tint(.blue)
    }

    private func openInMaps() {
        let placemark = MKPlacemark(coordinate: item.centerCoordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = item.name
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeTransit
        ])
    }
}

// MARK: - Entrance Row

struct EntranceRow: View {
    let station: Station

    private var sortedLines: [String] {
        SubwayLine.sortedByDisplayOrder(station.lines)
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(station.name)
                    .font(.subheadline)

                entranceLines
            }

            Spacer()
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(station.name), \(SubwayLine.spokenList(station.lines))")
        .accessibilityValue(station.visitStatus)
    }

    private var entranceLines: some View {
        HStack(spacing: 4) {
            ForEach(sortedLines.prefix(6), id: \.self) { line in
                LineBadge(line: line, size: 16)
            }
        }
    }
}

#Preview {
    let lines: [SubwayLine] = [.one, .two, .three, .seven, .n, .q, .r, .w, .gs]
    let station = Station(
        name: "Times Sq-42 St",
        lines: lines,
        latitude: 40.754672,
        longitude: -73.986754,
        borough: Borough.manhattan,
        isVisited: true,
        visitedDate: Date()
    )
    return ComplexDetailView(item: StationDisplayItem(station: station))
}
