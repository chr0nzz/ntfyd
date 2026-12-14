---
title: Inbox
description: The main window with every message, by topic and by day.
---

# Inbox

<Shot src="/shots/main-disk.webp" dark="/shots/main-disk-dark.webp" alt="The inbox with a disk usage alert open" />

Open it from the menu bar, or with <kbd>⌥</kbd><kbd>⌘</kbd><kbd>N</kbd> from any app.

## Sidebar

| Item | Shows |
|---|---|
| All Messages | Everything |
| Unread | Unread messages. A message you open stays until you leave the list |
| High Priority | Priority 4 and 5 |
| Saved | Messages you saved. Saved messages are never pruned |
| Servers and topics | Each server with its topics, unread counts and connection status |

Search at the top matches the title, message, tags and topic.

## Messages

Messages are grouped into Today, Yesterday, weekdays, then dates.

| Part | What shows |
|---|---|
| Message | Markdown: headings, lists, code blocks and quotes |
| Tags | Emoji in the title, other tags as chips |
| Images | Inline up to 15 MB. Click to open in the browser |
| Files | Save to Downloads, then show in Finder. Expired files are labelled |
| Actions | The sender's buttons. See [Notifications](/notifications/#action-buttons) |
| Details | Server, topic, priority, time, message ID, sequence, link and expiry |

ntfyd never sends your login when it downloads an attachment.

## Topic menu

Right click a topic in the sidebar.

| Item | What it does |
|---|---|
| Edit Topic… | Display name, icon, **Notify for** and reservation. The topic name itself can't change |
| Mark All Read | Marks every message in the topic read |
| Notifications | **Notify for** and mute. See [Notifications](/notifications/#mute-and-minimum-priority) |
| Reservation | Change or remove a reservation. See [Account sync](/servers/sync#reserved-topics) |
| Clear Messages… | Removes the topic's messages from this Mac |
| Unsubscribe… | Removes the topic and its messages |

## Delete

A deleted message is hidden and stays hidden after a reconnect. Selection moves to the next message.
