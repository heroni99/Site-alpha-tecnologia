import { defineConfig } from 'astro/config';
import sitemap from '@astrojs/sitemap';
import vercel from '@astrojs/vercel';
import netlify from '@astrojs/netlify';

// A Vercel fornece o domínio de produção. Sem ele, não geramos URLs fictícias.
const productionDomain = process.env.VERCEL_PROJECT_PRODUCTION_URL;
const isNetlify = process.env.NETLIFY === 'true';
const site = isNetlify ? process.env.URL : productionDomain ? `https://${productionDomain}` : undefined;

// A CSP do Astro depende dos hashes gerados no build e não cobre os estilos
// injetados pelo Vite em desenvolvimento. O hook preserva a CSP no build.
const developmentCsp = {
  name: 'alpha-development-csp',
  hooks: {
    'astro:config:setup': ({ command, updateConfig }) => {
      if (command === 'dev') {
        updateConfig({ security: { csp: false } });
      }
    },
  },
};

export default defineConfig({
  site,
  vite: {
    define: {
      'import.meta.env.ALPHA_NETLIFY_PRODUCTION': JSON.stringify(isNetlify && !['deploy-preview', 'branch-deploy', 'dev'].includes(process.env.CONTEXT)),
    },
  },
  integrations: site ? [sitemap({ filter: (page) => !/^\/(?:login|sair|painel|acesso|acompanhar|integracoes|saude)(?:\/|$)/.test(new URL(page).pathname) }), developmentCsp] : [developmentCsp],
  markdown: { syntaxHighlight: false },
  security: {
    csp: {
      directives: [
        "default-src 'self'",
        "base-uri 'none'",
        "object-src 'none'",
        "frame-ancestors 'none'",
        "frame-src https://www.google.com/maps/embed",
        "form-action 'self'",
        "connect-src 'self'",
        // Images inherit default-src 'self'. Only MFA enrollment adds data: images.
        "font-src 'self'",
        "media-src 'self'",
        "manifest-src 'self'",
        "worker-src 'none'",
      ],
    },
  },
  adapter: isNetlify ? netlify() : vercel({ staticHeaders: true }),
});
