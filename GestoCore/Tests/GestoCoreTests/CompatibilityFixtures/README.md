# Compatibility fixtures

Files written by earlier Gesto releases. They pin the public interface from 1.0 on (issue #269).

- Never edit a file here. Only add new ones.
- Name files `<surface>/<name>-vX.Y.Z.<ext>`, where `X.Y.Z` is the first release that wrote that shape.
- Snapshot files (`*.snapshot`) change only on purpose, with the SemVer step named in the pull request.
- The rules are in `dev-docs/public-interface.md`.
