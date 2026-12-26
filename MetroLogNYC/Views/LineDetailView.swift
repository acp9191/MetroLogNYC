import SwiftUI
import SwiftData

/// Detail view showing all stations for a specific subway line
struct LineDetailView: View {
    let line: String
    @Query private var stations: [Station]
    @State private var selectedItem: StationDisplayItem?

    private var lineStations: [Station] {
        stations.filter { $0.lines.contains(line) }
    }

    /// Stations sorted by route order
    private var orderedStations: [Station] {
        LineRouteData.stations(withIDs: routeData.mainLine, from: lineStations)
    }

    /// Route data for branching display
    private var routeData: LineRouteData.Route {
        LineRouteData.route(for: line)
    }

    private var visitedCount: Int {
        lineStations.filter { $0.isVisited }.count
    }

    private var progress: Double {
        guard !lineStations.isEmpty else { return 0 }
        return Double(visitedCount) / Double(lineStations.count)
    }

    private struct LineNameInfo {
        let displayName: String
        let toolbarTitle: String
        let officialName: String
    }

    private static let lineNames: [String: LineNameInfo] = [
        "1":   .init(displayName: "1 Train - Broadway-Seventh Avenue",  toolbarTitle: "1 Train",          officialName: "Broadway–7 Avenue Local"),
        "2":   .init(displayName: "2 Train - Broadway-Seventh Avenue",  toolbarTitle: "2 Train",          officialName: "7 Avenue Express"),
        "3":   .init(displayName: "3 Train - Broadway-Seventh Avenue",  toolbarTitle: "3 Train",          officialName: "7 Avenue Express"),
        "4":   .init(displayName: "4 Train - Lexington Avenue",         toolbarTitle: "4 Train",          officialName: "Lexington Avenue Express"),
        "5":   .init(displayName: "5 Train - Lexington Avenue",         toolbarTitle: "5 Train",          officialName: "Lexington Avenue Express"),
        "6":   .init(displayName: "6 Train - Lexington Avenue",         toolbarTitle: "6 Train",          officialName: "Lexington Avenue Local"),
        "7":   .init(displayName: "7 Train - Flushing",                 toolbarTitle: "7 Train",          officialName: "Flushing Local"),
        "A":   .init(displayName: "A Train - Eighth Avenue",            toolbarTitle: "A Train",          officialName: "8 Avenue Express"),
        "B":   .init(displayName: "B Train - Sixth Avenue",             toolbarTitle: "B Train",          officialName: "6 Avenue Express"),
        "C":   .init(displayName: "C Train - Eighth Avenue",            toolbarTitle: "C Train",          officialName: "8 Avenue Local"),
        "D":   .init(displayName: "D Train - Sixth Avenue",             toolbarTitle: "D Train",          officialName: "6 Avenue Express"),
        "E":   .init(displayName: "E Train - Eighth Avenue",            toolbarTitle: "E Train",          officialName: "8 Avenue Local"),
        "F":   .init(displayName: "F Train - Sixth Avenue",             toolbarTitle: "F Train",          officialName: "Queens Blvd Express/6 Av Local"),
        "G":   .init(displayName: "G Train - Crosstown",                toolbarTitle: "G Train",          officialName: "Brooklyn–Queens Crosstown"),
        "J":   .init(displayName: "J Train - Nassau Street",            toolbarTitle: "J Train",          officialName: "Nassau Street Local"),
        "Z":   .init(displayName: "Z Train - Nassau Street",            toolbarTitle: "Z Train",          officialName: "Nassau Street Express"),
        "L":   .init(displayName: "L Train - Canarsie",                 toolbarTitle: "L Train",          officialName: "14 Street–Canarsie Local"),
        "M":   .init(displayName: "M Train - Sixth Avenue",             toolbarTitle: "M Train",          officialName: "Queens Blvd/6 Av/Myrtle Av Local"),
        "N":   .init(displayName: "N Train - Broadway",                 toolbarTitle: "N Train",          officialName: "Broadway Express"),
        "Q":   .init(displayName: "Q Train - Broadway",                 toolbarTitle: "Q Train",          officialName: "Broadway Express"),
        "R":   .init(displayName: "R Train - Broadway",                 toolbarTitle: "R Train",          officialName: "Broadway Local"),
        "W":   .init(displayName: "W Train - Broadway",                 toolbarTitle: "W Train",          officialName: "Broadway Local"),
        "GS":  .init(displayName: "42 St Shuttle",                      toolbarTitle: "42 St Shuttle",    officialName: "42 Street Shuttle"),
        "FS":  .init(displayName: "Franklin Av Shuttle",                toolbarTitle: "Franklin Shuttle", officialName: "Franklin Avenue Shuttle"),
        "RS":  .init(displayName: "Rockaway Park Shuttle",              toolbarTitle: "Rockaway Shuttle", officialName: "Rockaway Park Shuttle"),
        "SIR": .init(displayName: "Staten Island Railway",              toolbarTitle: "SIR",              officialName: "Staten Island Railway"),
    ]

