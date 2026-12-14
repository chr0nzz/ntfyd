<script setup lang="ts">
defineProps<{ src: string; dark?: string; alt: string; kind?: 'window' | 'popover'; eager?: boolean }>()
</script>

<template>
  <figure class="shot" :class="kind ?? 'window'">
    <img :src="src" :alt="alt" :class="{ 'only-light': dark }" :loading="eager ? 'eager' : 'lazy'" decoding="async">
    <img v-if="dark" :src="dark" :alt="alt" class="only-dark" :loading="eager ? 'eager' : 'lazy'" decoding="async">
  </figure>
</template>
