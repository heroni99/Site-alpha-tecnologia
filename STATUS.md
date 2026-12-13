# Estado do projeto — 07/12/2026

## Estado vigente

Blocos 2–4 aprovados. Revisão do Bloco 5 na branch `bloco-5-publicacao`, com correções e testes em homologação. Relatório completo e roteiro manual: `docs/bloco-5-homologacao.md`. Operação/backup/custos: `docs/operacao-publicacao.md`. `tar` corrigido; npm audit sem vulnerabilidades conhecidas. Proteção nativa contra senhas vazadas e demais bloqueios externos continuam explicitamente pendentes. A conta Vercel foi autorizada e inspecionada: projeto existente `alphatecnologia`, plano Hobby. Publicação solicitada após a revisão, mas bloqueada para uso comercial nesse plano, sem permissão para contratar serviços. Site online anterior preservado. Após nova solicitação expressa, a branch foi enviada ao GitHub e publicada como Preview protegido, exclusivamente para homologação, em https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app. Login, rastreio e saúde retornaram HTTP 200; navegação real do menu/rodapé foi conferida. Produção comercial permanece bloqueada.

## Histórico do institucional — 23/09/2026

## Situação atual

O site institucional da Alpha Tecnologia mantém Astro, TypeScript strict, CSS puro e páginas estáticas. As fases 0–18 já foram concluídas no escopo anterior. O acabamento atual acrescenta os dados reais fornecidos, Localização, Contato e scroll reveal, sem catálogo e sem deploy.

- `src/config/site.ts` centraliza nome, endereço, horário de segunda a sábado, telefone visível, WhatsApp, Instagram, Facebook, e-mail, Google Maps, nota 5,0 e 52 avaliações. O horário de domingo não foi informado. Nota e contagem são manuais e devem ser reconfirmadas antes da publicação e atualizadas quando mudarem.
- O orçamento guiado usa um único diálogo acessível com equipamento, problema e modelo opcional. Dobradiça, TMR e limpeza de console abrem com pré-seleção. Sem JavaScript, os CTAs ainda abrem o WhatsApp diretamente. FAQ com seis respostas foi inserido antes de Localização.
- O indicador de horário usa `America/Sao_Paulo`; domingo mostra horário não informado. O CTA móvel de WhatsApp aparece após o Hero e se oculta perto do Footer e de outros botões. CTAs principais têm identificadores para Analytics futuro, sem instalar Analytics.
- SEO inclui Twitter Card e horários reais no JSON-LD, sem `aggregateRating`. Canonical, URLs absolutas de compartilhamento e sitemap ainda dependem do domínio oficial.
- A seção de avaliações usa esses números e um link para Google Maps. `src/data/reviews.ts` está preparado para depoimentos reais, mas permanece vazio. Não há consulta à Places API, rota `/api/reviews` ou credenciais necessárias.
- A URL de embed do mapa está vazia. A seção Onde estamos mostra endereço e link externo; não há iframe, coordenadas inventadas ou integração paga.
- O Contato e o Footer usam os canais reais e os SVGs locais. O site não usa QR Code do Instagram.
- O Hero monta as três peças de um controle ao rolar a página e mantém a vista explodida sem JavaScript ou com movimento reduzido. Os arquivos estão em `src/data/hero.ts`. O carrossel usa cinco imagens de serviços e a foto do interior da loja, com intervalo de 15 segundos. Os quatro destaques têm imagens reais; o upgrade usa diretamente `src/assets/images/incoming/notebook-upgrade-01.png`. A recepção aparece em Onde estamos. Todos os originais foram preservados.
- O favicon usa `public/favicon.png` e a imagem Open Graph padrão usa `public/og/alpha-tecnologia.png`, cópias dos arquivos originais com extensão duplicada. Nenhuma imagem nova foi gerada ou baixada.
- O scroll reveal usa um `IntersectionObserver`, CSS com quatro direções e delays, executa uma vez e preserva conteúdo visível sem JavaScript ou com movimento reduzido.
- A CSP do Astro fica desativada apenas no comando `dev`, pois o Vite injeta estilos nesse modo. O build de produção conserva a CSP com hashes e sem `unsafe-inline` ou `unsafe-eval`.

