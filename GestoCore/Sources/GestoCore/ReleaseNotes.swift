/// Group headings of ReleaseNotes.md (issue #240). The raw values are part of the file format and are German,
/// because the release notes are user-facing text. `heading(in:)` gives the heading per language: the English file
/// `ReleaseNotes.en.md` uses New, Improved and Fixed (issue #266).
public enum ReleaseNotesGroupKind: String, CaseIterable, Sendable {
    case new = "Neu"
    case improved = "Verbessert"
    case fixed = "Behoben"
}

/// One group of a version section, with its items in file order.
public struct ReleaseNotesGroup: Equatable, Sendable {
    public let kind: ReleaseNotesGroupKind
    public let items: [String]

    public init(kind: ReleaseNotesGroupKind, items: [String]) {
        self.kind = kind
        self.items = items
    }
}

/// The notes of one release version.
public struct ReleaseNotesSection: Equatable, Sendable {
    public let version: ReleaseVersion
    public let groups: [ReleaseNotesGroup]

    public init(version: ReleaseVersion, groups: [ReleaseNotesGroup]) {
        self.version = version
        self.groups = groups
    }
}

/// Which sections to show.
public enum ReleaseNotesSelection: Equatable, Sendable {
    case all
    /// Sections with `than < version <= upTo`.
    case newer(than: ReleaseVersion, upTo: ReleaseVersion)
    case only(ReleaseVersion)
}

/// The valid sections of one release notes file, newest first.
public struct ReleaseNotes: Equatable, Sendable {
    /// Newest first, strictly descending.
    public let sections: [ReleaseNotesSection]

    public init(sections: [ReleaseNotesSection]) {
        self.sections = sections
    }

    /// The sections that match `selection`, in file order (newest first).
    public func sections(for selection: ReleaseNotesSelection) -> [ReleaseNotesSection] {
        switch selection {
        case .all:
            return sections
        case let .newer(than, upTo):
            return sections.filter { than < $0.version && $0.version <= upTo }
        case let .only(version):
            return sections.filter { $0.version == version }
        }
    }
}
