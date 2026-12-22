#!/bin/bash
# Builds and tests GestoCore and GestoLinux inside a Linux container (issue #166).
# Usage: scripts/ci/test-linux.sh [core|linux|gnome|all]   (default: all)
# "linux" covers GestoLinux and its desktop package GestoLinux/Desktop (GTK, Linux only).
# "gnome" runs the tests of the GNOME Shell extension with gjs. They have no GNOME Shell; the test with one is
# GestoLinux/GnomeExtension/tests/headless/run.sh on a Linux desktop.
# Memory and CPU are capped because the development Mac has 16 GB RAM.
# The default image gesto-linux-dev:6.0-gjs (swift:6.0-jammy plus GTK 4, xcb and gjs, scripts/ci/linux.Dockerfile)
# is built on first use. GESTO_LINUX_IMAGE selects another image and skips that build.
# A changed Dockerfile needs a new image name: an existing image is never rebuilt.
set -euo pipefail

target="${1:-all}"
extension_tests=""
case "$target" in
    core) packages="GestoCore" ;;
    linux) packages="GestoLinux GestoLinux/Desktop" ;;
    gnome) packages=""; extension_tests=1 ;;
    all) packages="GestoCore GestoLinux GestoLinux/Desktop"; extension_tests=1 ;;
    *) echo "usage: $0 [core|linux|gnome|all]" >&2; exit 64 ;;
esac

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
default_image="gesto-linux-dev:6.0-gjs"
image="${GESTO_LINUX_IMAGE:-$default_image}"
# The name goes to `docker run`; reject anything that could be read as an option.
if [[ ! "$image" =~ ^[A-Za-z0-9][A-Za-z0-9._/:@-]*$ ]]; then
    echo "invalid image name: $image" >&2
    exit 64
fi

if [[ -z "${GESTO_LINUX_IMAGE:-}" ]] && ! docker image inspect "$default_image" >/dev/null 2>&1; then
    echo "== building $default_image"
    docker build -t "$default_image" -f "$repo_root/scripts/ci/linux.Dockerfile" "$repo_root/scripts/ci"
fi

docker run --rm --memory 4g --memory-swap 4g --cpus 2 \
    -v "$repo_root":/src:ro -v gesto-linux-build:/build -w /src \
    -e PACKAGES="$packages" -e EXTENSION_TESTS="$extension_tests" "$image" bash -c '
        set -euo pipefail
        if [[ -n "$EXTENSION_TESTS" ]]; then
            echo "== GNOME Shell extension: test"
            gjs -m GestoLinux/GnomeExtension/tests/run-all.js
        fi
        for package in $PACKAGES; do
            scratch="/build/$package"
            echo "== $package: build"
            swift build --package-path "$package" --scratch-path "$scratch" -j 2 -Xswiftc -warnings-as-errors
            if [ -d "$package/Tests" ]; then
                echo "== $package: test"
                swift test --package-path "$package" --scratch-path "$scratch" -j 2 -Xswiftc -warnings-as-errors
            fi
            if [ "$package" = "GestoLinux" ]; then
                echo "== $package: daemon smoke test"
                scripts/ci/smoke-daemon.sh "$scratch/debug/gesto"
                bash scripts/ci/smoke-testbed.sh "$scratch/debug/gesto-testbed" "$package/Resources"
            fi
        done
        if [[ "$PACKAGES" == *"GestoLinux"* ]]; then
            echo "== Linux packaging script tests"
            bash scripts/tests/test-build-linux.sh
            bash scripts/tests/test-make-deb.sh
            bash scripts/tests/test-install-user.sh
            bash scripts/tests/test-install-local.sh
            bash scripts/tests/test-make-linux-archive.sh
            bash scripts/tests/test-sign-linux.sh
        fi
    '
