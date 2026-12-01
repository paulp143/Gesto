# Security Policy

## Supported Versions

Gesto is a personal project in early development. Security fixes are applied to the latest release only. Reports about the `main` branch are welcome too.

| Version | Supported                    |
| ------- | ---------------------------- |
| latest release | :white_check_mark: (best effort) |
| `main`  | :white_check_mark: (best effort) |
| older   | :x:                          |

## Reporting a Vulnerability

Please do not report security vulnerabilities through public GitHub issues.

Instead, report them privately using one of these options:

- **GitHub private vulnerability reporting:** Use the "Report a vulnerability" button under the **Security** tab of this repository.

Please include as much of the following as possible:

- A description of the vulnerability and its potential impact
- Steps to reproduce, including macOS version and Gesto version
- Any proof-of-concept code or logs, if available

## What to Expect

This is a personal project maintained on a best-effort basis. There is no guaranteed response time and no guaranteed fix time. Fixes and disclosure are coordinated with you.

If you report a valid issue, you will be credited (in the release notes once releases exist) unless you prefer to remain anonymous.

## Scope

Gesto requires sensitive macOS permissions, such as Accessibility and Input Monitoring, to observe mouse events system-wide. Reports about the following are especially welcome:

- Event tap behavior that leaks or records input beyond gesture recognition
- Unintended execution of actions or shortcuts
- Insecure handling of app profile JSON files
- Issues in the distribution pipeline, such as the planned DMG release process

Out of scope:

- Vulnerabilities in third-party dependencies without a demonstrated impact on Gesto
- Issues that require physical access to an already unlocked machine
