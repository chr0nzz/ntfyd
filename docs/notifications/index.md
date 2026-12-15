---
title: Notifications
description: How messages show up as banners, and how to quiet them.
---

# Notifications

<Shot src="/shots/main-ci.webp" dark="/shots/main-ci-dark.webp" alt="A failed build alert with a code block and Open job and Retry buttons" />

## Banners

| Part | What shows |
|---|---|
| Title | The sender's title, with emoji from their tags |
| Subtitle | Server and topic |
| Body | The message, with markdown removed |
| Image | Attached images up to 10 MB |
| Buttons | Up to 3 of the sender's actions, plus **Mark as Read** |

Clicking a banner opens the message in the inbox. Banners are grouped by topic in Notification Center.

## Priority

| Priority | Banner |
|---|---|
| 5, urgent | Time sensitive. Breaks through Focus |
| 4, high | With sound |
| 3, default | With sound |
| 2, low | Quietly to Notification Center |
| 1, min | Quietly to Notification Center |

## Updates from the sender

| Sender does | ntfyd does |
|---|---|
| Updates a message | Replaces its banner |
| Marks it read | Removes its banner |
| Deletes it | Removes its banner and hides the message |

Reading, deleting or clearing a message in ntfyd also removes its banner.

## No banner

| When | Why |
|---|---|
| ntfyd catches up after sleep or a dropped connection | The messages go to the inbox only |
| You sent the message from ntfyd | It arrives already read |
| The topic or ntfyd is muted | Until the mute ends |
| The message is below the topic's **Notify for** level | It arrives quietly |

Scheduled messages you send still notify when they are delivered, so reminders to yourself work.

## Mute and minimum priority

| Where | How |
|---|---|
| One topic | Right click the topic › **Notifications**. Set **Notify for**, or mute for 1 hour, 8 hours, until tomorrow morning, or until you turn it back on |
| Everything | The bell in the menu bar popover, or right click the menu bar icon › **Mute** |
| Off completely | **Settings › Notifications › Show notifications**. Messages still arrive in the inbox |

A muted topic shows a crossed out bell.

## Action buttons

| Action | What it does |
|---|---|
| `view` | Opens the link |
| `copy` | Copies the value |
| `http` | Sends the request. Off until you turn on **Settings › Advanced › Run http actions** |

An action marked `clear` also marks the message read.