    private var lineInfo: LineNameInfo {
        Self.lineNames[line] ?? .init(displayName: "\(line) Train", toolbarTitle: "\(line) Train", officialName: "")
    }

    private var lineName: String { lineInfo.displayName }
    private var toolbarTitle: String { lineInfo.toolbarTitle }
    private var officialLineName: String { lineInfo.officialName }

    /// Get stations for a branch by name
    private func stationsForBranch(_ branch: LineRouteData.Branch) -> [Station] {
        LineRouteData.stations(withIDs: branch.stations, from: lineStations)
    }

    /// The color for this subway line
    private var lineColor: Color {
        SubwayLine.from(line)?.color ?? .gray
    }

    // MARK: - Tree Style Content

    @ViewBuilder
    private var treeStyleContent: some View {
        if routeData.branches.isEmpty {
            // No branches - simple tree view
            simpleTreeContent
        } else if let bottomBranch = routeData.bottomBranches.first {
            // Has bottom branch (like A train) - show git-style split
            gitStyleBottomBranchContent(bottomBranch)
        } else {
            simpleTreeContent
        }
    }

    /// Simple tree for lines without branches
    @ViewBuilder
    private var simpleTreeContent: some View {
        let allStations = orderedStations
        let boroughGroups = LineRouteData.sections(of: allStations)

        ForEach(Array(boroughGroups.enumerated()), id: \.element.id) { groupIndex, group in
            Section(header: Text(group.borough.rawValue)) {
                ForEach(Array(group.stations.enumerated()), id: \.element.id) { localIndex, station in
                    let position: StationPosition = station.id == allStations.first?.id ? .first
                        : station.id == allStations.last?.id ? .last : .middle
                    treeStationRow(station: station, position: position, isBranch: false)
                }
            }
        }
    }

