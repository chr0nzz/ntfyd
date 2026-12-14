---
title: Get started
description: Install ntfyd, add a server and get your first notification.
---

# Get started

## 1. Install

Get ntfyd from the [Mac App Store](https://apps.apple.com/app/id6846915855) or [GitHub](https://github.com/chr0nzz/ntfyd/releases/latest). It needs macOS 26 or later. See [Download](/download) for the difference.

## 2. Add a server

Click the speech bubble in the menu bar.

| Choice | When |
|---|---|
| **Use ntfy.sh** | You use the public server. No account needed |
| **Add Server** | You run your own ntfy, or have an ntfy.sh account |

See [Servers and logins](/servers/).

## 3. Subscribe to a topic

Pick a topic name, or press the dice for a random one. Anyone who knows the name of a topic on ntfy.sh can read it, so use something hard to guess.

| Option | What it does |
|---|---|
| Display name | Shown instead of the topic name |
| Icon | One of 18 glyphs |
| History | Load all cached messages, the last 12 hours, the last 3 days, or none |
| Reserve | On servers that allow it, when you are signed in. See [Account sync](/servers/sync) |
| Notify for | The lowest priority that shows a banner |

## 4. Send a test message

```sh
curl -H "Title: Hello" -d "ntfyd is working" ntfy.sh/your-topic
```

Allow notifications when macOS asks. The message shows as a banner, in the menu bar and in the inbox.
