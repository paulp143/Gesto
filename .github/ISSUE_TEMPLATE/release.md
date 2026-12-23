---
name: Release
about: Checklist for releasing vX.Y.Z (tests, coverage, smoke test)
title: "Release vX.Y.Z"
---

Follow the [release checklist](https://github.com/paulp143/Gesto/blob/main/dev-docs/releasing.md#release-checkliste). No device names, user names, hostnames or serial numbers: this repository is public.

## Pre-flight

- [ ] CI on `main` is green, including macos-latest and macos-15
- [ ] Interface tests are green; changes to `CompatibilityFixtures/`, snapshots or `dev-docs/public-interface.md` since the last release are reviewed and the version step is chosen accordingly
- [ ] ReleaseNotes.md and ReleaseNotes.en.md have the approved section ## X.Y.Z (scripts/release/check-release-notes.sh --version X.Y.Z)
- [ ] Coverage at or above `scripts/ci/coverage-threshold.txt` in the `core-linux` and `app-macos` job summaries
- [ ] Tag pushed and the `release` environment approved
- [ ] `gh attestation verify` passes for every `.dmg`, `.zip`, `.deb` and `.tar.gz` of the draft

## Smoke test ([dev-docs/smoke-test.md](https://github.com/paulp143/Gesto/blob/main/dev-docs/smoke-test.md))

- [ ] Section 1: Install the draft
- [ ] Section 2: Permission and tutorial
- [ ] Section 3: Revoke and grant Accessibility
- [ ] Section 4: Gesture mode and feedback
- [ ] Section 5: Global core actions
- [ ] Section 6: Quit with confirmation
- [ ] Section 7: App menu and help bar
- [ ] Section 8: App profiles
- [ ] Section 9: Blocked apps and websites
- [ ] Section 10: Status menu and update check
- [ ] Section 11: Settings and memory
- [ ] Extended check (required before public releases and after changes to onboarding, permission, launch at login or settings; otherwise write "not required")

## Result

| Version | Date | macOS version | Standard run (min) | Extended check | Result | Finding issues |
| --- | --- | --- | --- | --- | --- | --- |
| | | | | done / not required | pass / findings | |

## Publish

- [ ] Draft published (or, for a test release, deleted with `gh release delete vX.Y.Z --yes --cleanup-tag`)
- [ ] Homebrew tap updated right after publishing, tap commit named here (not for test releases), then this issue closed
