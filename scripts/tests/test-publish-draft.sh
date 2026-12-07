#!/bin/bash
# Tests for scripts/release/publish-draft.sh (issues #130, #173). No network and no real release: a
# fake gh stands in front of the real one, logs what it is asked to do and fails loudly for anything else.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

publish="$scripts_dir/release/publish-draft.sh"
checksum="$scripts_dir/release/checksum.sh"

mkdir -p "$TEST_TMP/fakebin"
cat > "$TEST_TMP/fakebin/gh" <<'EOF'
#!/bin/bash
# Fake gh: logs its arguments, answers `release list` from FAKE_GH_LIST (or fails when
# FAKE_GH_LIST_FAIL is set) and accepts `release create`, keeping a copy of its notes file.
printf '%s\n' "$*" >> "$FAKE_GH_LOG"
case "$1 $2" in
    "release list")
        [ -z "${FAKE_GH_LIST_FAIL:-}" ] || exit 1
        printf '%s' "${FAKE_GH_LIST:-}"
        ;;
    "release create")
        while [ $# -gt 0 ]; do
            if [ "$1" = "--notes-file" ]; then cp "$2" "$FAKE_GH_NOTES"; fi
            shift
        done
        ;;
    *)
        echo "fake gh: unexpected call: $*" >&2
        exit 99
        ;;
esac
EOF
chmod +x "$TEST_TMP/fakebin/gh"
export PATH="$TEST_TMP/fakebin:$PATH"
export FAKE_GH_LOG="$TEST_TMP/gh.log"
export FAKE_GH_NOTES="$TEST_TMP/gh-notes.md"
export GH_REPO="owner/name"

dist="$TEST_TMP/dist"
mkdir -p "$dist"

# An invalid tag is a usage error; so are missing options.
assert_exit 2 "$publish" --tag 1.0.0 --dir "$dist"
assert_exit 2 "$publish" --tag v1.0 --dir "$dist"
assert_exit 2 "$publish" --tag v01.0.0 --dir "$dist"
assert_exit 2 "$publish" --tag v1.0.0
assert_exit 2 "$publish" --dir "$dist"

# The image and its checksum are missing.
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "Gesto-1.0.0.dmg"

# The checksum does not match the image.
printf 'image' > "$dist/Gesto-1.0.0.dmg"
printf '%s  %s\n' "0000000000000000000000000000000000000000000000000000000000000000" "Gesto-1.0.0.dmg" \
    > "$dist/Gesto-1.0.0.dmg.sha256"
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist"

# The disk image is fine, but the update archive (Gesto-X.Y.Z.zip) is missing.
"$checksum" "$dist/Gesto-1.0.0.dmg" >/dev/null
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "Gesto-1.0.0.zip"

# The checksum of the update archive does not match.
printf 'archive' > "$dist/Gesto-1.0.0.zip"
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "Gesto-1.0.0.zip.sha256"
printf '%s  %s\n' "0000000000000000000000000000000000000000000000000000000000000000" "Gesto-1.0.0.zip" \
    > "$dist/Gesto-1.0.0.zip.sha256"
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "does not match"

# Correct files, but no repository to publish to (also when it is set but empty).
"$checksum" "$dist/Gesto-1.0.0.zip" >/dev/null
assert_exit 3 env -u GH_REPO "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "GH_REPO"
assert_exit 3 env GH_REPO= "$publish" --tag v1.0.0 --dir "$dist"

# --require-deb fails when the Linux .deb is absent, before calling gh.
assert_exit 1 "$publish" --tag v1.0.0 --dir "$dist" --require-deb
assert_output_contains "gesto_1.0.0_amd64.deb"

# None of the cases above may have reached gh.
if [ -e "$FAKE_GH_LOG" ]; then
    echo "FAIL: publish-draft.sh called gh before its checks passed:"
    sed 's/^/    /' "$FAKE_GH_LOG"
    failures=$((failures + 1))
fi

# The tag already has a release (draft or published): nothing is created.
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0\nv1.0.0' "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "exists"
assert_file_contains "$FAKE_GH_LOG" "release list"
assert_file_lacks "$FAKE_GH_LOG" "release create"

# A failing listing is not "no release".
assert_exit 1 env FAKE_GH_LIST_FAIL=1 "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "cannot list"
assert_file_lacks "$FAKE_GH_LOG" "release create"

# Tags are compared exactly: a longer tag with the same prefix is another release.
assert_exit 0 env FAKE_GH_LIST=$'v1.0.0-rc1\nv1.0.01' "$publish" --tag v1.0.0 --dir "$dist"
assert_file_contains "$FAKE_GH_LOG" "release create v1.0.0"

