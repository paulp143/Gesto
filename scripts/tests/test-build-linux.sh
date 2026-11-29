#!/bin/bash
# Tests for scripts/release/build-linux.sh (issue #173).
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

build_linux="$scripts_dir/release/build-linux.sh"

# Usage errors.
assert_exit 2 "$build_linux"
assert_exit 2 "$build_linux" --output
assert_exit 2 "$build_linux" --bogus

# ldd verification rejects any Swift runtime library from /usr/lib/swift or a toolchain path.
bad_ldd="$TEST_TMP/bad_ldd.txt"
cat > "$bad_ldd" <<'EOF'
	linux-vdso.so.1 (0x00007fff12345000)
	libgtk-4.so.1 => /lib/x86_64-linux-gnu/libgtk-4.so.1 (0x00007f0000001000)
	libswiftCore.so => /usr/lib/swift/linux/libswiftCore.so (0x00007f0000002000)
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$bad_ldd\""
assert_output_contains "libswiftCore.so"

toolchain_ldd="$TEST_TMP/toolchain_ldd.txt"
cat > "$toolchain_ldd" <<'EOF'
	libFoundation.so => /opt/swift-6.0/usr/lib/swift/linux/libFoundation.so (0x00007f0000003000)
EOF
assert_exit 1 bash -c "\"$build_linux\" --check-ldd < \"$toolchain_ldd\""
assert_output_contains "libFoundation.so"

good_ldd="$TEST_TMP/good_ldd.txt"
cat > "$good_ldd" <<'EOF'
	linux-vdso.so.1 (0x00007fff12345000)
	libgtk-4.so.1 => /lib/x86_64-linux-gnu/libgtk-4.so.1 (0x00007f0000001000)
	libxcb.so.1 => /lib/x86_64-linux-gnu/libxcb.so.1 (0x00007f0000002000)
	libX11.so.6 => /lib/x86_64-linux-gnu/libX11.so.6 (0x00007f0000003000)
	libc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x00007f0000004000)
EOF
assert_exit 0 bash -c "\"$build_linux\" --check-ldd < \"$good_ldd\""

if [ "$(uname -s)" != "Linux" ]; then
    assert_exit 1 "$build_linux" --output "$TEST_TMP/stage"
    assert_output_contains "Linux"
fi

finish
