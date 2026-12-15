/// A problem found while reading a release notes file (`ReleaseNotes.md` or `ReleaseNotes.en.md`). `line` is 1-based;
/// nil for problems of the whole file.
public struct ReleaseNotesIssue: Equatable, Sendable, CustomStringConvertible {
    public enum Reason: Equatable, Sendable, CustomStringConvertible {
        case missingTitle
        case noSections
        case invalidVersionHeading(String)
        /// Also used for a repeated version (the lower or equal one is dropped).
        case versionNotDescending(ReleaseVersion, previous: ReleaseVersion)
        /// The heading is not one of the group headings of `expected` (the language the file is read in).
        case unknownGroup(String, expected: Language)
        /// Also used for a repeated group.
        case groupOutOfOrder(ReleaseNotesGroupKind)
        case groupOutsideSection
        case itemOutsideGroup
        case emptyItem
        case emptyGroup(ReleaseNotesGroupKind)
        case emptySection(ReleaseVersion)
        case inlineMarkup
        case unexpectedLine
        /// Only reported by `ReleaseNotesValidation`, never by the parser.
        case missingReleaseSection(ReleaseVersion)
        /// Only reported by `ReleaseNotesParity` (issue #266): the version has a section in one file only.
        case sectionOnlyIn(ReleaseVersion, Language)
        /// Only reported by `ReleaseNotesParity`: the two files hold different groups for the version.
        case groupsDiffer(ReleaseVersion)
        /// Only reported by `ReleaseNotesParity`: a group has a different number of items in the two files.
        case itemCountDiffers(ReleaseVersion, ReleaseNotesGroupKind)

        public var description: String {
            switch self {
            case .missingTitle:
                return "missing title line \"# …\""
            case .noSections:
                return "no version sections"
            case let .invalidVersionHeading(text):
                return "invalid version heading \"\(text)\", expected ## X.Y.Z"
            case let .versionNotDescending(version, previous):
                return "version \(version) is not lower than \(previous) above it"
            case let .unknownGroup(name, expected):
                let names = ReleaseNotesGroupKind.allCases.map { $0.heading(in: expected) }
                return "unknown group \"\(name)\", expected \(names[0]), \(names[1]) or \(names[2])"
            case let .groupOutOfOrder(kind):
                return "group \(kind.bothHeadings) is out of order or repeated"
            case .groupOutsideSection:
                return "group heading before any version section"
            case .itemOutsideGroup:
                return "item before any group heading"
            case .emptyItem:
                return "empty item"
            case let .emptyGroup(kind):
                return "group \(kind.bothHeadings) has no items"
            case let .emptySection(version):
                return "section \(version) has no groups"
            case .inlineMarkup:
                return "inline markup (** __ ` ]( ) is not allowed"
            case .unexpectedLine:
                return "unexpected line"
            case let .missingReleaseSection(version):
                return "no section ## \(version)"
            case let .sectionOnlyIn(version, language):
                let name = language == .german ? "German" : "English"
                return "section \(version) exists only in the \(name) file"
            case let .groupsDiffer(version):
                return "section \(version) has different groups in the two files"
            case let .itemCountDiffers(version, kind):
                return "group \(kind.bothHeadings) of section \(version) has a different number of items in the two files"
            }
        }
    }

    public let line: Int?
    public let reason: Reason

    public init(line: Int?, reason: Reason) {
        self.line = line
        self.reason = reason
    }

    /// "line 12: <reason>", or just the reason for problems of the whole file.
    public var description: String {
        guard let line else { return reason.description }
        return "line \(line): \(reason.description)"
    }
}

/// The valid parts of a release notes file and every problem found in it.
public struct ReleaseNotesParseResult: Equatable, Sendable {
    public let notes: ReleaseNotes
    public let issues: [ReleaseNotesIssue]

    public init(notes: ReleaseNotes, issues: [ReleaseNotesIssue]) {
        self.notes = notes
        self.issues = issues
    }
}

/// Reads a release notes file. Never throws, never traps: it keeps everything valid and reports the rest.
public enum ReleaseNotesParser {
    /// Returns the valid sections and all problems, sorted by line (file-level problems first). The group headings
    /// are read in `language`: German for `ReleaseNotes.md`, English for `ReleaseNotes.en.md`.
    public static func parse(_ text: String, language: Language = .german) -> ReleaseNotesParseResult {
        var source = text.unicodeScalars
        if source.first == "\u{FEFF}" {
            source = String.UnicodeScalarView(source.dropFirst())
        }
        var builder = Builder(language: language)
        // `isNewline` matches "\r\n" as one character, so CRLF files split correctly.
        let lines = String(source).split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, rawLine) in lines.enumerated() {
            builder.process(line: trimmedTrailing(rawLine), number: index + 1)
        }
        builder.finish()

