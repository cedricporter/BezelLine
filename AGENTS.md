# BezelLine Development Guidelines

- Read `README.md` and check `git status --short` before making changes; preserve any existing local modifications.
- After completing and verifying any change (code, tests, scripts, workflows, or documentation), create a local Git commit with clear commit messages (Simplified Chinese or concise English). Do not push without explicit authorization.
- Keep `.gitignore` excluding `.build/`, `dist/`, `.swiftpm/`, logs, and local private files. Never commit credentials, local machine paths, or personal data.
- Run `swift test` after Swift changes, and `./script/build.sh --verify` after app packaging or lifecycle changes.
