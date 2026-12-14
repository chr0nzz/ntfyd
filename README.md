<div align="center">

<p align="center">
<a href="https://ntfyd.xyzlab.dev"><picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/hero-dark.svg">
  <img src=".github/assets/hero-light.svg" width="830" alt="ntfyd: ntfy, at home on your Mac. Alerts from your scripts, servers and homelab as native notifications, with a full inbox in the menu bar.">
</picture></a>
</p>

# ntfyd

**ntfy, at home on your Mac.**<br>
Alerts from your scripts, servers and homelab as native notifications, with a full inbox in the menu bar. Works with ntfy.sh and your own server.

[![Tests](https://github.com/chr0nzz/ntfyd/actions/workflows/tests.yml/badge.svg)](https://github.com/chr0nzz/ntfyd/actions/workflows/tests.yml)
[![Docs](https://github.com/chr0nzz/ntfyd/actions/workflows/docs.yml/badge.svg)](https://github.com/chr0nzz/ntfyd/actions/workflows/docs.yml)
[![Release](https://img.shields.io/github/v/release/chr0nzz/ntfyd?color=45484f)](https://github.com/chr0nzz/ntfyd/releases)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Docs site](https://img.shields.io/badge/docs-ntfyd.xyzlab.dev-45484f)](https://ntfyd.xyzlab.dev)

[Mac App Store](https://apps.apple.com/app/id6846915855) &nbsp;·&nbsp;
[Download](https://github.com/chr0nzz/ntfyd/releases/latest) &nbsp;·&nbsp;
[Documentation](https://ntfyd.xyzlab.dev) &nbsp;·&nbsp;
[Changelog](https://ntfyd.xyzlab.dev/reference/changelog) &nbsp;·&nbsp;
[Privacy](https://ntfyd.xyzlab.dev/privacy)

</div>

| Folder | What |
|---|---|
| [`ntfyd`](ntfyd) | The app. Swift and SwiftUI, macOS 26 or newer |
| [`ntfydTests`](ntfydTests) | Unit tests and live tests against an ntfy server |
| [`docs`](docs) | The site, VitePress on Cloudflare Pages |
| [`store`](store) | App Store listing and App Store Connect scripts |
| [`release`](release), [`release-notes`](release-notes), [`scripts`](scripts) | DMG artwork, release notes and the update feed script |

## Features

| | |
|---|---|
| Notifications | Native banners with images and action buttons. Urgent messages break through Focus. Minimum priority and mute per topic |
| Menu bar | Unread count, topics as a grid or a rail, a scrolling feed and quick send |
| Inbox | Messages by day, search, markdown, attachments, saved messages |
| Sending | Priority, tags, attachments, action buttons, scheduled delivery, copy as curl |
| Servers | ntfy.sh and your own, password or token in the Keychain, plain http on your local network |
| Account sync | Subscriptions, reserved topics and read state, shared with the ntfy web and phone apps |
| Look | Liquid Glass, light and dark, follows your accent colour |

## Download

| | Mac App Store | GitHub |
|---|---|---|
| Get it | [Mac App Store](https://apps.apple.com/app/id6846915855) | [Latest release](https://github.com/chr0nzz/ntfyd/releases/latest) |
| Updates | App Store | Built in, with Sparkle |

Both are free and need macOS 26 or later.

## Build

See [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

[MIT](LICENSE)

ntfyd is an independent app and is not affiliated with the ntfy project.
