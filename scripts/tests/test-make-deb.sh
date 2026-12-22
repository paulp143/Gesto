#!/bin/bash
# Tests for scripts/release/make-deb.sh and Linux checksum fallback (issue #173).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

make_deb="$scripts_dir/release/make-deb.sh"
checksum="$scripts_dir/release/checksum.sh"
# shellcheck source=../release/gnome-extension-files.sh
source "$scripts_dir/release/gnome-extension-files.sh"

# The menu entry of the .deb is a heredoc in make-deb.sh. Compare its text on every host (issue #252), not only where
# dpkg-deb exists, with the text install-local.sh prints for the same path.
deb_entry_text="$TEST_TMP/make-deb-gesto.desktop"
sed -n '/gesto\.desktop" <<.EOF./,/^EOF$/p' "$make_deb" | sed '1d;$d' > "$deb_entry_text"
if [ ! -s "$deb_entry_text" ] || ! cmp -s "$deb_entry_text" <(bash "$scripts_dir/../GestoLinux/scripts/install-local.sh" --print-daemon-launcher /usr/bin/gesto); then
    echo "FAIL: the gesto.desktop heredoc in make-deb.sh differs from the install script's entry"
    failures=$((failures + 1))
else
    echo "ok: the .deb menu entry matches the install script on this host"
fi

# Usage errors.
assert_exit 2 "$make_deb"
assert_exit 2 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0 --output "$TEST_TMP/out"
assert_exit 2 "$make_deb" --stage "$TEST_TMP/missing" --version 01.0.0 --output "$TEST_TMP/out"
assert_exit 2 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0.0 --output "$TEST_TMP/out" --arch arm64
assert_exit 2 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0.0 --output "$TEST_TMP/out" --epoch abc

# Missing stage files fail cleanly with exit 1 on Linux (and non-Linux fails cleanly with exit 1).
assert_exit 1 "$make_deb" --stage "$TEST_TMP/missing" --version 1.0.0 --output "$TEST_TMP/out"

# checksum.sh works on a plain file and supports the sha256sum fallback as well as missing-tool errors.
sample="$TEST_TMP/gesto_9.9.9_amd64.deb"
printf 'deb-content' > "$sample"
assert_exit 0 "$checksum" "$sample"
assert_file_contains "$sample.sha256" "  gesto_9.9.9_amd64.deb"

only_sha256sum="$TEST_TMP/only-sha256sum"
mkdir -p "$only_sha256sum"
for util in dirname basename cat; do
    ln -s "$(command -v "$util")" "$only_sha256sum/$util"
done
cat > "$only_sha256sum/sha256sum" <<'EOF'
#!/bin/sh
[ "$1" = "--" ] && shift
printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  %s\n' "$1"
EOF
chmod +x "$only_sha256sum/sha256sum"

rm -f "$sample.sha256"
assert_exit 0 env PATH="$only_sha256sum" /bin/bash "$checksum" "$sample"
assert_file_contains "$sample.sha256" "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  gesto_9.9.9_amd64.deb"

no_hash_tools="$TEST_TMP/no-hash"
mkdir -p "$no_hash_tools"
for util in dirname basename cat; do
    ln -s "$(command -v "$util")" "$no_hash_tools/$util"
done
assert_exit 1 env PATH="$no_hash_tools" /bin/bash "$checksum" "$sample"

