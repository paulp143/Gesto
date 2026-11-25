#!/bin/bash
# The site guards (test-site.sh and site-html-check.py) must be able to fail: each case below breaks a copy
# of docs/ in one way and expects test-site.sh to reject it. The unchanged copy must pass.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

docs_dir="$scripts_dir/../docs"
guard="$scripts_dir/tests/test-site.sh"

# edit <file> <old> <new>: replaces the first occurrence of a literal text, and fails if it is not found.
edit() {
    python3 -I - "$1" "$2" "$3" <<'PY'
import sys
path, old, new = sys.argv[1:4]
text = open(path, encoding="utf-8").read()
if old not in text:
    sys.exit("text to replace not found: " + old)
open(path, "w", encoding="utf-8").write(text.replace(old, new, 1))
PY
}

# append <file> <text>
append() {
    printf '%s\n' "$2" >>"$1"
}

# fresh_copy: a new copy of docs/ in $copy.
copy="$TEST_TMP/docs"
fresh_copy() {
    rm -rf "$copy"
    cp -R "$docs_dir" "$copy"
}

# expect_rejected <description> <expected message>: runs the guard on $copy; it must exit 1 and say why.
expect_rejected() {
    local actual=0
    SITE_DOCS_DIR="$copy" bash "$guard" >"$TEST_TMP/out" 2>&1 || actual=$?
    if [ "$actual" -ne 1 ]; then
        echo "FAIL: the guard accepted: $1 (exit $actual)"
        sed 's/^/    /' "$TEST_TMP/out"
        failures=$((failures + 1))
    elif ! grep -F -q -- "$2" "$TEST_TMP/out"; then
        echo "FAIL: the guard rejected '$1' for another reason than '$2'"
        sed 's/^/    /' "$TEST_TMP/out"
        failures=$((failures + 1))
    else
        echo "ok: rejected $1"
    fi
}

fresh_copy
SITE_DOCS_DIR="$copy" assert_exit 0 bash "$guard"

html="$copy/index.html"
js="$copy/site.js"

fresh_copy; edit "$html" '</main>' '<iframe src="x"></iframe></main>'
expect_rejected "an iframe" 'iframe'

fresh_copy; edit "$html" '</main>' '<form action="x"></form></main>'
expect_rejected "a form" 'form'

fresh_copy; edit "$html" '<script src="site.js" defer></script>' '<script src="https://evil.example/x.js"></script>'
expect_rejected "an external script" 'the only <script> allowed'

fresh_copy; edit "$html" '<script src="site.js" defer></script>' '<script src="site.js" defer></script><script>1</script>'
expect_rejected "an inline script" 'script'

fresh_copy; edit "$html" "default-src 'none'" "default-src *"
expect_rejected "a changed content security policy" 'olicy'

fresh_copy; edit "$html" '<a href="#gestures">' '<a href="#gestures" onclick="x()">'
expect_rejected "an event handler" 'onclick'

fresh_copy; edit "$html" '</main>' '<a href="javascript:alert(1)">x</a></main>'
expect_rejected "a javascript: link" 'javascript:'

fresh_copy; edit "$html" '</main>' '<a href="//evil.example/">x</a></main>'
expect_rejected "a protocol-relative link" 'link not allowed'

fresh_copy; edit "$html" '</main>' '<a href="https://github.com/paulp143-evil/x">x</a></main>'
expect_rejected "a link to a similar GitHub account" 'link not allowed'

fresh_copy; edit "$html" '</main>' '<img src="//evil.example/p.png" alt="">'"</main>"
expect_rejected "an external image" 'image source'

fresh_copy; edit "$html" '<p id="try-status" class="visually-hidden" aria-live="polite">' '<p id="try-status" class="visually-hidden">'
expect_rejected "a status line that is not a live region" 'live region'

fresh_copy; edit "$html" ' id="try-status"' ''
expect_rejected "a page without #try-status" 'try-status'

fresh_copy; append "$js" "fetch('https://evil.example/');"
expect_rejected "a network call in site.js" 'network API'

fresh_copy; append "$js" "document.body.innerHTML = 'x';"
expect_rejected "HTML injection in site.js" 'HTML injection'

fresh_copy; append "$js" "localStorage.setItem('a', 'b');"
expect_rejected "storage in site.js" 'storage API'

fresh_copy; append "$copy/style.css" '@import url("https://evil.example/x.css");'
expect_rejected "an @import in the style sheet" '@import'

fresh_copy; printf '<svg xmlns="http://www.w3.org/2000/svg"><script>1</script></svg>' >"$copy/images/x.svg"
expect_rejected "an SVG file in docs/" 'not on the list'

fresh_copy; cp "$html" "$copy/other.html"
expect_rejected "a second HTML page in docs/" 'not on the list'

fresh_copy; edit "$html" 'The only network access is an optional update check, off by default. When' 'It makes no network connections in this version. When'
expect_rejected "a privacy text that denies the update check" 'no network connections'

fresh_copy; edit "$html" 'optional update check, off by default' 'update check that is planned for later'
expect_rejected "a privacy text that promises the update check" 'a promise of a feature'

fresh_copy; edit "$html" 'It collects no data. The only network access is an optional update check, off by default.' 'It collects no data.'
edit "$html" 'The only network access is an optional update check, off by default. When' 'When'
expect_rejected "a page that no longer names the update check" 'optional update check, off by default'

fresh_copy; edit "$html" 'The only network access is an optional update check, off by default. When' 'It makes No Network Connection at all. When'
expect_rejected "a differently worded denial of any network access" 'no network connections'

finish
