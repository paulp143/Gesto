/// Which file the loaded menu layout came from.
public enum MenuLayoutSource: Sendable, Equatable {
    /// The optional user file (`menu.json`).
    case user
    /// The default layout shipped in the app bundle.
    case bundled
    /// No usable file; the layout is empty and the menu cannot open.
    case none
}

/// Result of choosing a menu layout.
public struct MenuLoadResult: Sendable, Equatable {
    public let layout: MenuLayout
    public let source: MenuLayoutSource
    /// User-file errors first, then bundled-file errors (only if the bundled file was decoded).
    public let errors: [MenuLoadError]
}

/// Chooses the menu layout from the optional user file and the bundled default (issue #23).
/// Pure: the platform layer delivers the raw files.
public enum MenuLoader {
    /// `user == nil` means there is no user file (no error). `data == nil` is reported as `.unreadableFile`.
    ///
    /// A user file without a file-level error replaces the default entirely, even if some entries
    /// were rejected. Otherwise the bundled default is decoded; if that fails too, the layout is
    /// `.empty` and the source `.none`.
    public static func load(bundled: ProfileFile, user: ProfileFile?) -> MenuLoadResult {
        var errors: [MenuLoadError] = []
        if let user {
            let result = decode(user)
            errors += result.errors
            if let layout = result.layout {
                return MenuLoadResult(layout: layout, source: .user, errors: errors)
            }
        }
        let result = decode(bundled)
        errors += result.errors
        if let layout = result.layout {
            return MenuLoadResult(layout: layout, source: .bundled, errors: errors)
        }
        return MenuLoadResult(layout: .empty, source: .none, errors: errors)
    }

    private static func decode(_ file: ProfileFile) -> MenuDecodingResult {
        guard let data = file.data else {
            return MenuDecodingResult(
                layout: nil,
                errors: [MenuLoadError(source: file.name, reason: .unreadableFile)]
            )
        }
        return MenuDecoder.decode(data, source: file.name)
    }
}
