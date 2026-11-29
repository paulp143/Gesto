#!/bin/bash
# Tests for scripts/release/make-deb.sh and Linux checksum fallback (issue #173).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

make_deb="$scripts_dir/release/make-deb.sh"
checksum="$scripts_dir/release/checksum.sh"

# Usage errors.
assert_exit 2 "$make_deb"
assert_exit 2 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0 --output "$TEST_TMP/out"
assert_exit 2 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0.0 --output "$TEST_TMP/out" --arch arm64
assert_exit 2 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0.0 --output "$TEST_TMP/out" --epoch abc

# Missing stage files fail cleanly with exit 1 when dpkg-deb is present (or exit 1 when dpkg-deb is absent).
assert_exit 1 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0.0 --output "$TEST_TMP/out"

# checksum.sh works on a plain file.
sample="$TEST_TMP/gesto_9.9.9_amd64.deb"
printf 'deb-content' > "$sample"
assert_exit 0 "$checksum" "$sample"
assert_file_contains "$sample.sha256" "  gesto_9.9.9_amd64.deb"

# Full reproducible .deb build test when dpkg-deb is available (Linux / container).
if command -v dpkg-deb >/dev/null 2>&1; then
    stage="$TEST_TMP/stage"
    mkdir -p "$stage/bin" "$stage/share/gesto/profiles"
    for bin in gesto gesto-agent gesto-settings; do
        printf '#!/bin/sh\nexit 0\n' > "$stage/bin/$bin"
        chmod 0755 "$stage/bin/$bin"
    done
    printf '{"app":"firefox"}\n' > "$stage/share/gesto/profiles/firefox.json"
    printf '#!/bin/sh\nexit 0\n' > "$stage/share/gesto/setup-permissions.sh"
    chmod 0755 "$stage/share/gesto/setup-permissions.sh"

    out1="$TEST_TMP/dist1"
    out2="$TEST_TMP/dist2"
    assert_exit 0 "$make_deb" --stage "$stage" --version 9.9.9 --output "$out1" --epoch 1700000000
    sleep 1
    assert_exit 0 "$make_deb" --stage "$stage" --version 9.9.9 --output "$out2" --epoch 1700000000

    deb1="$out1/gesto_9.9.9_amd64.deb"
    deb2="$out2/gesto_9.9.9_amd64.deb"
    if [ ! -f "$deb1" ] || [ ! -f "$deb2" ]; then
        echo "FAIL: .deb package was not created"
        failures=$((failures + 1))
    else
        sum1=$(sha256sum "$deb1" | awk '{print $1}')
        sum2=$(sha256sum "$deb2" | awk '{print $1}')
        if [ "$sum1" != "$sum2" ]; then
            echo "FAIL: .deb build is not reproducible ($sum1 != $sum2)"
            failures=$((failures + 1))
        else
            echo "ok: reproducible .deb ($sum1)"
        fi

        pkg_name=$(dpkg-deb -f "$deb1" Package)
        pkg_arch=$(dpkg-deb -f "$deb1" Architecture)
        pkg_deps=$(dpkg-deb -f "$deb1" Depends)
        if [ "$pkg_name" != "gesto" ] || [ "$pkg_arch" != "amd64" ]; then
            echo "FAIL: unexpected control metadata ($pkg_name / $pkg_arch)"
            failures=$((failures + 1))
        fi
        for dep in libc6 libgtk-4-1 libxcb1 libx11-6; do
            if [[ "$pkg_deps" != *"$dep"* ]]; then
                echo "FAIL: Depends missing $dep ($pkg_deps)"
                failures=$((failures + 1))
            fi
        done
    fi
fi

finish
