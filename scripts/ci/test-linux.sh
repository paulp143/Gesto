#!/bin/bash
# Builds and tests GestoCore and GestoLinux inside a Linux container (issue #166).
# Usage: scripts/ci/test-linux.sh [core|linux|all]   (default: all)
# "linux" covers GestoLinux and its desktop package GestoLinux/Desktop (GTK, Linux only).
# Memory and CPU are capped because the development Mac has 16 GB RAM.
# The default image gesto-linux-dev:6.0 (swift:6.0-jammy plus GTK 4 and xcb, scripts/ci/linux.Dockerfile)
# is built on first use. GESTO_LINUX_IMAGE selects another image and skips that build.
set -euo pipefail

target="${1:-all}"
case "$target" in
    core) packages="GestoCore" ;;
    linux) packages="GestoLinux GestoLinux/Desktop" ;;
    all) packages="GestoCore GestoLinux GestoLinux/Desktop" ;;
    *) echo "usage: $0 [core|linux|all]" >&2; exit 64 ;;
esac

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
default_image="gesto-linux-dev:6.0"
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
    -e PACKAGES="$packages" "$image" bash -c '
        set -euo pipefail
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
            fi
        done
        if [[ "$PACKAGES" == *"GestoLinux"* ]]; then
            echo "== Linux packaging script tests"
            bash scripts/tests/test-build-linux.sh
            bash scripts/tests/test-make-deb.sh
            bash scripts/tests/test-install-user.sh
            bash scripts/tests/test-make-linux-archive.sh
            bash scripts/tests/test-sign-linux.sh
        fi
    '
