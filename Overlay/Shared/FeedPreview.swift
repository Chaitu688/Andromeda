import SwiftUI
import UIKit

final class FeedProgress: ObservableObject {
    static let shared = FeedProgress()
    @Published var visited = Set<String>()
    @Published var message: String?
}

struct FeedPreview: View {
    private enum Mode: String, CaseIterable, Identifiable {
        case spawns = "Spawns"
        case raids = "Raids"
        var id: Self { self }
    }

    struct Entry: Identifiable {
        let name: String
        let stat: Int
        let minutes: Int
        let coordinates: String
        var id: String { name }
    }

    private static let samples: [Mode: [Entry]] = [
        .spawns: [
            Entry(name: "Eevee", stat: 98, minutes: 9, coordinates: "37.77700, -122.41700"),
            Entry(name: "Dratini", stat: 100, minutes: 14, coordinates: "37.77300, -122.42200"),
            Entry(name: "Snorlax", stat: 89, minutes: 21, coordinates: "37.77100, -122.41600")
        ],
        .raids: [
            Entry(name: "Dialga", stat: 5, minutes: 22, coordinates: "37.77700, -122.42300"),
            Entry(name: "Articuno", stat: 5, minutes: 31, coordinates: "37.77500, -122.41400"),
            Entry(name: "Absol", stat: 3, minutes: 13, coordinates: "37.77200, -122.41900")
        ]
    ]

    @ObservedObject private var progress = FeedProgress.shared
    @AppStorage("AndromedaDemoFeedMode") private var savedMode = Mode.spawns.rawValue
    @AppStorage("AndromedaDemoMinimumIV") private var minimumIV = 0
    @AppStorage("AndromedaDemoMinimumRaidTier") private var minimumTier = 1
    @State private var selected: Entry?
    @State private var showFilters = false
    @State private var copied = false

    init(showFilters: Bool = false) {
        _showFilters = State(initialValue: showFilters)
    }

    private var mode: Mode { Mode(rawValue: savedMode) ?? .spawns }
    private var entries: [Entry] {
        Self.remaining(mode: mode, minimum: mode == .spawns ? minimumIV : minimumTier,
                       visited: progress.visited)
    }

    private static func remaining(mode: Mode, minimum: Int, visited: Set<String>) -> [Entry] {
        (samples[mode] ?? []).filter { $0.stat >= minimum && !visited.contains($0.id) }
    }

    static func nextOverlayEntry(defaults: UserDefaults = .standard) -> Entry? {
        let mode = Mode(rawValue: defaults.string(forKey: "AndromedaDemoFeedMode") ?? "") ?? .spawns
        let minimum = mode == .spawns ? defaults.integer(forKey: "AndromedaDemoMinimumIV")
            : max(1, defaults.integer(forKey: "AndromedaDemoMinimumRaidTier"))
        return remaining(mode: mode, minimum: minimum, visited: FeedProgress.shared.visited).first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Sample data").font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button {
                    showFilters.toggle()
                } label: {
                    Label(showFilters ? "Hide filters" : "Filters", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(.bordered)
            }

            Picker("Feed mode", selection: $savedMode) {
                ForEach(Mode.allCases) { item in
                    Text(item.rawValue).tag(item.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: savedMode) { _ in clearSelection() }

            if showFilters {
                if mode == .spawns {
                    Stepper("Minimum IV: \(minimumIV)%", value: $minimumIV, in: 0...100, step: 5)
                        .onChange(of: minimumIV) { _ in clearSelection() }
                } else {
                    Stepper("Minimum tier: \(minimumTier)", value: $minimumTier, in: 1...5)
                        .onChange(of: minimumTier) { _ in clearSelection() }
                }
            }

            if let message = progress.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
            if entries.isEmpty {
                Text("No more items match your filters.").foregroundStyle(.secondary)
            }

            ForEach(entries) { entry in
                Button {
                    selected = entry
                    copied = false
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.name).fontWeight(.semibold).foregroundStyle(.primary)
                            Text(mode == .spawns ? "\(entry.stat)% IV" : "Tier \(entry.stat)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(entry.minutes) min")
                            .font(.caption).foregroundStyle(.secondary)
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 7)
                }
                .buttonStyle(.plain)
                Divider()
            }

            if let selected = selected, entries.contains(where: { $0.id == selected.id }) {
                Text(selected.name).fontWeight(.semibold)
                Text(selected.coordinates).font(.system(.footnote, design: .monospaced))
                Button(copied ? "Coordinates copied" : "Copy coordinates") {
                    UIPasteboard.general.string = selected.coordinates
                    copied = true
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func clearSelection() {
        selected = nil
        copied = false
    }
}