        let ordered = builder.issues.enumerated().sorted { first, second in
            let firstLine = first.element.line ?? 0
            let secondLine = second.element.line ?? 0
            if firstLine != secondLine { return firstLine < secondLine }
            return first.offset < second.offset
        }.map(\.element)
        return ReleaseNotesParseResult(notes: ReleaseNotes(sections: builder.sections), issues: ordered)
    }

    private static func trimmedTrailing(_ line: Substring) -> Substring {
        var result = line
        while let last = result.last, last == " " || last == "\t" {
            result.removeLast()
        }
        return result
    }

    /// The parse state. A section that is invalid keeps `valid == false`: its lines are read but dropped.
    private struct Builder {
        struct Section {
            let version: ReleaseVersion?
            let line: Int
            var groups: [ReleaseNotesGroup] = []
            let valid: Bool
        }

        struct OpenGroup {
            let kind: ReleaseNotesGroupKind
            let line: Int
            var items: [String] = []
        }

        let language: Language
        var sawTitle = false
        var sawSection = false
        var previousVersion: ReleaseVersion?
        var current: Section?
        var currentGroup: OpenGroup?
        var lastGroupKind: ReleaseNotesGroupKind?
        /// Items are skipped after a group heading was dropped; their problem is already reported.
        var skipItems = false
        var sections: [ReleaseNotesSection] = []
        var issues: [ReleaseNotesIssue] = []

        mutating func report(_ line: Int?, _ reason: ReleaseNotesIssue.Reason) {
            issues.append(ReleaseNotesIssue(line: line, reason: reason))
        }

        mutating func process(line: Substring, number: Int) {
            if line.isEmpty { return }
            if let first = line.first, first == " " || first == "\t" {
                report(number, .unexpectedLine)
            } else if line.hasPrefix("### ") {
                startGroup(line: line, number: number)
            } else if line.hasPrefix("## ") {
                startSection(heading: line.dropFirst(3), number: number)
            } else if line.hasPrefix("# ") {
                if !sawTitle && !sawSection {
                    sawTitle = true
                } else {
                    report(number, .unexpectedLine)
                }
            } else if line == "-" || line.hasPrefix("- ") {
                addItem(line: line, number: number)
            } else {
                report(number, .unexpectedLine)
            }
        }

        mutating func finish() {
            closeSection()
            if !sawTitle { report(nil, .missingTitle) }
            if !sawSection { report(nil, .noSections) }
        }

        mutating func startSection(heading: Substring, number: Int) {
            sawSection = true
            closeSection()
            skipItems = false
            lastGroupKind = nil

            guard !heading.hasPrefix("v"), let version = ReleaseVersion(String(heading)) else {
                report(number, .invalidVersionHeading(String(heading)))
                current = Section(version: nil, line: number, valid: false)
                return
            }
            if let previous = previousVersion, !(version < previous) {
                report(number, .versionNotDescending(version, previous: previous))
                current = Section(version: version, line: number, valid: false)
                return
            }
            previousVersion = version
            current = Section(version: version, line: number, valid: true)
        }

        mutating func startGroup(line: Substring, number: Int) {
            guard let section = current else {
                report(number, .groupOutsideSection)
                skipItems = true
                return
            }
            guard section.valid else { return }

            closeGroup()
            let name = String(line.dropFirst(4))
            guard let kind = ReleaseNotesGroupKind(heading: name, in: language) else {
                report(number, .unknownGroup(name, expected: language))
                skipItems = true
                return
            }
            if let last = lastGroupKind, groupIndex(kind) <= groupIndex(last) {
                report(number, .groupOutOfOrder(kind))
                skipItems = true
                return
            }
            currentGroup = OpenGroup(kind: kind, line: number)
            lastGroupKind = kind
            skipItems = false
        }

        mutating func addItem(line: Substring, number: Int) {
            // Checks in this order; the first one that applies decides.
            if let section = current, !section.valid { return }
            if skipItems { return }
            guard current != nil, currentGroup != nil else {
                report(number, .itemOutsideGroup)
                return
            }
            let text = String(line.dropFirst(1).drop(while: { $0 == " " || $0 == "\t" }))
            if text.isEmpty {
                report(number, .emptyItem)
                return
            }
            if containsInlineMarkup(text) {
                report(number, .inlineMarkup)
            }
            currentGroup?.items.append(text)
        }

        mutating func closeGroup() {
            guard let group = currentGroup else { return }
            currentGroup = nil
            if group.items.isEmpty {
                report(group.line, .emptyGroup(group.kind))
            } else {
                current?.groups.append(ReleaseNotesGroup(kind: group.kind, items: group.items))
            }
        }

        mutating func closeSection() {
            closeGroup()
            guard let section = current else { return }
            current = nil
            guard section.valid, let version = section.version else { return }
            if section.groups.isEmpty {
                report(section.line, .emptySection(version))
            } else {
                sections.append(ReleaseNotesSection(version: version, groups: section.groups))
            }
        }

        func groupIndex(_ kind: ReleaseNotesGroupKind) -> Int {
            ReleaseNotesGroupKind.allCases.firstIndex(of: kind) ?? 0
        }

        func containsInlineMarkup(_ text: String) -> Bool {
            text.contains("**") || text.contains("__") || text.contains("`") || text.contains("](")
        }
    }
}