## Verificações

- `npm run check`: aprovado em 23/09/2026; 39 arquivos, 0 erros, 0 avisos e 0 sugestões.
- `npm run build`: aprovado em 23/09/2026; quatro páginas estáticas geradas.
- `npm audit`: aprovado em 23/09/2026; 0 vulnerabilidades.
- O build gera 12 imagens de conteúdo com dimensões, `srcset` e `sizes`; o Hero carrega com prioridade e as demais abaixo da dobra usam lazy loading. Favicon e Open Graph estão disponíveis em `public/`.
- A saída de produção contém um único H1, endereço, Instagram, 5,0 e 52 avaliações; o link de favicon usa `/favicon.png`. Não contém rota `/api/reviews`, chamada à Places API ou iframe de mapa. A CSP das quatro páginas não contém `unsafe-inline` nem `unsafe-eval`.
- Responsividade revista novamente após integrar as imagens em 360, 390, 430, 768, 1024, 1366 e 1920 px no Edge headless. Sem overflow horizontal. Hero, carrossel, fotos verticais dos destaques e recepção foram conferidos visualmente no celular; Hero e Localização também no desktop.
- A entrada de Localização revelou ao rolar e continuou visível ao voltar ao topo.
- Nenhuma foto ou QR Code fictício foi adicionado. Nenhum deploy foi feito.
- O orçamento foi verificado no navegador: etapas, mensagem com modelo, pré-seleção TMR e retorno do foco ao CTA. Foram testadas as larguras de 360, 390, 430, 768, 1366 e 1920 px sem overflow horizontal; o modal coube na viewport de 390 px. Nove fronteiras de horário e dez mensagens de WhatsApp foram verificadas, incluindo acentos, quebras de linha e modelo ausente.

## Pendências para publicação

- Domínio oficial para validar canonical, imagem Open Graph, sitemap e `robots.txt`.
- Confirmar se as artes existentes em `public/favicon.png` e `public/og/alpha-tecnologia.png` são definitivas. Fornecer logo pequena final para `src/data/brand.ts`, se desejado.
- URL real de embed gratuito do mapa, se desejada. Antes de ativá-lo, ajustar `frame-src` da CSP para a origem estritamente necessária.
- Confirmar nota 5,0 e total de 52 avaliações próximos à publicação. Depoimentos individuais somente com textos e autores reais.
- Completar identificação jurídica, contato de privacidade, retenção técnica e datas de atualização nas páginas legais; revisar os textos.
- Conectar o repositório GitHub à Vercel quando o deploy for autorizado.
- Conferir a saída em Preview Deployment antes da publicação em produção. `astro preview` local não é suportado pelo adapter atual.

## Arquivos principais

- `src/config/site.ts`: dados reais e links centrais.
- `src/components/LocationSection.astro`, `src/components/ContactSection.astro`, `src/components/GoogleReviews.astro`, `src/data/reviews.ts`: localização, contato e avaliações.
- `src/components/Hero.astro`, `src/data/brand.ts`, `src/data/hero.ts`, `src/data/carousel.ts`, `src/data/highlights.ts`, `src/assets/images/`: pontos de entrada da logo e fotos reais.
- `src/pages/index.astro`, `src/styles/global.css`: composição e scroll reveal.
- `src/layouts/BaseLayout.astro`, `astro.config.mjs`, `vercel.json`: JSON-LD, CSP e headers.
- `src/optional/google-places/`: integração antiga inativa, preservada para eventual revisão futura.
# Atualização de 07/12/2026 — Bloco 3 autorizado

Fases 5, 6 e 7 homologadas manualmente pelo Nicolas. Bloco 4 autorizado e implementado na branch `bloco-4-atendimento`: Fases 8/9, CRM, preparação de mensagens e assistente sem envio, formulário/UTM, catálogo controlado e portal ligado ao CRM. Relatório em `docs/bloco-4-homologacao.md`; V4 em `docs/precificacao-v4-auditoria.md`. Bloco 4 aprovado posteriormente pelo Nicolas; Bloco 5 autorizado e revisado conforme estado vigente acima. Conta do Pedro pendente. Custos, mensagens reais e número comercial continuam não autorizados.

