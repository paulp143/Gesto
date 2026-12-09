import Foundation

/// Outcome of adding or editing a web search entry (issue #229).
public enum SearchEntryChange: Sendable, Equatable {
    case done
    case rejected(SearchEngineInputError)
    case listFull
    case notFound
}

extension GestoSettings {
    /// Enabled entries in list order. Called once per menu open, not per event.
    public var enabledSearchMenuEntries: [SearchMenuEntry] {
        searchMenuEntries.filter(\.isEnabled)
    }

    /// Turns the entry with `id` on or off. Unknown ids change nothing.
    public mutating func setSearchMenuEntry(id: String, enabled: Bool) {
        guard let index = searchMenuEntries.firstIndex(where: { $0.id == id }) else { return }
        searchMenuEntries[index].isEnabled = enabled
    }

    /// Moves entries the way SwiftUI's `onMove` reports them: `toOffset` is the gap before which
    /// the entries land, in the list as it was before the move. Offsets out of range are ignored.
    public mutating func moveSearchMenuEntries(fromOffsets: IndexSet, toOffset: Int) {
        let valid = fromOffsets.filter { $0 >= 0 && $0 < searchMenuEntries.count }
        guard !valid.isEmpty else { return }
        let destination = min(max(toOffset, 0), searchMenuEntries.count)
        let moving = valid.sorted().map { searchMenuEntries[$0] }
        let removedBeforeDestination = valid.filter { $0 < destination }.count
        var remaining = searchMenuEntries
        for index in valid.sorted(by: >) {
            remaining.remove(at: index)
        }
        remaining.insert(contentsOf: moving, at: destination - removedBeforeDestination)
        searchMenuEntries = remaining
    }

    /// Moves the entry with `id` one place up (`-1`) or down (`+1`), or by any offset. The target
    /// is clamped to the list. Unknown ids change nothing.
    public mutating func moveSearchMenuEntry(id: String, by offset: Int) {
        guard let index = searchMenuEntries.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(index + offset, 0), searchMenuEntries.count - 1)
        guard target != index else { return }
        // SwiftUI-style gap: moving down lands after the target index.
        moveSearchMenuEntries(fromOffsets: IndexSet(integer: index), toOffset: target > index ? target + 1 : target)
    }

    /// Adds a web search before the fixed entries, enabled. The caller supplies a unique `id`.
    /// Checks in this order: the input is valid, the list has room, the id is usable and unused.
    public mutating func addSearchWebEntry(name: String, urlTemplate: String, id: String) -> SearchEntryChange {
        let engine: SearchWebEngine
        switch SearchWebEngine.validated(name: name, urlTemplate: urlTemplate) {
        case .failure(let error): return .rejected(error)
        case .success(let valid): engine = valid
        }
        guard searchMenuEntries.count < SearchMenuEntry.maximumCount else { return .listFull }
        guard !searchMenuEntries.contains(where: { $0.id == id }),
              let entry = SearchMenuEntry(id: id, target: .web(engine)) else { return .notFound }
        let insertIndex = searchMenuEntries.firstIndex(where: \.isFixed) ?? searchMenuEntries.count
        searchMenuEntries.insert(entry, at: insertIndex)
        return .done
    }

    /// Changes name and template of the web entry with `id`. Keeps its place and its on/off state.
    /// Fixed and unknown entries are `notFound`.
    public mutating func updateSearchWebEntry(id: String, name: String, urlTemplate: String) -> SearchEntryChange {
        guard let index = searchMenuEntries.firstIndex(where: { $0.id == id }),
              !searchMenuEntries[index].isFixed else { return .notFound }
        switch SearchWebEngine.validated(name: name, urlTemplate: urlTemplate) {
        case .failure(let error):
            return .rejected(error)
        case .success(let engine):
            searchMenuEntries[index].target = .web(engine)
            return .done
        }
    }

    /// Removes the web entry with `id`. Returns `false` for fixed and unknown entries.
    @discardableResult
    public mutating func removeSearchMenuEntry(id: String) -> Bool {
        guard let index = searchMenuEntries.firstIndex(where: { $0.id == id }),
              !searchMenuEntries[index].isFixed else { return false }
        searchMenuEntries.remove(at: index)
        return true
    }
}

/// Reads one stored search menu entry. Never throws: a broken entry becomes `nil` and is skipped.
struct LossySearchMenuEntry: Decodable {
    let entry: SearchMenuEntry?

    private enum Keys: String, CodingKey {
        case id, kind, name, url, enabled
    }

    init(from decoder: any Decoder) throws {
        entry = Self.decodeEntry(from: decoder)
    }

    private static func decodeEntry(from decoder: any Decoder) -> SearchMenuEntry? {
        guard let container = try? decoder.container(keyedBy: Keys.self),
              let id = try? container.decode(String.self, forKey: .id),
              let kind = try? container.decode(String.self, forKey: .kind) else { return nil }
        let enabled = ((try? container.decodeIfPresent(Bool.self, forKey: .enabled)) ?? nil) ?? true
        switch kind {
        case "spotlight":
            return SearchMenuEntry(id: id, target: .spotlight, isEnabled: enabled)
        case "finder":
            return SearchMenuEntry(id: id, target: .finder, isEnabled: enabled)
        case "web":
            guard let name = try? container.decode(String.self, forKey: .name),
                  let template = try? container.decode(String.self, forKey: .url),
                  let engine = SearchWebEngine(name: name, urlTemplate: template) else { return nil }
            return SearchMenuEntry(id: id, target: .web(engine), isEnabled: enabled)
        default:
            return nil
        }
    }
}

/// Writes one search menu entry as `{"id","kind","name"?,"url"?,"enabled"}`.
struct EncodedSearchMenuEntry: Encodable {
    let entry: SearchMenuEntry

    init(_ entry: SearchMenuEntry) {
        self.entry = entry
    }

    private enum Keys: String, CodingKey {
        case id, kind, name, url, enabled
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(entry.id, forKey: .id)
        try container.encode(entry.kindName, forKey: .kind)
        if case .web(let engine) = entry.target {
            try container.encode(engine.name, forKey: .name)
            try container.encode(engine.urlTemplate, forKey: .url)
        }
        try container.encode(entry.isEnabled, forKey: .enabled)
    }
}

private extension SearchMenuEntry {
    var kindName: String {
        switch target {
        case .web: "web"
        case .spotlight: "spotlight"
        case .finder: "finder"
        }
    }
}