# The release is created as a draft, for the existing tag, with both files and notes that carry the
# checksum. Without --draft the release would be published immediately.
: > "$FAKE_GH_LOG"
assert_exit 0 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist"
assert_file_contains "$FAKE_GH_LOG" "release create v1.0.0"
assert_file_contains "$FAKE_GH_LOG" "--draft"
assert_file_contains "$FAKE_GH_LOG" "--verify-tag"
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.dmg "
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.dmg.sha256"
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.zip "
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.zip.sha256"
assert_file_contains "$FAKE_GH_LOG" "--title Gesto 1.0.0"
hash=$(cut -d' ' -f1 "$dist/Gesto-1.0.0.dmg.sha256")
assert_file_contains "$FAKE_GH_NOTES" "$hash"
zip_hash=$(cut -d' ' -f1 "$dist/Gesto-1.0.0.zip.sha256")
assert_file_contains "$FAKE_GH_NOTES" "$zip_hash"
assert_file_contains "$FAKE_GH_NOTES" "in-app update"
assert_file_contains "$FAKE_GH_NOTES" "not notarized"
assert_file_contains "$FAKE_GH_NOTES" "https://github.com/owner/name#first-launch"

# Linux .deb: missing checksum, tampered checksum, and multi-line checksum injection must fail without calling gh.
: > "$FAKE_GH_LOG"
printf 'deb-bytes' > "$dist/gesto_1.0.0_amd64.deb"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist"
assert_output_contains "gesto_1.0.0_amd64.deb.sha256"

printf '%s  %s\n' "0000000000000000000000000000000000000000000000000000000000000000" "gesto_1.0.0_amd64.deb" \
    > "$dist/gesto_1.0.0_amd64.deb.sha256"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist"

"$checksum" "$dist/gesto_1.0.0_amd64.deb" >/dev/null
printf 'injected markdown line\n' >> "$dist/gesto_1.0.0_amd64.deb.sha256"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist"
assert_file_lacks "$FAKE_GH_LOG" "release create"

# Valid .deb + .deb.sha256 with --require-deb succeeds and includes all 6 assets and Linux release notes.
"$checksum" "$dist/gesto_1.0.0_amd64.deb" >/dev/null
assert_exit 0 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.dmg"
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.dmg.sha256"
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.zip"
assert_file_contains "$FAKE_GH_LOG" "$dist/Gesto-1.0.0.zip.sha256"
assert_file_contains "$FAKE_GH_LOG" "$dist/gesto_1.0.0_amd64.deb"
assert_file_contains "$FAKE_GH_LOG" "$dist/gesto_1.0.0_amd64.deb.sha256"
deb_hash=$(cut -d' ' -f1 "$dist/gesto_1.0.0_amd64.deb.sha256")
assert_file_contains "$FAKE_GH_NOTES" "$deb_hash"
assert_file_contains "$FAKE_GH_NOTES" "Linux X11, amd64"

# Linux update archive (issue #209). Without --require-linux-update it is never uploaded, even if it is in the folder.
archive_name="gesto-1.0.0-linux-amd64.tar.gz"
printf 'tar-bytes' > "$dist/$archive_name"
"$checksum" "$dist/$archive_name" >/dev/null
printf 'signature-bytes' > "$dist/$archive_name.sig"
: > "$FAKE_GH_LOG"
assert_exit 0 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb
assert_file_lacks "$FAKE_GH_LOG" "tar.gz"
assert_file_lacks "$FAKE_GH_NOTES" "in-app update, signed"

# With the flag all three files go up together, and the notes carry the checksum.
: > "$FAKE_GH_LOG"
assert_exit 0 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb --require-linux-update
assert_file_contains "$FAKE_GH_LOG" "$dist/$archive_name "
assert_file_contains "$FAKE_GH_LOG" "$dist/$archive_name.sha256"
assert_file_contains "$FAKE_GH_LOG" "$dist/$archive_name.sig"
archive_hash=$(cut -d' ' -f1 "$dist/$archive_name.sha256")
assert_file_contains "$FAKE_GH_NOTES" "$archive_hash"
assert_file_contains "$FAKE_GH_NOTES" "in-app update, signed"

# The flag with a missing signature, an empty one, a missing archive or a wrong checksum fails before gh is called.
: > "$FAKE_GH_LOG"
mv "$dist/$archive_name.sig" "$TEST_TMP/saved.sig"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb --require-linux-update
assert_output_contains "$archive_name.sig"
: > "$dist/$archive_name.sig"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb --require-linux-update
assert_output_contains "empty"
cp "$TEST_TMP/saved.sig" "$dist/$archive_name.sig"
printf '%s  %s\n' "0000000000000000000000000000000000000000000000000000000000000000" "$archive_name" > "$dist/$archive_name.sha256"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb --require-linux-update
assert_output_contains "does not match"
"$checksum" "$dist/$archive_name" >/dev/null
mv "$dist/$archive_name" "$TEST_TMP/saved.tar.gz"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb --require-linux-update
assert_output_contains "$archive_name"
mv "$TEST_TMP/saved.tar.gz" "$dist/$archive_name"
assert_file_lacks "$FAKE_GH_LOG" "release create"

# A Linux archive of another version in the folder is rejected, with and without the flag.
printf 'old' > "$dist/gesto-0.9.0-linux-amd64.tar.gz"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb
assert_output_contains "unexpected Linux update file"
assert_exit 1 env FAKE_GH_LIST=$'v0.9.0' "$publish" --tag v1.0.0 --dir "$dist" --require-deb --require-linux-update
rm "$dist/gesto-0.9.0-linux-amd64.tar.gz"
assert_file_lacks "$FAKE_GH_LOG" "release create"

finish
