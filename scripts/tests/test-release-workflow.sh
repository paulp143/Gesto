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

# The Linux update archive (issue #209). It is built in every run, signed in its own protected job, and published
# only when the repository holds the update key.
sign_job() { awk '/^  sign-linux:$/ { on = 1; print; next } on && /^  [a-z][a-z-]*:$/ { exit } on' "$workflow"; }
release_job() { awk '/^  release:$/ { on = 1; print; next } on && /^  [a-z][a-z-]*:$/ { exit } on' "$workflow"; }

archive_built_before_upload() {
    local make upload
    make=$(line_of 'scripts/release/make-linux-archive.sh')
    upload=$(line_of 'name: gesto-release-linux-archive')
    [ -n "$make" ] && [ -n "$upload" ] && [ "$make" -lt "$upload" ]
}

# The key flag is only passed when the key file exists, and the job reports whether it did.
archive_requires_key_when_signed() {
    linux_job | grep -q -F 'if [ -f GestoLinux/Resources/update-key.gpg ]; then' \
        && linux_job | grep -q -F 'flags+=(--require-key)' \
        && linux_job | grep -q -F "echo \"signed=\$signed\" >> \"\$GITHUB_OUTPUT\"" \
        && linux_job | grep -q -F "signed: \${{ steps.archive.outputs.signed }}"
}

# Every action in the file is pinned to a commit.
actions_pinned() {
    local unpinned
    unpinned=$(grep -E '^[[:space:]]*-?[[:space:]]*uses:' "$workflow" | grep -v -E 'uses: [^@ ]+@[0-9a-f]{40}( |$)' || true)
    [ -z "$unpinned" ]
}

sign_job_is_protected_and_conditional() {
    sign_job | grep -q -F 'needs: build-linux' \
        && sign_job | grep -q -F "if: needs.build-linux.outputs.signed == 'true'" \
        && sign_job | grep -q -F 'environment: release' \
        && sign_job | grep -q -F 'persist-credentials: false' \
        && sign_job | grep -q -F 'runs-on: ubuntu-latest'
}

sign_job_verifies_after_signing() {
    local sign verify upload
    sign=$(sign_job | grep -n -F -m1 'scripts/release/sign-linux.sh' | cut -d: -f1)
    verify=$(sign_job | grep -n -F -m1 'scripts/release/verify-linux-signature.sh' | cut -d: -f1)
    upload=$(sign_job | grep -n -F -m1 'name: gesto-release-linux-signature' | cut -d: -f1)
    [ -n "$sign" ] && [ -n "$verify" ] && [ -n "$upload" ] && [ "$sign" -lt "$verify" ] && [ "$verify" -lt "$upload" ]
}

# Only the sign job sees the signing secrets.
secrets_only_in_sign_job() {
    ! build_job | grep -q 'LINUX_SIGNING_KEY' && ! linux_job | grep -q 'LINUX_SIGNING_KEY' \
        && ! release_job | grep -q 'LINUX_SIGNING_KEY' && sign_job | grep -q 'secrets.LINUX_SIGNING_KEY'
}

# The release waits for the signing and also runs when it was skipped for lack of a key, but never after a failure.
release_condition_has_the_skipped_branch() {
    release_job | grep -q -F 'needs: [build, build-linux, sign-linux, attest]' \
        && release_job | grep -q -F "needs.sign-linux.result == 'success'" \
        && release_job | grep -q -F "needs.sign-linux.result == 'skipped' && needs.build-linux.outputs.signed != 'true'" \
        && release_job | grep -q -F "needs.build.result == 'success'" \
        && release_job | grep -q -F "needs.build-linux.result == 'success'" \
        && release_job | grep -q -F "needs.attest.result == 'success'"
}

# The archive and its signature are fetched, and --require-linux-update passed, only in the signed case.
release_publishes_the_archive_only_when_signed() {
    release_job | grep -q -F 'name: gesto-release-linux-archive' \
        && release_job | grep -q -F 'name: gesto-release-linux-signature' \
        && [ "$(release_job | grep -c -F "if: needs.build-linux.outputs.signed == 'true'")" -eq 2 ] \
        && release_job | grep -q -F "if [ \"\$SIGNED\" = \"true\" ]; then" \
        && release_job | grep -q -F 'flags+=(--require-linux-update)'
}

check "build-linux builds the update archive before uploading it" archive_built_before_upload
check "build-linux asks the archive to carry the key exactly when the key file exists" archive_requires_key_when_signed
check "sign-linux job found" test -n "$(sign_job)"
check "sign-linux is protected, conditional and without stored credentials" sign_job_is_protected_and_conditional
check "sign-linux verifies the signature after signing and before uploading it" sign_job_verifies_after_signing
check "only sign-linux uses the signing secrets" secrets_only_in_sign_job
check "release job found" test -n "$(release_job)"
check "release waits for sign-linux and handles the skipped case" release_condition_has_the_skipped_branch
check "release publishes the Linux archive only in the signed case" release_publishes_the_archive_only_when_signed
# The build image is pinned by digest, and the signing job checks the archive's content before it signs.
build_image_is_pinned() {
    linux_job | grep -q -E '^      image: swift:6\.0-jammy@sha256:[0-9a-f]{64}$'
}

