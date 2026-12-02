#!/bin/bash
# Checks the order of steps in the release workflow that only a real tag push would otherwise reveal.
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

workflow="$scripts_dir/../.github/workflows/release.yml"

# The build-linux job, from its key to the next job key.
linux_job() { awk '/^  build-linux:$/ { on = 1; print; next } on && /^  [a-z][a-z-]*:$/ { exit } on' "$workflow"; }

# The macOS build job, from its key to the next job key.
build_job() { awk '/^  build:$/ { on = 1; print; next } on && /^  [a-z][a-z-]*:$/ { exit } on' "$workflow"; }

# build_line_of <fixed text>: first line number of the text in the build job, empty if missing.
build_line_of() { build_job | grep -n -F -m1 -- "$1" | cut -d: -f1; }

# line_of <fixed text>: first line number of the text in the build-linux job, empty if missing.
line_of() { linux_job | grep -n -F -m1 -- "$1" | cut -d: -f1; }

check() {
    local description=$1
    shift
    if "$@"; then
        echo "ok: $description"
    else
        echo "FAIL: $description"
        failures=$((failures + 1))
    fi
}

# The container runs as root on a checkout owned by the runner user. git refuses such a repository
# ("dubious ownership") until it is marked safe, so this must happen before version.sh, the first step
# that calls git (release run of v0.0.3, 2026-12-01).
trusted_before_git() {
    local trust version
    trust=$(line_of "safe.directory \"\$GITHUB_WORKSPACE\"")
    version=$(line_of 'scripts/release/version.sh')
    [ -n "$trust" ] && [ -n "$version" ] && [ "$trust" -lt "$version" ]
}

# apt mirrors drop connections now and then; retries keep one dropped download from failing the release.
# Every apt-get call in the job has them, and there is at least one.
apt_retries() {
    local calls
    calls=$(linux_job | grep -o -E 'apt-get( -o [^ ]+)? (update|install)')
    [ -n "$calls" ] && ! echo "$calls" | grep -q -v -F 'Acquire::Retries'
}

# The update archive (issue #191) is made from the verified app, verified itself, and only then uploaded.
zip_after_signature_check() {
    local verify_app make verify_zip upload
    verify_app=$(build_line_of 'scripts/release/verify-signature.sh')
    make=$(build_line_of 'scripts/release/make-zip.sh')
    verify_zip=$(build_line_of 'scripts/release/verify-zip.sh')
    upload=$(build_line_of 'actions/upload-artifact')
    [ -n "$verify_app" ] && [ -n "$make" ] && [ -n "$verify_zip" ] && [ -n "$upload" ] \
        && [ "$verify_app" -lt "$make" ] && [ "$make" -lt "$verify_zip" ] && [ "$verify_zip" -lt "$upload" ]
}

# The checksum step covers the archive and the upload carries it with its checksum.
zip_uploaded_with_checksum() {
    build_job | grep -q -F "checksum.sh \"build/release/Gesto-\$VERSION.zip\"" \
        && build_job | grep -q -F 'build/release/Gesto-*.zip' \
        && build_job | grep -q -F 'build/release/Gesto-*.zip.sha256'
}

check "build job found" test -n "$(build_job)"
check "build job makes and verifies the update archive after the signature check" zip_after_signature_check
check "build job writes a checksum for the update archive and uploads both" zip_uploaded_with_checksum
check "build-linux job found" test -n "$(linux_job)"
check "build-linux marks the checkout safe for git before the first git call" trusted_before_git
check "build-linux retries apt downloads" apt_retries

finish
