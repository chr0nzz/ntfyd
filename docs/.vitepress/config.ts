import { defineConfig } from 'vitepress'

export default defineConfig({
  title: 'ntfyd',
  description: 'ntfy notifications on your Mac, in the menu bar and as native alerts.',
  cleanUrls: true,
  lastUpdated: true,

  head: [
    ['link', { rel: 'icon', href: '/favicon.svg', type: 'image/svg+xml' }],
    ['meta', { name: 'theme-color', content: '#f4f5f8', media: '(prefers-color-scheme: light)' }],
    ['meta', { name: 'theme-color', content: '#0d0f14', media: '(prefers-color-scheme: dark)' }],
    ['meta', { property: 'og:image', content: 'https://ntfyd.xyzlab.dev/og.png' }],
  ],

  themeConfig: {
    logo: '/icon.svg',
    siteTitle: 'ntfyd',

    nav: [
      { text: 'Docs', link: '/start/', activeMatch: '^/(start|notifications|menu-bar|sending|servers|settings|reference)/' },
      { text: 'Privacy', link: '/privacy' },
      { text: 'Download', link: '/download' },
    ],

    sidebar: [
      {
        text: 'Start',
        items: [
          { text: 'Get started', link: '/start/' },
          { text: 'Download', link: '/download' },
        ],
      },
      {
        text: 'Use',
        items: [
          { text: 'Notifications', link: '/notifications/' },
          { text: 'Menu bar', link: '/menu-bar/' },
          { text: 'Inbox', link: '/inbox/' },
          { text: 'Sending', link: '/sending/' },
        ],
      },
      {
        text: 'Servers',
        items: [
          { text: 'Servers and logins', link: '/servers/' },
          { text: 'Account sync', link: '/servers/sync' },
        ],
      },
      { text: 'Settings', items: [{ text: 'Settings', link: '/settings/' }] },
      {
        text: 'Reference',
        items: [
          { text: 'Keyboard shortcuts', link: '/reference/shortcuts' },
          { text: 'Changelog', link: '/reference/changelog' },
          { text: 'Privacy policy', link: '/privacy' },
          { text: 'Support', link: '/support' },
        ],
      },
    ],

    socialLinks: [{ icon: 'github', link: 'https://github.com/chr0nzz/ntfyd' }],

    outline: { label: 'On this page' },

    notFound: { title: 'Nothing here', quote: 'The page may have moved.', linkText: 'Go home' },

    search: { provider: 'local' },

    editLink: {
      pattern: 'https://github.com/chr0nzz/ntfyd/edit/main/docs/:path',
      text: 'Edit this page on GitHub',
    },

    footer: {
      message: 'ntfyd is an independent app and is not affiliated with the ntfy project.',
      copyright: 'MIT licensed. Made by xyzlab.',
    },
  },
})
