<script setup lang="ts">
import Shot from './Shot.vue'
import Glyph from './Glyph.vue'

const download = 'https://github.com/chr0nzz/ntfyd/releases/latest'

const feed = [
  { glyph: '〽', title: '🔴 Plex is down', sub: 'Homelab › uptime · Connection refused', p: 5, label: 'URGENT', time: 'now' },
  { glyph: '⚙', title: '❌ Build failed', sub: 'Homelab › ci · Pipeline #482 on main', p: 4, label: 'HIGH', time: '1m' },
  { glyph: '▣', title: '📦 3 containers updated', sub: 'Homelab › updates · jellyfin, immich, kuma', p: 3, label: 'DEFAULT', time: '4m' },
  { glyph: '⌂', title: '💧 Washer finished', sub: 'Home · Cycle took 1 h 12 min', p: 2, label: 'LOW', time: '29m' },
  { glyph: '◫', title: '✅ Nightly backup finished', sub: 'Homelab › backups · 412 GB', p: 1, label: 'MIN', time: '45m' },
]

const levels = [
  { n: 1, name: 'min', chip: 'Notification Center only', text: 'No banner, no sound. There when you look.' },
  { n: 2, name: 'low', chip: 'Delivered quietly', text: 'Lands in the inbox and the menu bar count.' },
  { n: 3, name: 'default', chip: 'Banner and sound', text: "A banner with the sender's buttons and images." },
  { n: 4, name: 'high', chip: 'Banner, sound, High', text: 'Flagged in the menu bar and in High Priority.' },
  { n: 5, name: 'urgent', chip: 'Time sensitive', text: 'Breaks through Focus. Red everywhere.' },
]
</script>

<template>
  <div class="home">
    <section class="hero">
      <div class="rings" aria-hidden="true"><span /><span /><span /><span /></div>
      <div class="hero-copy">
        <div class="app-tile"><Glyph /></div>
        <h1>ntfyd</h1>
        <p class="lede">A Mac app that listens to your ntfy topics and taps you on the shoulder, exactly as loudly as the message asks for.</p>
        <div class="btns">
          <a class="btn main" :href="download">Download for Mac</a>
          <span class="btn glass soon" aria-disabled="true">Mac App Store <small>soon</small></span>
        </div>
        <p class="fine mono">Free · macOS 26 or later · ntfy.sh or your own server</p>
      </div>
      <div class="nc glass" aria-label="Example notifications">
        <div class="nc-head"><b>Notification Center</b><div class="seg"><span class="on">All</span><span>Unread</span></div></div>
        <div v-for="(m, i) in feed" :key="m.title" class="nc-card" :class="{ urgent: m.p === 5, faded: i === feed.length - 1 }">
          <span class="nc-glyph" aria-hidden="true">{{ m.glyph }}</span>
          <div>
            <b>{{ m.title }}</b>
            <div class="nc-sub">{{ m.sub }}</div>
            <span class="pill" :class="`p${m.p}`">{{ m.p }} {{ m.label }}</span>
          </div>
          <span class="nc-time mono">{{ m.time }}</span>
        </div>
      </div>
    </section>

    <section class="band">
      <div class="kicker mono">Priority 1 to 5</div>
      <h2>Every message gets exactly the attention it asks for.</h2>
      <div class="dial glass">
        <div v-for="l in levels" :key="l.n" class="level" :class="{ urgent: l.n === 5 }">
          <div class="level-n">{{ l.n }}</div>
          <div class="level-name mono">{{ l.name }}</div>
          <div class="level-chip">{{ l.chip }}</div>
          <p>{{ l.text }}</p>
        </div>
      </div>
    </section>

    <section class="feature">
      <div class="copy">
        <div class="kicker mono">Menu bar</div>
        <h3>One click<br>from anything.</h3>
        <p>Your topics as a grid or a rail, the latest messages below, and a quick reply to any topic.</p>
        <div class="keys"><kbd>⌥</kbd><kbd>⌘</kbd><kbd>N</kbd><span>opens the inbox from any app</span></div>
        <a class="more" href="/menu-bar/">The menu bar</a>
      </div>
      <div class="stage">
        <Shot src="/shots/main-disk.webp" dark="/shots/main-disk-dark.webp" alt="The ntfyd window with a disk usage alert" eager />
        <Shot class="stage-pop" src="/shots/pop-grid.webp" dark="/shots/pop-grid-dark.webp" alt="The menu bar popover with topics as a grid" kind="popover" />
      </div>
    </section>

    <section class="feature rev">
      <div class="copy">
        <div class="kicker mono">Notifications</div>
        <h3>The whole message,<br>not just a banner.</h3>
        <p>Markdown, images, attachments and the sender's action buttons. Mute a topic or set its minimum priority.</p>
        <a class="more" href="/notifications/">Notifications</a>
      </div>
      <div class="stage">
        <Shot src="/shots/main-ci.webp" dark="/shots/main-ci-dark.webp" alt="A failed build alert with a code block and Open job and Retry buttons" />
      </div>
    </section>

    <section class="feature">
      <div class="copy">
        <div class="kicker mono">Sending</div>
        <h3>Publish from<br>your Mac too.</h3>
        <p>Title, priority, tags, a link, an attachment and up to 3 action buttons. Schedule it, or copy it as curl.</p>
        <div class="keys"><kbd>⌘</kbd><kbd>N</kbd><span>new message</span></div>
        <a class="more" href="/sending/">Sending</a>
      </div>
      <div class="stage">
        <Shot src="/shots/compose.webp" dark="/shots/compose-dark.webp" alt="The New Message sheet with a title, message, priority and tags" />
      </div>
    </section>

    <section class="feature rev">
      <div class="copy">
        <div class="kicker mono">Servers</div>
        <h3>ntfy.sh or<br>your own server.</h3>
        <p>Sign in with a password or a token, kept in your Keychain. Sync subscriptions and read state with your ntfy account.</p>
        <a class="more" href="/servers/">Servers and logins</a>
      </div>
      <div class="stage">
        <Shot src="/shots/settings-servers.webp" dark="/shots/settings-servers-dark.webp" alt="Settings with a homelab server, its address and connection status" />
      </div>
    </section>

    <section class="band last">
      <div class="term glass">
        <div class="term-bar"><i /><i /><i /><span class="mono">Terminal</span></div>
        <pre class="mono"><span class="prompt">~ $</span> curl -H "Title: Disk almost full" -H "Priority: 4" \
    -H "Tags: warning" -d "/mnt/tank is at 94%" ntfy.sh/your-topic</pre>
      </div>
      <h2 class="center">Subscribe, then send<br>from any terminal.</h2>
      <div class="btns center">
        <a class="btn main" href="/start/">Get started</a>
        <a class="btn glass" :href="download">Download</a>
      </div>
    </section>

    <footer class="foot mono">ntfyd is an independent app and is not affiliated with the ntfy project · MIT · xyzlab</footer>
  </div>
</template>
