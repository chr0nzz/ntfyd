---
title: Account sync
description: Share subscriptions and read state with your ntfy account.
---

# Account sync

Needs a server where you are signed in. Turn each part on or off in **Settings › Servers**, or right click the server in the sidebar.

## Subscriptions

**Sync subscriptions with this account** is on by default when you sign in.

| Change | Result |
|---|---|
| You sign in | Topics from the ntfy web and phone apps are imported |
| You subscribe or unsubscribe in ntfyd | Your ntfy account is updated |
| You subscribe or unsubscribe elsewhere | ntfyd follows within seconds |
| You rename a topic | The display name follows |

ntfyd checks again every 15 minutes and on every reconnect. It removes only topics that came from your account or were synced to it. Topics you added before turning sync on are uploaded, not deleted.

## Reserved topics

On servers that allow reservations, **Subscribe** and **Edit Topic** have **Reserve**:

| Option | Who can publish | Who can read |
|---|---|---|
| Only I can publish | You | Everyone |
| Private | You | You |

Reserved topics show a lock in the sidebar.

## Read state

**Sync read state** is off by default. When on, marking a message read clears it on the server, so other ntfy apps show it read too.

| Server answer | ntfyd |
|---|---|
| No write access to the topic | Stops and says why |
| ntfy older than 2.16 | Stops and says why |
| Too many requests | Waits and tries again |

## Sync now

Right click the server › **Sync Now**. Sync errors show under the server in the sidebar and in **Settings › Servers**.
