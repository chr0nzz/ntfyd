# Contributing

Thanks for wanting to help with ntfyd.

## Before you start

For anything bigger than a small bug fix, open an issue first so we can agree on the change.

Found a security problem? Do not open a public issue. See [SECURITY.md](SECURITY.md).

## Layout

| Folder | What | Built on |
|---|---|---|
| `ntfyd` | Swift and SwiftUI, macOS 26 or newer | A Mac with Xcode 27.2 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.1 |
| `ntfydTests` | Swift Testing | Same |
| `docs` | The site at [ntfyd.xyzlab.dev](https://ntfyd.xyzlab.dev), VitePress | Node 24 |

## App

```sh
xcodegen
xcodebuild test -scheme ntfyd -destination 'platform=macOS'
```

| Scheme | What |
|---|---|
| `ntfyd` | The Mac App Store build |
| `ntfyd Direct` | The GitHub build, with Sparkle updates |

Open `ntfyd.xcodeproj` in Xcode to run it. The project file is generated, so change `project.yml` and never commit the `.xcodeproj`.

## Live tests

The live tests talk to a real ntfy server and are skipped unless you point them at one:

```sh
TEST_RUNNER_NTFYD_LIVE_SERVER=https://ntfy.sh xcodebuild test -scheme ntfyd -destination 'platform=macOS'
```

For the login, account sync and attachment tests, use your own ntfy server with a test user:

| Variable | Value |
|---|---|
| `TEST_RUNNER_NTFYD_LIVE_SERVER` | The server URL |
| `TEST_RUNNER_NTFYD_LIVE_USER` | A test user |
| `TEST_RUNNER_NTFYD_LIVE_PASSWORD` | Its password |

The server needs `enable-login`, `enable-reservations` and an `attachment-cache-dir`. The tests publish to random topics and change the test user's subscriptions.

## Docs

```sh
cd docs
npm ci
npm run dev
```

## Making changes

- One change per pull request, one subject line per commit: `feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`, `ci:`.
- Match the existing style. No code comments.
- No em dashes or en dashes anywhere. Use a hyphen or a colon.
- Use the latest stable release of a dependency and pin it. Open an issue before adding a new one.
- If you change what a person sees or sets, update `docs` in the same pull request.
- Fixing a bug? Add the test that fails without your fix.

## Secrets

- Logins and tokens go in the Keychain. Never in SwiftData, `UserDefaults`, logs or URLs.
- Never send a login to an attachment or action URL.
- Never log message contents, topics, addresses or user names at a level that ships.
- Never commit signing certificates, provisioning profiles, API keys or the Sparkle private key.

## Pull requests

- Target the `dev` branch. `main` is for releases.
- Say what changed and why, and link the issue.
- Run the tests, and the live tests if you touched networking or sync.

## Code of conduct

See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
