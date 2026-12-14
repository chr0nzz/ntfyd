# Security Policy

## Supported versions

Only the latest release gets security fixes.

| Build | Supported |
|---|---|
| Mac App Store, latest | Yes |
| GitHub, latest `v*` release | Yes |
| Older releases | No |

## Reporting a vulnerability

**Do not open a public issue for a security problem.**

Open a private advisory from the [Security tab](https://github.com/chr0nzz/ntfyd/security/advisories/new) of this repository.

Include what you can:

- What the problem is and what an attacker could do with it
- Steps to reproduce or a proof of concept
- ntfyd version, where you got it, and your macOS version
- A suggested fix, if you have one

You get a reply within 48 hours. Confirmed problems are fixed as fast as possible: usually within 7 days for critical issues and 30 days for the rest. You are credited in the release notes unless you would rather not be.

## Scope

In scope:

- How logins and tokens are stored, sent and revoked
- Connections to ntfy servers, including the plain http rule for local addresses
- Attachments, images and action buttons from messages
- Account sync and read sync
- The Sparkle update feed and how updates are verified

Out of scope:

- Problems in ntfy servers or in dependencies that are not yet fixed upstream
- Attacks that need an unlocked Mac in the attacker's hands
- Messages a sender is allowed to publish to a topic you subscribe to
- The documentation site

## How ntfyd handles your data

| Data | Where |
|---|---|
| Logins and tokens | Keychain, this Mac only |
| Servers, topics, messages, settings | The app's sandboxed storage |
| Attachments you save | Your Downloads folder |
| Network | Only the ntfy servers you add, and attachment and action links you open |
| Analytics, tracking | None |

ntfyd never sends your login to attachment or action URLs. `http` action buttons stay off until you turn them on. GitHub builds only install updates signed with the project's EdDSA key.
