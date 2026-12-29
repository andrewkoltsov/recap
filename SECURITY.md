# Security

## Report a vulnerability

Please do not put details of a vulnerability in a public issue or pull request.

1. Open the **Security** tab of the repository on GitHub. If it offers **Report a vulnerability**, use it. The report is private.
2. If that button is missing, private reporting is not enabled. Open an issue that says only that you have a security report and need a private way to send it. Leave out the affected part, the steps and the impact, and wait for a reply.

In the private report, include the Recap version and build from **Permissions & Help**, the macOS version, the steps to reproduce and the impact.

Never send recordings, transcripts, access tokens or signing keys. Use synthetic speech or made-up text to show the problem.

## Good to know

- Recap is not sandboxed. It uses the hardened runtime.
- A custom analysis command runs with your user's rights by design. See [PRIVACY.md](PRIVACY.md).
- Models are downloaded from fixed revisions and checked by size and SHA-256 before use.
- `signing.sh` creates a self-signed certificate for local builds. It is not a Developer ID, and the builds are not notarized.
