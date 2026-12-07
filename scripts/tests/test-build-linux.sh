#!/bin/bash
# Tests for scripts/release/build-linux.sh (issue #173).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

build_linux="$scripts_dir/release/build-linux.sh"

# Usage errors.
assert_exit 2 "$build_linux"
assert_exit 2 "$build_linux" --output
assert_exit 2 "$build_linux" --bogus
assert_exit 2 "$build_linux" --output "$TEST_TMP/stage" --version
assert_exit 2 "$build_linux" --output "$TEST_TMP/stage" --version 1.0
assert_exit 2 "$build_linux" --output "$TEST_TMP/stage" --version 01.0.0

# ldd verification rejects any Swift/Foundation/Dispatch runtime library or missing ("not found") library.
bad_ldd="$TEST_TMP/bad_ldd.txt"
cat > "$bad_ldd" <<'EOF'
	linux-vdso.so.1 (0x00007fff12345000)
	libgtk-4.so.1 => /lib/x86_64-linux-gnu/libgtk-4.so.1 (0x00007f0000001000)
	libswiftCore.so => /usr/lib/swift/linux/libswiftCore.so (0x00007f0000002000)
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$bad_ldd\""
assert_output_contains "libswiftCore.so"

foundation_ldd="$TEST_TMP/foundation_ldd.txt"
cat > "$foundation_ldd" <<'EOF'
	libFoundationEssentials.so => /opt/custom/lib/libFoundationEssentials.so (0x00007f0000003000)
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$foundation_ldd\""
assert_output_contains "libFoundationEssentials.so"

missing_ldd="$TEST_TMP/missing_ldd.txt"
cat > "$missing_ldd" <<'EOF'
	libxcb.so.1 => not found
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$missing_ldd\""
assert_output_contains "not found"

good_ldd="$TEST_TMP/good_ldd.txt"
cat > "$good_ldd" <<'EOF'
	linux-vdso.so.1 (0x00007fff12345000)
	libgtk-4.so.1 => /lib/x86_64-linux-gnu/libgtk-4.so.1 (0x00007f0000001000)
	libxcb.so.1 => /lib/x86_64-linux-gnu/libxcb.so.1 (0x00007f0000002000)
	libX11.so.6 => /lib/x86_64-linux-gnu/libX11.so.6 (0x00007f0000003000)
	libc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x00007f0000004000)
EOF
assert_exit 0 bash -c "\"$build_linux\" --check-ldd < \"$good_ldd\""

# Only gesto-update may link libcurl: the check fails on a libcurl line and passes without one.
curl_ldd="$TEST_TMP/curl_ldd.txt"
cat > "$curl_ldd" <<'LDD'
	linux-vdso.so.1 (0x00007fff12345000)
	libcurl.so.4 => /lib/x86_64-linux-gnu/libcurl.so.4 (0x00007f0000005000)
LDD
assert_exit 1 bash -c "\"$build_linux\" --check-no-curl < \"$curl_ldd\""
assert_output_contains "libcurl.so.4"
assert_exit 0 bash -c "\"$build_linux\" --check-no-curl < \"$good_ldd\""
# libcurl is a system library: the Swift runtime check does not object to it.
assert_exit 0 bash -c "\"$build_linux\" --check-ldd < \"$curl_ldd\""

if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 "$build_linux" --output "$TEST_TMP/stage"
    assert_output_contains "Linux"
fi

finish
