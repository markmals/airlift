# Attribution

Adapted from the `appkit-packaging` skill in the `mac-dev-skills` collection. The guidance on Developer ID signing, the hardened runtime, `notarytool`, stapling, Gatekeeper checks and App Store Connect uploads follows the upstream text.

Changes in this copy:

- **No bundled scripts.** Upstream's shell scripts (and the earlier TypeScript ports) are gone: Apple templates carry no Node tooling. The project's release orchestration is the Swift package in `apps/apple/Tools`, run through `mise run release`, `mise run release:archive` and `mise run release:dry-run`.
- **Credentials through Varlock.** The App Store Connect API key, issuer and team arrive as environment variables described in `.env.schema`; the release tool writes the key to a private temporary file for `xcodebuild`, `notarytool` and `altool`, and deletes it afterwards.
- **CI matches this project's workflow** (`xcode-27` runner, `jdx/mise-action@v5`, a temporary keychain for the Developer ID certificate, and skips when credentials are absent).
- References to companion skills that this project does not ship were removed.
