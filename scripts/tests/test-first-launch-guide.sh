#!/bin/bash
# Checks that the first-launch guide in README.md and docs/index.html says the same (issue #131).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

readme="$scripts_dir/../README.md"
site="$scripts_dir/../docs/index.html"

# block <file>: the lines between the first-launch markers, markers included.
block() {
    sed -n '/first-launch:start/,/first-launch:end/p' "$1"
}

# has_markers <file>: both markers are present.
has_markers() {
    grep -q 'first-launch:start' "$1" && grep -q 'first-launch:end' "$1"
}

# normalize_markdown: reduces a Markdown block to its plain text, one entry per line.
normalize_markdown() {
    grep -v -e '^[[:space:]]*$' -e '^[[:space:]]*```' -e '!\[' -e '^[[:space:]]*<!--' |
        sed -E \
            -e 's/^[[:space:]]*#+ //' \
            -e 's/^[[:space:]]*[0-9]+\. //' \
            -e 's/^[[:space:]]*- //' \
            -e 's/^[[:space:]]*> //' \
            -e 's/\*\*//g' \
            -e 's/`//g' \
            -e 's/\[([^]]*)\]\([^)]*\)/\1/g' \
            -e 's/^[[:space:]]+//' \
            -e 's/[[:space:]]+$//'
}

# normalize_html: reduces an HTML block to its plain text, one entry per line.
normalize_html() {
    grep -v -e '^[[:space:]]*$' -e '<img' -e '^[[:space:]]*<!--' |
        grep -v -E '^[[:space:]]*(<[^>]+>[[:space:]]*)+$' |
        sed -E \
            -e 's/<[^>]*>//g' \
            -e 's/&amp;/\&/g' \
            -e 's/&lt;/</g' \
            -e 's/&gt;/>/g' \
            -e 's/&quot;/"/g' \
            -e "s/&#39;/'/g" \
            -e 's/&rsaquo;/›/g' \
            -e 's/&nbsp;/ /g' \
            -e 's/^[[:space:]]+//' \
            -e 's/[[:space:]]+$//'
}

# The pre-block lines <pre><code>…</code></pre> hold only a command; they must survive the tag-only filter.
for file in "$readme" "$site"; do
    if ! has_markers "$file"; then
        echo "error: missing first-launch markers in $file"
        failures=$((failures + 1))
    fi
done

if [ "$failures" -eq 0 ]; then
    block "$readme" | normalize_markdown >"$TEST_TMP/readme.txt"
    block "$site" | sed -E 's#^[[:space:]]*<pre><code>(.*)</code></pre>[[:space:]]*$#\1#' | normalize_html >"$TEST_TMP/site.txt"

    if ! diff -u "$TEST_TMP/readme.txt" "$TEST_TMP/site.txt" >"$TEST_TMP/diff.txt"; then
        echo "FAIL: the first-launch guide differs between README.md and docs/index.html"
        sed 's/^/    /' "$TEST_TMP/diff.txt"
        failures=$((failures + 1))
    fi

    # Both sides show the same screenshots.
    block "$readme" | grep -o 'images/first-launch/[^) "]*\.png' | sed 's#.*/##' | sort >"$TEST_TMP/readme-images.txt"
    block "$site" | grep -o 'images/first-launch/[^) "]*\.png' | sed 's#.*/##' | sort >"$TEST_TMP/site-images.txt"
    if ! diff -u "$TEST_TMP/readme-images.txt" "$TEST_TMP/site-images.txt" >/dev/null; then
        echo "FAIL: README.md and docs/index.html show different first-launch screenshots"
        failures=$((failures + 1))
    fi

    # The guide has all six parts, in this order.
    expected="Verify the download
Install
Allow the first launch
Grant Accessibility access
Why is Gesto not notarized?
Advanced: Terminal"
    actual=$(block "$readme" | grep '^### ' | sed 's/^### //')
    if [ "$actual" != "$expected" ]; then
        echo "FAIL: the README guide does not have the six parts in order"
        printf '%s\n' "$actual" | sed 's/^/    /'
        failures=$((failures + 1))
    fi
    assert_file_contains "$readme" 'xattr -d com.apple.quarantine /Applications/Gesto.app'
    assert_file_contains "$readme" 'shasum -a 256 -c Gesto-X.Y.Z.dmg.sha256'
fi

finish
