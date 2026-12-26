import SwiftUI
import SwiftData

/// Main list view displaying subway stations grouped by complex
struct StationListView: View {
    @Query(sort: \Station.name) private var stations: [Station]
    @Query(sort: \StationComplex.name) private var complexes: [StationComplex]

    @State private var searchText = ""
    @State private var selectedBorough: Borough? = nil
    @State private var selectedLine: String? = nil
    @State private var visitedFilter: StationFilter = .all
    @State private var sortOption: StationSort = .name
    @State private var selectedItem: StationDisplayItem?

    /// Apply the active search / borough / line / visited filters and sort.
    /// Single-pass filter combining all active predicates, followed by a sort.
    private func filteredItems(from displayItems: [StationDisplayItem]) -> [StationDisplayItem] {
        var result = displayItems.filter { item in
            (searchText.isEmpty
                || item.name.localizedCaseInsensitiveContains(searchText)
                || item.lines.contains { $0.localizedCaseInsensitiveContains(searchText) }
                || item.borough.rawValue.localizedCaseInsensitiveContains(searchText))
            && (selectedBorough == nil || item.borough == selectedBorough)
            && (selectedLine == nil || item.lines.contains(selectedLine!))
            && (visitedFilter == .all
                || (visitedFilter == .visited && item.isVisited)
                || (visitedFilter == .unvisited && !item.isVisited))
        }

        switch sortOption {
        case .name:
            result.sort { $0.name < $1.name }
        case .borough:
            result.sort { ($0.borough.rawValue, $0.name) < ($1.borough.rawValue, $1.name) }
        case .recentlyVisited:
            result.sort { ($0.lastVisitedDate ?? .distantPast) > ($1.lastVisitedDate ?? .distantPast) }
        }

        return result
    }

    // Lines ordered by trunk line (MTA standard grouping)
    private let allLines = SubwayLine.displayOrder

    var body: some View {
        let displayItems = StationDisplayItem.createDisplayItems(stations: stations, complexes: complexes)
        let totalCount = displayItems.count
        let visitedCount = displayItems.reduce(into: 0) { count, item in
            if item.isVisited { count += 1 }
        }
        let progress = totalCount > 0 ? Double(visitedCount) / Double(totalCount) : 0
        let visibleItems = filteredItems(from: displayItems)

        return NavigationStack {
            VStack(spacing: 0) {
                // Progress Header
                ProgressHeader(
                    visitedCount: visitedCount,
                    totalCount: totalCount,
                    progress: progress
                )

                // Line Filter Bar
                LineFilterBar(selectedLine: $selectedLine, allLines: allLines)
                    .background(Color(.secondarySystemBackground))

                // Active Filter Chips (borough and status only)
                if selectedBorough != nil || visitedFilter != .all {
                    FilterChipsView(
                        selectedBorough: $selectedBorough,
                        visitedFilter: $visitedFilter
                    )
                }

                // Station List
                List {
                    ForEach(visibleItems) { item in
                        StationDisplayRowView(item: item) {
                            item.toggleVisited()
                        }
                        .onTapGesture {
                            selectedItem = item
                        }
                        .accessibilityAction {
                            selectedItem = item
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                item.toggleVisited()
                            } label: {
                                Label(
                                    item.isVisited ? "Unvisit" : "Visit",
                                    systemImage: item.isVisited ? "xmark.circle" : "checkmark.circle"
                                )
                            }
                            .tint(item.isVisited ? .orange : .blue)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Stops")
            .searchable(text: $searchText, prompt: "Search stops, lines, or boroughs")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        // Sort Options
                        Section("Sort By") {
                            ForEach(StationSort.allCases) { sort in
                                Button {
                                    sortOption = sort
                                } label: {
                                    HStack {
                                        Text(sort.rawValue)
                                        if sortOption == sort {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }

                        // Filter by Visited Status
                        Section("Filter by Status") {
                            ForEach(StationFilter.allCases) { filter in
                                Button {
                                    visitedFilter = filter
                                } label: {
                                    HStack {
                                        Text(filter.rawValue)
                                        if visitedFilter == filter {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }

                        // Filter by Borough
                        Section("Filter by Borough") {
                            Button("All Boroughs") {
                                selectedBorough = nil
                            }
                            ForEach(Borough.allCases) { borough in
                                Button {
                                    selectedBorough = borough
                                } label: {
                                    HStack {
                                        Text(borough.rawValue)
                                        if selectedBorough == borough {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .accessibilityLabel("Sort and filter")
                    }
                }
            }
            .sheet(item: $selectedItem) { item in
                ComplexDetailView(item: item)
            }
        }
    }
}

// MARK: - Progress Header
struct ProgressHeader: View {
    let visitedCount: Int
    let totalCount: Int
    let progress: Double

    private var progressPercent: Int {
        progress.displayPercent(visited: visitedCount)
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(visitedCount)/\(totalCount)")
                .font(.subheadline.bold())

            ProgressView(value: progress)
                .tint(.blue)

            Text("\(progressPercent)%")
                .font(.subheadline.bold())
                .foregroundStyle(.blue)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemBackground))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Overall progress")
        .accessibilityValue("\(visitedCount) of \(totalCount) stops visited, \(progressPercent)%")
    }
}

// MARK: - Filter Chips View
struct FilterChipsView: View {
    @Binding var selectedBorough: Borough?
    @Binding var visitedFilter: StationFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let borough = selectedBorough {
                    FilterChip(text: borough.rawValue) {
                        selectedBorough = nil
                    }
                }

                if visitedFilter != .all {
                    FilterChip(text: visitedFilter.rawValue) {
                        visitedFilter = .all
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(Color(.secondarySystemBackground))
    }
}

struct FilterChip: View {
    let text: String
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                .font(.caption)
            Button {
                onRemove()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
            }
            .accessibilityLabel("Remove \(text) filter")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.blue.opacity(0.2))
        .foregroundStyle(.blue)
        .clipShape(Capsule())
    }
}

// MARK: - Line Filter Bar
struct LineFilterBar: View {
    @Binding var selectedLine: String?
    let allLines: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // All lines button
                Button {
                    selectedLine = nil
                } label: {
                    Text("All")
                        .font(.caption.bold())
                        .foregroundStyle(selectedLine == nil ? .white : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(selectedLine == nil ? Color.blue : Color(.tertiarySystemBackground))
                        .clipShape(Capsule())
                }
                .accessibilityLabel("All lines")
                .accessibilityAddTraits(selectedLine == nil ? .isSelected : [])

                ForEach(allLines, id: \.self) { line in
                    Button {
                        selectedLine = selectedLine == line ? nil : line
                    } label: {
                        LineBadge(line: line, size: 28)
                            .opacity(selectedLine == nil || selectedLine == line ? 1.0 : 0.4)
                    }
                    .accessibilityAddTraits(selectedLine == line ? .isSelected : [])
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }
}

#Preview {
    StationListView()
        .modelContainer(for: [Station.self, StationComplex.self], inMemory: true)
}