sign_job_checks_the_content_before_signing() {
    local check sign
    check=$(sign_job | grep -n -F -m1 'scripts/release/verify-linux-archive-content.sh' | cut -d: -f1)
    sign=$(sign_job | grep -n -F -m1 'scripts/release/sign-linux.sh' | cut -d: -f1)
    [ -n "$check" ] && [ -n "$sign" ] && [ "$check" -lt "$sign" ] \
        && sign_job | grep -q -F -- '--key GestoLinux/Resources/update-key.gpg' \
        && sign_job | grep -q -F -- '--fingerprint-file scripts/release/linux-signing-key.fingerprint'
}

check "the build image is pinned by digest" build_image_is_pinned
check "sign-linux checks the archive's key and version before it signs" sign_job_checks_the_content_before_signing
# The archive step uses bash arrays and must not run under the container default shell (sh).
archive_step_uses_bash() {
    linux_job | awk '/name: Build Linux update archive/ { on = 1 } on && /shell: bash/ { found = 1; exit } END { exit !found }'
}
check "the archive step runs in bash, not in the container's sh" archive_step_uses_bash
# The release-notes job checks the tag's section before any job that asks for the release environment (issue #245).
release_notes_job() { awk '/^  release-notes:$/ { on = 1; print; next } on && /^  [a-z][a-z-]*:$/ { exit } on' "$workflow"; }
release_notes_runs_the_check() {
    release_notes_job | grep -q -F -- "scripts/release/check-release-notes.sh --version \"\${TAG#v}\""
}
release_notes_has_no_environment_or_secrets() {
    ! release_notes_job | grep -q -E 'environment:|secrets\.'
}
build_and_linux_wait_for_the_check() {
    build_job | grep -q -F -- 'needs: release-notes' && linux_job | grep -q -F -- 'needs: release-notes'
}
check "the release-notes job runs the check for the tag" release_notes_runs_the_check
check "the release-notes job has no environment and no secrets" release_notes_has_no_environment_or_secrets
check "the build jobs wait for the release-notes check" build_and_linux_wait_for_the_check
check "every action is pinned to a commit" actions_pinned

# Build provenance for every release file, in a job that never runs next to the signing secrets.
attest_job() { awk '/^  attest:$/ { on = 1; print; next } on && /^  [a-z][a-z-]*:$/ { exit } on' "$workflow"; }
# The permissions block of the attest job, without comments: exactly these three rights.
attest_permissions() {
    attest_job | awk '/^    permissions:$/ { on = 1; next } on && !/^      / { exit } on { print $1, $2 }'
}
attest_has_exactly_its_rights() {
    [ "$(attest_permissions)" = "$(printf '%s\n' 'contents: read' 'id-token: write' 'attestations: write')" ]
}
# No other job may request a signing token or write attestations.
attest_rights_nowhere_else() {
    [ "$(grep -c -E '^[[:space:]]*id-token:' "$workflow")" -eq 1 ] \
        && [ "$(grep -c -E '^[[:space:]]*attestations:' "$workflow")" -eq 1 ]
}
attest_has_no_environment_or_secrets() { ! attest_job | grep -q -E 'environment:|secrets\.'; }
attest_action_is_pinned() {
    attest_job | grep -q -F 'uses: actions/attest@1e69f48acb82d1966a394da916b4c1698aa569d6 # v4.2.2'
}
# The condition of a job, from its "if:" line to "runs-on:".
condition_of() { awk '/^    if: >-$/ { on = 1; next } on && /^    runs-on:/ { exit } on' | grep -v -F 'needs.attest.'; }
attest_runs_when_the_release_does() {
    attest_job | grep -q -F 'needs: [build, build-linux, sign-linux]' \
        && attest_job | grep -q -F 'always() &&' \
        && [ "$(attest_job | condition_of)" = "$(release_job | condition_of)" ]
}
# Every kind of release file is a subject; the Linux archive only in the signed case.
attest_covers_every_file() {
    attest_job | grep -q -F 'dist/Gesto-*.dmg' \
        && attest_job | grep -q -F 'dist/Gesto-*.zip' \
        && attest_job | grep -q -F 'dist/gesto_*.deb' \
        && attest_job | grep -q -F "needs.build-linux.outputs.signed == 'true' && 'dist/gesto-*-linux-amd64.tar.gz'" \
        && attest_downloads gesto-release && attest_downloads gesto-release-linux \
        && attest_downloads gesto-release-linux-archive \
        && [ "$(attest_job | grep -c -x -E ' *path: dist')" -eq 3 ]
}
# attest_downloads <artifact>: whole line, because the artifact names are prefixes of each other.
attest_downloads() { attest_job | grep -q -x -E " *name: $1"; }
# A failed attestation must fail the job and block the draft.
attest_failure_blocks_the_release() {
    ! attest_job | grep -q -F 'continue-on-error' \
        && release_job | grep -q -x -F "      && needs.attest.result == 'success'"
}

check "attest job found" test -n "$(attest_job)"
check "attest has exactly the rights to read, sign and store attestations" attest_has_exactly_its_rights
check "only the attest job has these rights" attest_rights_nowhere_else
check "attest has no environment and no secrets" attest_has_no_environment_or_secrets
check "the attest action is pinned to its commit" attest_action_is_pinned
check "attest runs under the same condition as the release" attest_runs_when_the_release_does
check "attest covers every kind of release file" attest_covers_every_file
check "a failed attestation blocks the release" attest_failure_blocks_the_release

finish
