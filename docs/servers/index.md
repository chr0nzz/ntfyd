---
title: Servers and logins
description: ntfy.sh, your own server, and how ntfyd signs in.
---

# Servers and logins

<Shot src="/shots/settings-servers.webp" dark="/shots/settings-servers-dark.webp" alt="Settings with a server, its address and connection status" />

## Add a server

Click **Add Server** in the menu bar, in the sidebar, or with **+** in **Settings › Servers**. ntfyd checks the server answers before it saves it.

| Login | What ntfyd stores |
|---|---|
| None | Nothing |
| Username and password | ntfyd swaps the password for an ntfy token and stores only the token, in your Keychain. The password is never saved |
| Token | The token, in your Keychain |

A wrong password, a bad token or a server that needs a login each show their own error.

## Plain http

Use `https` for servers on the internet. Plain `http` works only for local addresses:

| Address | Plain http |
|---|---|
| `192.168.x.x`, `10.x.x.x`, `172.16.x.x` to `172.31.x.x` | Works |
| `127.0.0.1`, `169.254.x.x`, IPv6 `fd…` | Works |
| `nas.local`, or a name with no dot like `nas` | Works |
| Tailscale `100.x.x.x` and `*.ts.net` | Blocked by macOS. Use `https`, for example from `tailscale serve` |

## Sign in and out

In **Settings › Servers**, pick a server.

| Button | What it does |
|---|---|
| Sign In… / Change… | Adds or replaces the login. A token ntfyd created from your password is revoked when you change it |
| Sign Out | Removes the login from this Mac. A token ntfyd created is also revoked on the server. A token you pasted keeps working elsewhere |

## Connection

ntfyd keeps one connection per server for all its topics.

| Event | What happens |
|---|---|
| Connection drops | Retries after 2 seconds, then waits longer each time, up to 60 seconds |
| Login rejected | Retries every 60 seconds |
| Mac wakes or the network returns | Reconnects and fetches what it missed |

**Reconnect** in **Settings › Servers** and **Reconnect All** in **Settings › Advanced** reconnect straight away.

## Remove a server

Select it in **Settings › Servers** and press **−**, or right click it in the sidebar › **Remove Server…**. Its topics and messages are removed from this Mac, and its login is deleted from the Keychain.
