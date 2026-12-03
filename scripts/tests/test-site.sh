#!/bin/bash
# Checks the GitHub Pages site for external resources, tracking and unsafe scripts (issue #134).
# One script of our own is allowed: docs/site.js, loaded from the same origin. It must not talk to the
# network, store anything or evaluate code.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

docs_dir="${SITE_DOCS_DIR:-$scripts_dir/../docs}"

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
        assert_no_match "$file" 'innerHTML|outerHTML|insertAdjacentHTML|document\.write|setHTMLUnsafe|DOMParser|createContextualFragment|srcdoc' "HTML injection"
        assert_no_match "$file" '\b(location|navigator|postMessage|Worker|SharedWorker|WebAssembly|cookieStore|openDatabase|caches)\b' "an API that leaves the page"
        assert_no_match "$file" 'window\.open|new[[:space:]]+(Image|Audio|Option)|\b(Image|Audio)[[:space:]]*\(' "a way to request a resource"
        assert_no_match "$file" 'createElement|setAttribute|\.src\b|\.href\b|\bconstructor\b' "dynamic element creation"
        assert_no_match "$file" '[]A-Za-z0-9_$)][[:space:]]*\[[[:space:]]*["'\'']' "property access by string"
        assert_no_match "$file" '\b(setTimeout|setInterval)[[:space:]]*\([[:space:]]*["'\'']' "a timer that evaluates a string"
        ;;
    *.html)
        # No inline styles (blocked by the policy anyway) and no inline scripts.
        assert_no_match "$file" '[[:space:]]style=' "an inline style attribute"

        ;;
    esac
done

# Nothing else may sit in docs/: another page would have no Content-Security-Policy, and an image format
# such as SVG can carry script.
unexpected=$(cd "$docs_dir" && find . -type f \
    ! -name '.nojekyll' ! -name index.html ! -name style.css ! -name site.js ! -name signing.md \
    ! -path './images/*.png' | sort)
if [ -n "$unexpected" ]; then
    fail "docs/ holds files that are not on the list: $(echo "$unexpected" | tr '\n' ' ')"
fi

# The page itself: every tag, attribute and URL is on an allowlist, the policy is exactly the expected one.
if ! command -v python3 >/dev/null 2>&1; then
    fail "python3 is needed to check the HTML of the site"
else
    assert_exit 0 python3 -I "$scripts_dir/tests/site-html-check.py" "$docs_dir"
fi

index="$docs_dir/index.html"
assert_file_contains "$index" '<html lang="en">'

# The page must not promise "no network" while the opt-in update check exists (issue #133).
assert_no_match "$index" 'no network connection|never connects' "a claim of no network connections"
assert_no_match "$index" 'is planned|will be added' "a promise of a feature that exists"
assert_file_contains "$index" 'optional update check, off by default'
# The README says the same (privacy section), and its old wording must not come back.
readme="$scripts_dir/../README.md"
assert_no_match "$readme" 'makes no network connections in this version|is planned \(#133\)' "the old privacy wording"
assert_file_contains "$readme" 'The only exception is the optional update check'
assert_file_contains "$readme" 'api.github.com'
# The address named in the texts is the one the app asks. It lives in GestoCore, shared by macOS and Linux
# (issue #207); the macOS transport takes it from there.
endpoints="$scripts_dir/../GestoCore/Sources/GestoCore/GitHubUpdateEndpoints.swift"
assert_file_contains "$endpoints" 'apiHost = "api.github.com"'
assert_file_contains "$endpoints" '"https://\(apiHost)/repos/'
assert_file_contains "$scripts_dir/../GestoMac/Sources/GestoMac/GitHubReleaseFeedTransport.swift" 'GitHubUpdateEndpoints.latestReleaseURL'
assert_file_contains "$docs_dir/site.js" 'prefers-reduced-motion'

# The script and the style sheet agree on the ids and classes they share.
css="$docs_dir/style.css"
assert_file_contains "$css" '#try-canvas'
assert_file_contains "$css" 'touch-action: none'
assert_file_contains "$css" '.gesture-grid li.matched'
assert_file_contains "$css" '.try-hint.is-ready.is-hidden'
assert_file_contains "$css" '.try-hint.is-ready'
assert_file_contains "$css" '.visually-hidden'
for name in is-hidden is-ready matched; do
    assert_file_contains "$docs_dir/site.js" "$name"
done

# Reduced motion switches off every animation and transition of the style sheet.
reduced=$(awk '/@media \(prefers-reduced-motion: reduce\)/{found=1} found{print}' "$css")
for needle in '.hero::before' '.hero::after' '.gesture-svg .stroke {' '.gesture-svg .head {' 'animation: none' 'transition: none' 'scroll-behavior: auto'; do
    if ! printf '%s\n' "$reduced" | grep -F -q -- "$needle"; then
        fail "the reduced-motion rules of style.css lack '$needle'"
    fi
done

finish