# Full reproducible .deb build and payload inspection on Linux when dpkg-deb is available.
if [ "$(uname -s)" = "Linux" ] && command -v dpkg-deb >/dev/null 2>&1; then
    stage="$TEST_TMP/stage"
    mkdir -p "$stage/bin" "$stage/share/gesto/profiles"
    for bin in gesto gesto-agent gesto-settings gesto-update; do
        printf '#!/bin/sh\nexit 0\n' > "$stage/bin/$bin"
        chmod 0755 "$stage/bin/$bin"
    done
    printf '{"app":"firefox"}\n' > "$stage/share/gesto/profiles/firefox.json"
    printf '#!/bin/sh\nexit 0\n' > "$stage/share/gesto/setup-permissions.sh"
    chmod 0755 "$stage/share/gesto/setup-permissions.sh"
    printf '# Neuerungen in Gesto\n\n## 9.9.9\n' > "$stage/share/gesto/ReleaseNotes.md"
    printf "# What's New in Gesto\n\n## 9.9.9\n" > "$stage/share/gesto/ReleaseNotes.en.md"
    # The GNOME Shell extension, plus what must not get into the package.
    extension="$stage/share/gesto/gnome-extension"
    mkdir -p "$extension/lib/logic" "$extension/tests"
    for file in "${gnome_extension_files[@]}" tests/wire.test.js; do
        echo "// $file" > "$extension/$file"
    done
    printf '#!/bin/sh\n' > "$stage/bin/gesto-testbed"
    chmod 0755 "$stage/bin/gesto-testbed"

    out1="$TEST_TMP/dist1"
    out2="$TEST_TMP/dist2"
    assert_exit 0 "$make_deb" --stage "$stage" --version 9.9.9 --output "$out1" --epoch 1700000000
    sleep 1
    assert_exit 0 "$make_deb" --stage "$stage" --version 9.9.9 --output "$out2" --epoch 1700000000

    # A stage that lacks one of the two release notes files is refused (issues #243, #266).
    for notes in ReleaseNotes.md ReleaseNotes.en.md; do
        incomplete="$TEST_TMP/stage-without-${notes//./_}"
        cp -R "$stage" "$incomplete"
        rm "$incomplete/share/gesto/$notes"
        assert_exit 1 "$make_deb" --stage "$incomplete" --version 9.9.9 --output "$TEST_TMP/dist-without-${notes//./_}" --epoch 1700000000
        assert_output_contains "$notes"
    done

    # A stage without a file of the extension is refused.
    incomplete="$TEST_TMP/stage-without-extension"
    cp -R "$stage" "$incomplete"
    rm "$incomplete/share/gesto/gnome-extension/lib/logic/wire.js"
    assert_exit 1 "$make_deb" --stage "$incomplete" --version 9.9.9 --output "$TEST_TMP/dist-without-extension" --epoch 1700000000
    assert_output_contains "gnome-extension/lib/logic/wire.js"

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
        pkg_ver=$(dpkg-deb -f "$deb1" Version)
        pkg_arch=$(dpkg-deb -f "$deb1" Architecture)
        pkg_deps=$(dpkg-deb -f "$deb1" Depends)
        if [ "$pkg_name" != "gesto" ] || [ "$pkg_ver" != "9.9.9" ] || [ "$pkg_arch" != "amd64" ]; then
            echo "FAIL: unexpected control metadata ($pkg_name / $pkg_ver / $pkg_arch)"
            failures=$((failures + 1))
        fi
        for dep in libc6 libgtk-4-1 libxcb1 libxcb-xinput0 libx11-6 libxext6 libcairo2 libcurl4; do
            if [[ "$pkg_deps" != *"$dep"* ]]; then
                echo "FAIL: Depends missing $dep ($pkg_deps)"
                failures=$((failures + 1))
            fi
        done

        # The extension is only shipped, never required: no new dependency.
        expected_depends="libc6 (>= 2.35), libgtk-4-1 (>= 4.6), libxcb1, libxcb-xinput0, libx11-6, libxext6, libcairo2, libcurl4"
        if [ "$pkg_deps" != "$expected_depends" ]; then
            echo "FAIL: Depends changed ($pkg_deps)"
            failures=$((failures + 1))
        fi
        contents="$TEST_TMP/deb-extension.txt"
        dpkg-deb -c "$deb1" > "$contents"
        for file in "${gnome_extension_files[@]}"; do
            if ! grep -q -- "^-rw-r--r-- .* \./usr/share/gesto/gnome-extension/$file\$" "$contents"; then
                echo "FAIL: the .deb does not hold gnome-extension/$file with mode 0644"
                failures=$((failures + 1))
            fi
        done
        assert_file_lacks "$contents" "gnome-extension/tests"
        assert_file_lacks "$contents" "gesto-testbed"

        # The release notes ship in the package (issue #243).
        for notes in ReleaseNotes.md ReleaseNotes.en.md; do
            if ! dpkg-deb -c "$deb1" | grep -q "./usr/share/gesto/${notes//./\\.}\$"; then
                echo "FAIL: the .deb does not contain usr/share/gesto/$notes"
                failures=$((failures + 1))
            fi
        done

        # Control archive must contain only ./ and ./control (no root maintainer scripts).
        ctrl_entries=$(dpkg-deb --ctrl-tarfile "$deb1" | tar -tf - | sort | tr '\n' ' ')
        if [ "$ctrl_entries" != "./ ./control " ]; then
            echo "FAIL: unexpected control archive entries: $ctrl_entries"
            failures=$((failures + 1))
        fi

        # Payload must be root/root, have no group/world-writable bits, and include version + desktop entry.
        listing="$TEST_TMP/deb-contents.txt"
        dpkg-deb -c "$deb1" > "$listing"
        assert_file_contains "$listing" "./usr/bin/gesto"
        assert_file_contains "$listing" "./usr/bin/gesto-update"
        assert_file_contains "$listing" "./usr/share/gesto/version"
        assert_file_contains "$listing" "./usr/share/applications/gesto-settings.desktop"
        # The menu entry "Gesto" (issue #252) must have the text that install-local.sh prints for /usr/bin/gesto.
        assert_file_contains "$listing" "./usr/share/applications/gesto.desktop"
        daemon_entry="$TEST_TMP/deb-gesto.desktop"
        dpkg-deb --fsys-tarfile "$deb1" | tar -xOf - ./usr/share/applications/gesto.desktop > "$daemon_entry"
        if ! cmp -s "$daemon_entry" <(bash "$scripts_dir/../GestoLinux/scripts/install-local.sh" --print-daemon-launcher /usr/bin/gesto); then
            echo "FAIL: gesto.desktop in the .deb differs from the install script's entry"
            failures=$((failures + 1))
        fi
        if awk '{print $2}' "$listing" | grep -v -qx 'root/root'; then
            echo "FAIL: non-root ownership found in .deb payload"
            failures=$((failures + 1))
        fi
        if awk '{print $1}' "$listing" | grep -Eq '^.{5}w|^.{8}w'; then
            echo "FAIL: group- or world-writable file found in .deb payload"
            failures=$((failures + 1))
        fi
    fi
fi

finish
