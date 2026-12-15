<script setup lang="ts">
import { useData } from 'vitepress'
import MenuBar from './components/MenuBar.vue'
import HomePage from './components/HomePage.vue'
import DocsWindow from './components/DocsWindow.vue'

const { frontmatter, page } = useData()
</script>

<template>
  <div class="site">
    <MenuBar />
    <HomePage v-if="frontmatter.layout === 'home'" />
    <div v-else-if="page.isNotFound" class="notfound">
      <div class="kicker mono">404</div>
      <h1>Nothing here.</h1>
      <p>The page may have moved.</p>
      <a class="btn main" href="/">Go home</a>
    </div>
    <DocsWindow v-else />
  </div>
</template>
