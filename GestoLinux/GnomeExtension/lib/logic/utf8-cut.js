// Cuts the selected text to the most the daemon takes. No GNOME imports.

/** The longest start of `text` whose UTF-8 form has at most `maximumBytes`; never half a character. */
export function cutToBytes(text, maximumBytes) {
    const encoder = new TextEncoder();
    let bytes = 0;
    let end = 0;
    // A loop over a string yields whole characters, also those of two UTF-16 units.
    for (const character of text) {
        bytes += encoder.encode(character).length;
        if (bytes > maximumBytes)
            break;
        end += character.length;
    }
    return text.slice(0, end);
}
