# Security

## Supported versions

During active development, security issues are reviewed against the current default branch. There is no guaranteed support schedule or maintenance commitment for older versions.

## Report a vulnerability

Use **Security → Advisories → Report a vulnerability** in [the repository](https://github.com/jaimcuev/quipu-app-macos/security/advisories/new) when private reporting is enabled. Do not open a public issue containing exploit steps, credentials, or meeting content.

If the button is unavailable, request a private channel through the contact methods listed on the maintainer's [profile](https://github.com/jaimcuev). You may also open an issue requesting only a private contact, without disclosing the problem. Response times are not guaranteed.

Include the affected commit/version, macOS/iOS and Xcode versions, a minimal reproduction using synthetic data, impact, and any known mitigation. Never attach valid tokens or recordings of other people. Coordinate disclosure with the maintainer.

## Security boundaries

- The Mac app does not use App Sandbox because it executes external tools. A configured executable runs with your user's permissions; install only trusted tools. Quipu skips executables owned by another user or writable by group or others.
- A custom CLI receives transcripts and instructions through stdin and can do whatever your account permits. Its arguments are stored in preferences: do not put secrets in them.
- Quipu does not add its own encryption to local audio and documents. Protection depends on your account, system permissions, and device encryption.
- Configured keys are stored in Keychain; some environment variables are also supported for development. Child processes do not inherit Quipu's API keys unless that specific tool needs them. Never include them in issues, logs, or screenshots.
- External providers have their own authentication, retention, and privacy behavior. See [PRIVACY.md](PRIVACY.md).

Transcription errors and inaccurate reports should be reported as ordinary bugs unless they involve a vulnerability.
