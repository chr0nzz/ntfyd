<script setup lang="ts">
import Shot from './Shot.vue'

const github = 'https://github.com/chr0nzz/ntfyd/releases/latest'
</script>

<template>
  <div class="site-home">
    <section class="band first">
      <div class="hero">
        <img src="/icon.svg" alt="" class="app-icon" width="96" height="96">
        <h1>ntfy, at home<br><span>on your Mac.</span></h1>
        <p class="lede">Alerts from your scripts, servers and homelab as native notifications, with a full inbox one click away in the menu bar. Works with ntfy.sh and your own server.</p>
        <div class="btns">
          <a class="btn main" :href="github">Download from GitHub</a>
          <span class="btn soon" aria-disabled="true">Mac App Store · coming soon</span>
        </div>
        <p class="fine">Free. macOS 26 or later. No account with us.</p>
      </div>
      <Shot src="/shots/main-disk.webp" dark="/shots/main-disk-dark.webp" alt="The ntfyd window with a disk usage alert, its chart and an Open Proxmox button" eager />
    </section>

    <section class="band">
      <div class="split">
        <div class="copy">
          <div class="kicker">Menu bar</div>
          <h2>Everything new,<br><span>one click away.</span></h2>
          <p>Your topics as a grid or a rail, with unread counts. The latest messages scroll below, and you can send a quick reply to any topic.</p>
          <a class="more" href="/menu-bar/">The menu bar</a>
        </div>
        <div class="pair">
          <Shot src="/shots/pop-grid.webp" dark="/shots/pop-grid-dark.webp" alt="The menu bar popover with topics as a grid" kind="popover" />
          <Shot src="/shots/pop-rail.webp" dark="/shots/pop-rail-dark.webp" alt="The menu bar popover with topics as a rail" kind="popover" />
        </div>
      </div>
    </section>

    <section class="band">
      <div class="split rev">
        <Shot src="/shots/main-ci.webp" dark="/shots/main-ci-dark.webp" alt="A failed build alert with a code block and Open job and Retry buttons" />
        <div class="copy">
          <div class="kicker">Notifications</div>
          <h2>The whole message,<br><span>not just a banner.</span></h2>
          <p>Markdown, images, attachments and the sender's action buttons. Urgent messages break through Focus. Mute a topic or set its minimum priority.</p>
          <a class="more" href="/notifications/">Notifications</a>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="split">
        <div class="copy">
          <div class="kicker">Sending</div>
          <h2>Publish from<br><span>your Mac too.</span></h2>
          <p>Title, priority, tags, a link, an attachment and up to 3 action buttons. Schedule it for later, or copy it as a curl command.</p>
          <a class="more" href="/sending/">Sending</a>
        </div>
        <Shot src="/shots/compose.webp" dark="/shots/compose-dark.webp" alt="The New Message sheet with a title, message, priority and tags" />
      </div>
    </section>

    <section class="band">
      <div class="split rev">
        <Shot src="/shots/settings-servers.webp" dark="/shots/settings-servers-dark.webp" alt="Settings with a homelab server, its address and connection status" />
        <div class="copy">
          <div class="kicker">Servers</div>
          <h2>ntfy.sh or<br><span>your own server.</span></h2>
          <p>Sign in with a password or a token, kept in your Keychain. Sync subscriptions and read state with your ntfy account. Plain http works for servers on your network.</p>
          <a class="more" href="/servers/">Servers and logins</a>
        </div>
      </div>
    </section>

    <section class="band last">
      <div class="try">
        <div class="kicker">Try it</div>
        <h2>Subscribe, then send<br><span>from any terminal.</span></h2>
        <pre><code>curl -H "Title: Disk almost full" -H "Priority: 4" -H "Tags: warning" \
  -d "/mnt/tank is at 94%" ntfy.sh/your-topic</code></pre>
        <div class="btns">
          <a class="btn main" href="/start/">Get started</a>
        </div>
      </div>
    </section>
  </div>
</template>
