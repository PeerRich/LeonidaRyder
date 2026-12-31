import { defineConfig } from 'astro/config';

export default defineConfig({
  site: 'https://leonidaryder.vercel.app',
  devToolbar: { enabled: false },
  build: { inlineStylesheets: 'always' },
});
