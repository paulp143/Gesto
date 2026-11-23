#!/bin/bash
# Checks the GitHub Pages site for external resources, tracking and unsafe scripts (issue #134).
# One script of our own is allowed: docs/site.js, loaded from the same origin. It must not talk to the
# network, store anything or evaluate code.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

docs_dir="$scripts_dir/../docs"

# assert_no_match <file> <extended regex> <description>: the file has no line matching the pattern.
assert_no_match() {
    if grep -Eiq -- "$2" "$1" 2>/dev/null; then
        echo "FAIL: $(basename "$1") contains $3"
        failures=$((failures + 1))
    fi
}

# fail <message>
fail() {
    echo "FAIL: $1"
    failures=$((failures + 1))
}

if [ ! -f "$docs_dir/.nojekyll" ]; then
    fail "docs/.nojekyll is missing"
fi
if [ ! -f "$docs_dir/index.html" ]; then
    fail "docs/index.html is missing"
fi

for file in "$docs_dir"/*.html "$docs_dir"/*.css "$docs_dir"/*.js; do
    [ -f "$file" ] || continue
    name=$(basename "$file")

    # No frames, forms or external resources of any kind, in any file type.
    assert_no_match "$file" 'javascript:' "a javascript: URL"
    assert_no_match "$file" '<(iframe|object|embed|form)' "a frame, object, embed or form"
    assert_no_match "$file" '@import' "@import"
    assert_no_match "$file" 'url\(["'\'' ]*(https?:|//|data:)' "an external or inline url()"
    assert_no_match "$file" 'http://' "an http:// URL"
    assert_no_match "$file" 'fonts\.(googleapis|gstatic)' "a web font host"
    assert_no_match "$file" '[[:space:]]on[a-z]+=' "an event handler attribute"

    case "$name" in
    *.js)
        # The script reaches nothing outside the page: no network, no storage, no code evaluation.
        assert_no_match "$file" 'https?:' "a URL"
        assert_no_match "$file" '\b(fetch|XMLHttpRequest|WebSocket|EventSource|sendBeacon|importScripts)\b' "a network API"
        assert_no_match "$file" '\b(localStorage|sessionStorage|indexedDB|document\.cookie)\b' "a storage API"
        assert_no_match "$file" '(^|[^.[:alnum:]_])eval[[:space:]]*\(|new[[:space:]]+Function' "dynamic code evaluation"
        assert_no_match "$file" '\bimport[[:space:]]*\(|^[[:space:]]*import[[:space:]]' "an import"
        assert_no_match "$file" 'innerHTML|outerHTML|insertAdjacentHTML|document\.write' "HTML injection"
        ;;
    *.html)
        # No inline styles (blocked by the policy anyway) and no inline scripts.
        assert_no_match "$file" '[[:space:]]style=' "an inline style attribute"
        scripts=$(grep -o '<script[^>]*>' "$file" || true)
        if [ -n "$scripts" ] && [ "$scripts" != '<script src="site.js" defer>' ]; then
            fail "$name has a script tag other than the one local script: $scripts"
        fi
        assert_no_match "$file" '<script[^>]*>[[:space:]]*[^<[:space:]]' "inline script code"

        # Every src is a relative path inside docs/.
        while IFS= read -r value; do
            case "$value" in
            *:* | /* | "")
                fail "$name has a src that is not relative: $value"
                ;;
            *)
                [ -f "$docs_dir/$value" ] || fail "$name: src target does not exist: $value"
                ;;
            esac
        done < <(grep -o 'src="[^"]*"' "$file" | sed 's/^src="//; s/"$//')

        # Every href is an anchor, a pinned https link, or an existing relative file.
        while IFS= read -r value; do
            case "$value" in
            https://github.com/paulp143/* | https://www.apache.org/licenses/*) ;;
            \#*) ;;
            *:* | /* | "")
                fail "$name has an href that is not allowed: $value"
                ;;
            *)
                target=${value%%#*}
                if [ -n "$target" ] && [ ! -f "$docs_dir/$target" ]; then
                    fail "$name: href target does not exist: $value"
                fi
                ;;
            esac
        done < <(grep -o 'href="[^"]*"' "$file" | sed 's/^href="//; s/"$//')
        ;;
    esac
done

index="$docs_dir/index.html"
assert_file_contains "$index" '<meta name="viewport"'
assert_file_contains "$index" 'http-equiv="Content-Security-Policy"'
assert_file_contains "$index" "default-src 'none'"
assert_file_contains "$index" "script-src 'self'"
assert_no_match "$index" "unsafe-(inline|eval)" "an unsafe Content-Security-Policy source"
assert_file_contains "$index" 'id="first-launch"'
assert_file_contains "$index" '<html lang="en">'
assert_file_contains "$docs_dir/style.css" 'prefers-reduced-motion'
assert_file_contains "$docs_dir/site.js" 'prefers-reduced-motion'

finish