    /// Git-style tree for lines with a bottom branch (split, like A train)
    /// Main line on left, branch indented to right at split point, then main line continues
    @ViewBuilder
    private func gitStyleBottomBranchContent(_ branch: LineRouteData.Branch) -> some View {
        // Stations before the split (up to and including branch point)
        let stationsBeforeSplit = LineRouteData.stations(withIDs: routeData.stationsBeforeBranch(branch), from: lineStations)
        let mainContinuation = LineRouteData.stations(withIDs: routeData.stationsAfterBranch(branch), from: lineStations)
        let branchStations = stationsForBranch(branch)

        // Group stations before split by borough
        let boroughGroupsBefore = LineRouteData.sections(of: stationsBeforeSplit)

        ForEach(Array(boroughGroupsBefore.enumerated()), id: \.element.id) { groupIndex, group in
            Section(header: Text(group.borough.rawValue)) {
                ForEach(Array(group.stations.enumerated()), id: \.element.id) { localIndex, station in
                    let currentGlobalIndex = boroughGroupsBefore[0..<groupIndex].reduce(0) { $0 + $1.stations.count } + localIndex
                    let isLast = (groupIndex == boroughGroupsBefore.count - 1) && (localIndex == group.stations.count - 1)
                    let position: StationPosition = currentGlobalIndex == 0 ? .first : (isLast ? .branchPoint : .middle)
                    treeStationRow(station: station, position: position, isBranch: false)
                }
            }
        }

        // Ozone Park branch (indented, splits off to the right with main line continuing on left)
        if !mainContinuation.isEmpty {
            Section(header: Text("To \(mainContinuation.last?.name ?? "")")) {
                ForEach(Array(mainContinuation.enumerated()), id: \.element.id) { index, station in
                    let position: StationPosition = index == mainContinuation.count - 1 ? .last : (index == 0 ? .first : .middle)
                    treeStationRow(station: station, position: position, isBranch: true, showMainLineContinuation: true)
                }
            }
        }

        // Far Rockaway branch continues as the main line visually (connects from Rockaway Blvd)
        if !branchStations.isEmpty {
            let branchBoroughs = LineRouteData.sections(of: branchStations)
            ForEach(Array(branchBoroughs.enumerated()), id: \.element.id) { groupIndex, group in
                let sectionTitle = groupIndex == 0 ? "To \(branch.name)" : group.borough.rawValue
                Section(header: Text(sectionTitle)) {
                    ForEach(Array(group.stations.enumerated()), id: \.element.id) { localIndex, station in
                        let isLast = (groupIndex == branchBoroughs.count - 1) && (localIndex == group.stations.count - 1)
                        let position: StationPosition = isLast ? .last : .middle
                        treeStationRow(station: station, position: position, isBranch: false)
                    }
                }
            }
        }
    }

    /// Reusable tree station row
    @ViewBuilder
    private func treeStationRow(station: Station, position: StationPosition, isBranch: Bool, showMainLineContinuation: Bool = false) -> some View {
        TreeStationRow(
            station: station,
            currentLine: line,
            position: position,
            isBranch: isBranch,
            lineColor: lineColor,
            connectingLines: station.complex?.allLines ?? station.lines,
            showMainLineContinuation: showMainLineContinuation,
            onTap: {
                // Navigate to complex if station is part of one, otherwise create virtual complex
                if let complex = station.complex {
                    selectedItem = StationDisplayItem(complex: complex)
                } else {
                    selectedItem = StationDisplayItem(station: station)
                }
            }
        )
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
    }

    var body: some View {
        List {
            // Progress Header Section
            Section {
                LineProgressHeader(
                    line: line,
                    officialName: officialLineName,
                    visitedCount: visitedCount,
                    totalCount: lineStations.count,
                    progress: progress
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            // Tree-style view for all lines
            treeStyleContent
        }
        .listStyle(.insetGrouped)
        .navigationTitle(lineName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    LineBadge(line: line, size: 28)
                        .accessibilityHidden(true) // The title says it
                    Text(toolbarTitle)
                        .font(.headline)
                }
            }
        }
        .sheet(item: $selectedItem) { item in
            ComplexDetailView(item: item)
        }
    }
}

// MARK: - Line Progress Header
struct LineProgressHeader: View {
    let line: String
    let officialName: String
    let visitedCount: Int
    let totalCount: Int
    let progress: Double

    private var lineColor: Color {
        SubwayLine.from(line)?.color ?? .gray
    }

    private var progressPercent: Int {
        progress.displayPercent(visited: visitedCount)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                // Large line badge
                LineBadge(line: line, size: 56)

                VStack(alignment: .leading, spacing: 4) {
                    // Official line name
                    Text(officialName)
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text("\(visitedCount) of \(totalCount) stops")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    // Progress bar
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.gray.opacity(0.2))

                            Capsule()
                                .fill(lineColor)
                                .frame(width: max(1, geometry.size.width * progress))
                        }
                    }
                    .frame(height: 8)
                }

                Spacer()

                // Percentage
                Text("\(progressPercent)%")
                    .font(.title2.bold())
                    .foregroundStyle(lineColor)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(officialName)
        .accessibilityValue("\(visitedCount) of \(totalCount) stops visited, \(progressPercent)%")
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

#Preview {
    NavigationStack {
        LineDetailView(line: "1")
    }
    .modelContainer(for: Station.self, inMemory: true)
}
