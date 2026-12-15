<script setup lang="ts">
import { computed, nextTick, onMounted, onUnmounted, ref, watch } from 'vue'
import { useData, useRoute, withBase } from 'vitepress'

type Item = { text: string; link: string }
type Group = { text: string; items: Item[] }
type Section = { id: string; title: string; snippet: string }

const { theme, frontmatter, page } = useData()
const route = useRoute()
const pane = ref<HTMLElement | null>(null)
const sections = ref<Section[]>([])
const active = ref('')
let observer: IntersectionObserver | null = null

const groups = computed(() => theme.value.sidebar as Group[])
const flat = computed(() => groups.value.flatMap((g) => g.items))
const current = computed(() => route.path.replace(/\.html$/, '').replace(/\/index$/, '/'))
const index = computed(() => flat.value.findIndex((i) => i.link === current.value))
const prev = computed(() => (index.value > 0 ? flat.value[index.value - 1] : null))
const next = computed(() => (index.value >= 0 && index.value < flat.value.length - 1 ? flat.value[index.value + 1] : null))
const group = computed(() => groups.value.find((g) => g.items.some((i) => i.link === current.value))?.text ?? '')
const editLink = computed(() => `https://github.com/chr0nzz/ntfyd/edit/main/docs/${page.value.relativePath}`)

const glyphs: Record<string, string> = {
  '/start/': '▶', '/download': '↓', '/notifications/': '◉', '/menu-bar/': '▭', '/inbox/': '✉', '/sending/': '✎',
  '/servers/': '⛁', '/servers/sync': '⇄', '/settings/': '⚙', '/reference/shortcuts': '⌘', '/reference/changelog': '☆',
  '/privacy': '⛨', '/support': '?',
}

function collect() {
  observer?.disconnect()
  const root = pane.value
  if (!root) return
  const heads = Array.from(root.querySelectorAll<HTMLElement>('.vp-doc h2[id]'))
  sections.value = heads.map((h) => {
    let el = h.nextElementSibling
    while (el && !['P', 'TABLE', 'UL'].includes(el.tagName) && !el.matches('h2')) el = el.nextElementSibling
    let raw = ''
    if (el && !el.matches('h2')) {
      raw = el.tagName === 'TABLE'
        ? Array.from(el.querySelectorAll('tbody tr td:first-child')).map((td) => (td.textContent ?? '').trim()).join(', ')
        : el.tagName === 'UL'
          ? Array.from(el.querySelectorAll(':scope > li')).map((li) => (li.textContent ?? '').trim()).join(', ')
          : el.textContent ?? ''
    }
    const snippet = raw.trim().replace(/\s+/g, ' ')
    return { id: h.id, title: (h.textContent ?? '').replace(/\s*#\s*$/, '').trim(), snippet: snippet.length > 90 ? snippet.slice(0, 88) + '…' : snippet }
  })
  active.value = sections.value[0]?.id ?? ''
  observer = new IntersectionObserver(
    (entries) => {
      const seen = entries.filter((e) => e.isIntersecting).sort((a, b) => a.boundingClientRect.top - b.boundingClientRect.top)
      if (seen[0]) active.value = (seen[0].target as HTMLElement).id
    },
    { root: window.matchMedia('(min-width: 1000px)').matches ? root : null, rootMargin: '0px 0px -70% 0px' },
  )
  heads.forEach((h) => observer!.observe(h))
}

function jump(id: string) {
  const el = pane.value?.querySelector<HTMLElement>(`#${CSS.escape(id)}`)
  if (!el) return
  el.scrollIntoView({ behavior: 'smooth', block: 'start' })
  history.replaceState(null, '', `#${id}`)
  active.value = id
}

onMounted(() => nextTick(collect))
onUnmounted(() => observer?.disconnect())
watch(() => route.path, () => nextTick(() => { pane.value?.scrollTo({ top: 0 }); collect() }))
</script>

<template>
  <div class="docs-wrap">
    <div class="docs-win glass">
      <aside class="docs-side">
        <div class="lights" aria-hidden="true"><i /><i /><i /></div>
        <nav>
          <template v-for="g in groups" :key="g.text">
            <div class="side-sec">{{ g.text }}</div>
            <a v-for="i in g.items" :key="i.link" :href="withBase(i.link)" class="side-item" :class="{ on: i.link === current }">
              <span class="side-glyph" aria-hidden="true">{{ glyphs[i.link] ?? '·' }}</span>{{ i.text }}
              <span v-if="i.link === current && sections.length" class="side-count">{{ sections.length }}</span>
            </a>
          </template>
        </nav>
      </aside>

      <section class="docs-list" aria-label="On this page">
        <div class="list-head"><b>{{ frontmatter.title }}</b><span>{{ sections.length }} sections</span></div>
        <div class="list-day mono">ON THIS PAGE</div>
        <a v-for="(s, i) in sections" :key="s.id" :href="`#${s.id}`" class="msg" :class="{ sel: s.id === active }" @click.prevent="jump(s.id)">
          <span class="msg-dot" aria-hidden="true" />
          <div>
            <div class="msg-title">{{ s.title }}<span class="mono">§{{ i + 1 }}</span></div>
            <div v-if="s.snippet" class="msg-body">{{ s.snippet }}</div>
          </div>
        </a>
      </section>

      <main ref="pane" class="docs-detail">
        <div class="crumb">{{ group }}<template v-if="group"> › </template>{{ frontmatter.title }}</div>
        <header class="doc-head">
          <h1>{{ frontmatter.title }}</h1>
          <p v-if="frontmatter.description" class="doc-lede">{{ frontmatter.description }}</p>
        </header>
        <Content class="vp-doc" />
        <div class="doc-foot">
          <a v-if="prev" class="chip" :href="withBase(prev.link)">‹ {{ prev.text }}</a>
          <a v-if="next" class="chip" :href="withBase(next.link)">{{ next.text }} ›</a>
          <a class="chip ghost" :href="editLink">Edit on GitHub</a>
        </div>
      </main>
    </div>
  </div>
</template>
