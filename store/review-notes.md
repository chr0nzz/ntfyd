ntfyd is a free Mac client for ntfy (https://ntfy.sh), an open source publish and subscribe notification service. People send messages to a topic with a simple HTTP request from their scripts, servers or monitoring tools, and ntfyd shows them as notifications on the Mac. ntfyd is an independent app and is not affiliated with the ntfy project. ntfy is open source under the Apache 2.0 and GPLv2 licences and its public server ntfy.sh is free to use without an account.

No login is needed to review the app:
1. Open ntfyd from the menu bar icon (speech bubble) and choose Use ntfy.sh.
2. Subscribe to a topic, for example ntfyd-review-2026 (any unused name works).
3. In Terminal, run:
   curl -H "Title: Disk almost full" -H "Priority: 4" -H "Tags: warning" -H "Actions: view, Open, https://ntfy.sh" -d "/mnt/tank is at 94%" ntfy.sh/ntfyd-review-2026
4. A notification appears with the message, a warning emoji from the tag and an Open button. The message also appears in the menu bar popover and the main window.
5. To send from the app, press Command N, pick the topic, type a message and press Send.

Time sensitive notifications: only messages the sender marks as urgent (ntfy priority 5) are sent as time sensitive. They are used for alerts such as a server going down. Users can set a minimum priority or mute each topic.

Network: ntfyd connects only to the ntfy servers the user adds. Plain http is allowed only for local network addresses (NSAllowsLocalNetworking) because many people run ntfy on their home network. For internet servers ntfyd requires https.

The app has no accounts with us, no analytics, no ads and no in-app purchases. A login for the user's own ntfy server is optional and is stored in the Keychain.
