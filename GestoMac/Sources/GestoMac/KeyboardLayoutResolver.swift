import Carbon.HIToolbox
import CoreGraphics
import GestoCore

/// Resolves the virtual key code that types a character on a keyboard layout. Runs only when a
/// gesture fires, never on mouse events.
enum KeyboardLayoutResolver {
    /// Lowest key code in 0..<128 whose key types exactly `character` while ⌘ is held on the
    /// layout in `layoutData` ('uchr' data). `nil` if no key does or the data is empty.
    static func keyCode(for character: UniChar, in layoutData: CFData, keyboardType: UInt32) -> CGKeyCode? {
        guard CFDataGetLength(layoutData) > 0, let bytes = CFDataGetBytePtr(layoutData) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        for code in 0..<128 {
            if translate(UInt16(code), layout: layout, keyboardType: keyboardType) == character {
                return CGKeyCode(code)
            }
        }
        return nil
    }

    /// Key code for `shortcut`: the first match in `layouts` (in order, trying `shortcut.characters` in order per layout), otherwise
    /// `shortcut.fallbackKeyCode`. Never fails. Empty `characters` (special keys, issue #76) returns `fallbackKeyCode`.
    static func keyCode(for shortcut: ActionShortcut, in layouts: [CFData], keyboardType: UInt32) -> CGKeyCode {
        for layout in layouts {
            for character in shortcut.characters {
                if let code = keyCode(for: character, in: layout, keyboardType: keyboardType) {
                    return code
                }
            }
        }
        return shortcut.fallbackKeyCode
    }

    /// Character the key with `keyCode` types while ⌘ is held, on the first layout in `layouts`
    /// whose result is in `KeyCombination.supportedKeys` (lowercased). Same translate state as
    /// `keyCode(for:in:keyboardType:)`, so recording and sending round-trip. `nil` if no layout
    /// yields a supported character (arrows, umlauts, empty data).
    static func character(forKeyCode keyCode: CGKeyCode, in layouts: [CFData], keyboardType: UInt32) -> Character? {
        for layout in layouts {
            if let c = character(forKeyCode: keyCode, in: layout, keyboardType: keyboardType),
               let lowered = String(c).lowercased().first,
               KeyCombination.isSupportedKey(lowered) {
                return lowered
            }
        }
        return nil
    }

    /// Single-layout variant; `nil` for empty data or a result that is not exactly one UTF-16 unit.
    static func character(forKeyCode keyCode: CGKeyCode, in layoutData: CFData, keyboardType: UInt32) -> Character? {
        guard CFDataGetLength(layoutData) > 0, let bytes = CFDataGetBytePtr(layoutData) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        guard let unichar = translate(UInt16(keyCode), layout: layout, keyboardType: keyboardType) else { return nil }
        return Unicode.Scalar(unichar).map(Character.init)
    }

    private static func translate(
        _ code: UInt16,
        layout: UnsafePointer<UCKeyboardLayout>,
        keyboardType: UInt32
    ) -> UniChar? {
        // ⌘ held: some layouts (e.g. Russian) switch to Latin letters only with Command.
        let modifierState = UInt32((cmdKey >> 8) & 0xFF)
        var buffer = [UniChar](repeating: 0, count: 4)
        var length = 0
        var deadKeyState: UInt32 = 0
        let status = UCKeyTranslate(
            layout,
            code,
            UInt16(kUCKeyActionDown),
            modifierState,
            keyboardType,
            OptionBits(kUCKeyTranslateNoDeadKeysMask),
            &deadKeyState,
            buffer.count,
            &length,
            &buffer
        )
        guard status == noErr, length == 1 else { return nil }
        return buffer[0]
    }

    /// 'uchr' data of the current keyboard layout, then of the current ASCII-capable layout.
    /// Entries without layout data are skipped; may be empty. Main actor only (Text Input Sources).
    @MainActor static func currentLayouts() -> [CFData] {
        let sources = [
            TISCopyCurrentKeyboardLayoutInputSource(),
            TISCopyCurrentASCIICapableKeyboardLayoutInputSource(),
        ]
        return sources.compactMap { unmanaged -> CFData? in
            guard let source = unmanaged?.takeRetainedValue() else { return nil }
            // The layout data belongs to `source`. Keep `source` alive until the data is retained
            // by a strong reference, otherwise ARC may release it right after the property read.
            return withExtendedLifetime(source) {
                guard let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
                else { return nil }
                return Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue()
            }
        }
    }

    /// Hardware keyboard type for `UCKeyTranslate`.
    static var currentKeyboardType: UInt32 { UInt32(LMGetKbdType()) }
}
