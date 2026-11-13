# Security Policy

## Supported Versions

Gesto is in early development. Security fixes are applied to the latest release only.

| Version | Supported          |
| ------- | ------------------ |
| latest  | :white_check_mark: |
| older   | :x:                |

## Reporting a Vulnerability

Please do not report security vulnerabilities through public GitHub issues.

Instead, report them privately using one of these options:

- **GitHub private vulnerability reporting:** Use the "Report a vulnerability" button under the **Security** tab of this repository.

Please include as much of the following as possible:

- A description of the vulnerability and its potential impact
- Steps to reproduce, including macOS version and Gesto version
- Any proof-of-concept code or logs, if available

## What to Expect

- **Acknowledgement:** within 72 hours
- **Initial assessment:** within 7 days
- **Fix and disclosure:** coordinated with you, typically within 90 days

If you report a valid issue, you will be credited in the release notes unless you prefer to remain anonymous.

## Scope

Gesto requires sensitive macOS permissions, such as Accessibility and Input Monitoring, to observe mouse events system-wide. Reports about the following are especially welcome:

- Event tap behavior that leaks or records input beyond gesture recognition
- Unintended execution of actions or shortcuts
- Insecure handling of app profile JSON files
- Issues in the distribution pipeline, such as the DMG release process

Out of scope:

- Vulnerabilities in third-party dependencies without a demonstrated impact on Gesto
- Issues that require physical access to an already unlocked machine
