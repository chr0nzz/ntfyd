---
title: Sending
description: Publish to any topic from your Mac.
---

# Sending

<Shot src="/shots/compose.webp" dark="/shots/compose-dark.webp" alt="The New Message sheet" />

Open **New Message** with <kbd>⌘</kbd><kbd>N</kbd>, the pencil in the toolbar, or the pencil in the menu bar. Send with <kbd>⌘</kbd><kbd>Return</kbd>.

## Fields

| Field | Notes |
|---|---|
| To | Any topic you subscribe to, grouped by server |
| Title | Optional |
| Message | Turn on **Markdown** to format it |
| Priority | Min, Low, Default, High, Urgent |
| Tags | Comma separated. Emoji names show as emoji |
| Click URL | Opens when the notification is clicked |
| Attachment | Choose a file to upload, or enter a URL. Optional file name |
| Deliver | Now, in 30 minutes, 1 hour or 3 hours, tomorrow at 9 AM, or a time up to 3 days ahead |
| Action buttons | Up to 3: open link, HTTP request or copy text. Each can mark the message read after use |

Uploading a file needs a server with attachments turned on. ntfy.sh has them.

## Copy as curl

Copies the same message as a curl command. Your login is replaced with `$NTFY_TOKEN` or `$NTFY_PASSWORD`, never copied.

## Quick send

The bar at the bottom of the inbox sends to the open topic. **+** moves your text into the full sheet. The menu bar has the same bar.

## Your own messages

Messages you send from ntfyd arrive already read, with no banner. Scheduled messages notify when they are delivered.
