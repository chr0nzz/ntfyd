<script setup lang="ts">
import { computed } from 'vue'
import { useData, useRoute, withBase } from 'vitepress'
import { VPNavBarSearch } from 'vitepress/theme'
import Glyph from './Glyph.vue'

const { isDark } = useData()
const route = useRoute()
const download = 'https://github.com/chr0nzz/ntfyd/releases/latest'

const links = [
  { text: 'Overview', link: '/', match: (p: string) => p === '/' },
  { text: 'Docs', link: '/start/', match: (p: string) => !['/', '/privacy', '/reference/changelog'].includes(p) },
  { text: 'Changelog', link: '/reference/changelog', match: (p: string) => p === '/reference/changelog' },
  { text: 'Privacy', link: '/privacy', match: (p: string) => p === '/privacy' },
]

const path = computed(() => route.path.replace(/\.html$/, '').replace(/index$/, ''))
</script>

<template>
  <header class="mbar">
    <a class="mbar-app" :href="withBase('/')">
      <span class="mbar-tile"><Glyph /></span>
      <b>ntfyd</b>
    </a>
    <nav class="mbar-menus">
      <a v-for="l in links" :key="l.text" :href="withBase(l.link)" :class="{ on: l.match(path) }">{{ l.text }}</a>
      <a href="https://github.com/chr0nzz/ntfyd">GitHub</a>
    </nav>
    <div class="mbar-right">
      <VPNavBarSearch class="mbar-search" />
      <button class="mbar-icon" type="button" :aria-label="isDark ? 'Switch to light' : 'Switch to dark'" @click="isDark = !isDark">
        <svg v-if="isDark" viewBox="0 0 16 16"><circle cx="8" cy="8" r="3.2" /><path d="M8 1.5v1.6M8 12.9v1.6M1.5 8h1.6M12.9 8h1.6M3.4 3.4l1.1 1.1M11.5 11.5l1.1 1.1M3.4 12.6l1.1-1.1M11.5 4.5l1.1-1.1" /></svg>
        <svg v-else viewBox="0 0 16 16"><path d="M13.5 9.6A5.6 5.6 0 0 1 6.4 2.5a5.6 5.6 0 1 0 7.1 7.1z" /></svg>
      </button>
      <a class="mbar-dl" :href="download">Download</a>
    </div>
  </header>
</template>
