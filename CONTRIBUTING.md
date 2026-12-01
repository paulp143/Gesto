# Contributing to Gesto

Thanks for your interest. Gesto is a small macOS menu-bar app, and it is meant to stay light. It is a personal project that is not optimized for other devices; issues and pull requests may not get a response.

## Before you start

- Open an issue first for new features and larger changes, so we can agree on the approach.
- Security problems: do not open a public issue. Follow [SECURITY.md](SECURITY.md).

## Build and test

Both commands must pass before you open a pull request:

```bash
cd GestoCore && swift build && swift test
```

```bash
cd GestoMac && xcodegen generate
xcodebuild -project Gesto.xcodeproj -scheme Gesto -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build test
```

The README describes the project structure and how to build the app from source.

## Code rules

- Code, comments, identifiers, tests and configuration files are in English.
- Swift 6 with strict concurrency. Do not suppress warnings or errors, and do not skip tests. Fix the cause.
- Tests use the Swift Testing framework (`import Testing`, `@Suite`, `@Test`, `#expect`). New recognition logic gets tests with recorded mouse paths as fixtures.
- `GestoCore` must not import AppKit, SwiftUI or UIKit. Platform code goes behind protocols in `GestoMac`.
- Performance comes first: no timers or polling where events are enough, no costly animations.
- App profiles are plain JSON data. A new app should not need a code change.

## Privacy

Gesto collects no data and has no telemetry. The only network access is the optional update check, which is off by default. Do not add network access, analytics or third-party dependencies without discussing it in an issue first.

## Pull requests

- Keep a pull request to one topic and describe what changed and how you tested it.
- Commit messages are short and in the imperative, for example `Add GestoCore version check`.
- By contributing you agree that your contribution is licensed under the Apache License 2.0, see [LICENSE](LICENSE).

## Coverage

Pull requests fail when line coverage drops below the minimum in [scripts/ci/coverage-threshold.txt](scripts/ci/coverage-threshold.txt) (`core-linux` checks GestoCore, `app-macos` checks the app). The job summary lists the files with the least coverage. Add tests rather than lowering the minimum; raise it when coverage has grown. Files without testable logic are listed with a reason in [scripts/ci/coverage-exclude.txt](scripts/ci/coverage-exclude.txt). The report script and its tests need `jq`. The baseline is in [dev-docs/coverage-baseline.md](dev-docs/coverage-baseline.md) (German).

## Releases

Releases follow the checklist in [dev-docs/releasing.md](dev-docs/releasing.md) (German), including the manual smoke test in [dev-docs/smoke-test.md](dev-docs/smoke-test.md). Open a release issue from the "Release" template and tick it off there.
