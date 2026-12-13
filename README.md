# Alpha Tecnologia

Sistema integrado de assistência técnica e site institucional da Alpha Tecnologia, em Araçatuba, SP. Astro e Supabase atendem clientes, OS, preços configuráveis, portal, gestão empresarial e CRM; o institucional e suas fotografias reais foram preservados.

**Estado atual:** página institucional com endereço, horário, telefone, WhatsApp, Instagram, Facebook, e-mail e resumo de avaliações informados pela empresa. As avaliações abrem diretamente o Google Maps, sem API ou credenciais. O Hero usa o símbolo da águia; as fotos reais estão no carrossel, nos destaques e em Localização. Logo pequena final e domínio oficial ainda não foram fornecidos. Nenhum deploy foi realizado.

## Sistema de assistência

Blocos 2, 3 e 4 aprovados. Bloco 5 revisado na branch `bloco-5-publicacao`: [relatório, testes e homologação manual](docs/bloco-5-homologacao.md), [operação, custos e recuperação](docs/operacao-publicacao.md). Painel local: `http://localhost:4321/painel`. A publicação comercial definitiva permanece bloqueada pelas pendências registradas, inclusive plano Hobby da Vercel e proteção nativa contra senhas vazadas. A prévia protegida de homologação foi publicada após nova solicitação explícita do proprietário; veja o acesso abaixo. Nenhum custo, mensagem real ou substituição do site online foi autorizado por presunção. A [auditoria V4](docs/precificacao-v4-auditoria.md) permanece válida, com 140 propostas pendentes.

A Fase 1 acrescenta a área interna com Astro e Supabase. Consulte [Fundação do sistema de assistência](docs/fase-1-fundacao.md) para arquitetura, homologação, administração de acessos, testes e recuperação.

## Acesso online de homologação

- [Site de testes](https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app/)
- [Acesso dos funcionários](https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app/login)
- [Rastrear OS](https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app/acompanhar)

A prévia usa exclusivamente o Supabase de homologação e mantém a proteção de acesso da Vercel. Quando solicitado, entrar na conta Vercel proprietária; o login da Alpha usa a conta e a senha já cadastradas no sistema. Não é uma liberação comercial de produção. O endereço público anterior permanece inalterado.

## Princípios e stack

Simples agora, preparado para crescer depois. As prioridades, nesta ordem, são segurança, performance, acessibilidade, responsividade, SEO, manutenção simples, aparência profissional e facilidade de evolução. Leia [AGENTS.md](AGENTS.md) integralmente antes de qualquer alteração.

- Astro com TypeScript `strict`, componentes Astro e HTML semântico.
- CSS puro e JavaScript nativo somente quando necessário; preferência por páginas estáticas e mínimo código no navegador.
- Astro Assets/Image para futuras imagens locais.
- `@astrojs/vercel` configurado para publicação na Vercel e headers das páginas estáticas.
- `@astrojs/sitemap` para gerar sitemap quando houver domínio de produção.
- Vercel para hospedagem.
- Git e GitHub para versionamento.
- Astro Content Collections apenas na futura fase do catálogo.

Nenhuma dependência deve ser adicionada sem necessidade real. Uma nova dependência precisa ser justificada e autorizada antes da instalação.

## Requisitos e comandos

Use Node.js `22.12.0` ou superior e npm. Instale as dependências com `npm ci`. Scripts disponíveis:

```sh
npm run dev      # desenvolvimento local
npm run check    # verificação Astro e TypeScript
npm run build    # build de produção
node scripts/verify.mjs # verificações locais após o build
node scripts/monitor.mjs # sonda local de saúde
```

O adapter `@astrojs/vercel` não oferece `astro preview` local. Para verificar a saída de produção, use um Preview Deployment da Vercel; `npm run dev` serve para inspeção local durante o desenvolvimento.

## Estrutura

```text
src/
  assets/images/     brand, carousel, services, store, products e incoming; originais preservados
  components/        Header, Hero, DifferentialsBar e seções da página inicial
  layouts/           BaseLayout para HTML e SEO globais
  pages/             páginas estáticas, incluindo index.astro e 404.astro
  config/site.ts     dados conhecidos da empresa e campos desconhecidos vazios
  data/              serviços, destaques, fluxo, reviews manuais e fotos opcionais
  optional/google-places/  código inativo da antiga integração de avaliações
  types/reviews.ts   modelo normalizado preservado para uso futuro
  lib/whatsapp.ts    geração centralizada de links de WhatsApp
  styles/            tokens, estilos globais e utilitários
public/              arquivos sem transformação; contém robots.txt
```

## Design system

`src/styles/tokens.css` reúne a paleta Alpha, nomes semânticos de cor, spacing em rem, papéis tipográficos, largura do container, raio contido e durações de movimento. Os únicos tons novos são `--color-success` e `--color-error`. Para texto sobre superfícies escuras, use `--color-text-primary` ou `--color-text-secondary`; `--alpha-gray` fica reservado a detalhes e bordas de controles.

`src/styles/global.css` aplica um reset conservador, tipografia do sistema, headings responsivos, imagens fluidas, foco visível e redução de movimento. Não há `overflow-x: hidden`; futuros componentes devem corrigir a própria largura quando necessário.

`src/styles/utilities.css` oferece `.container` (até 80rem, com gutter fluido), `.text-display`, `.text-small`, `.text-eyebrow`, `.sr-only`, os detalhes opcionais `.technical-grid`, `.technical-frame` e `.technical-rule`, além de `.button-primary`, `.button-secondary` e `.button-text`. Use links para navegação e botões nativos para ações; `:disabled` se aplica a botões. Uma linha técnica isolada no HTML deve ser marcada como decorativa para tecnologias assistivas.

As quatro páginas institucionais permanecem estáticas; painel, portal, formulário e catálogo de serviços usam SSR. Não há rota de avaliações nem chamada à Places API no site publicado. O catálogo futuro seguirá `UI → serviço/repositório de produtos → fonte de dados`; Astro Content Collections entrará apenas nessa fase.

## Layout e navegação

`src/layouts/BaseLayout.astro` concentra HTML global, título e descrição padrão, Open Graph, canonical e imagem OG opcionais. URLs absolutas só são publicadas quando há domínio configurado ou uma URL absoluta fornecida. A página inicial usa esse layout sem repetir metadados.

`src/components/Header.astro` usa o nome textual da configuração central até existir uma logo real. Para incluí-la, importe o asset de `src/assets/images/brand/` em `src/data/brand.ts` e preencha `brandLogo`. O menu contém Início, Serviços, Destaques, Avaliações, Localização e Contato. No mobile, usa um botão com `aria-expanded` e `aria-controls`; Escape fecha e devolve o foco ao botão quando a navegação estava em uso. Selecionar um link também fecha o menu. Sem JavaScript, os links permanecem visíveis. O CTA chama `getWhatsAppUrl()`.

O CTA de orçamento do Hero abre um fluxo guiado quando há JavaScript e conserva o link direto ao WhatsApp como alternativa. O Hero monta as três peças de um controle ao rolar a página e mantém a vista explodida sem JavaScript ou com movimento reduzido. Os arquivos estão em `src/data/hero.ts`. O componente usa Astro Image com dimensões, variantes responsivas e carregamento prioritário. As âncoras `#servicos`, `#destaques`, `#avaliacoes`, `#localizacao` e `#contato` têm destino real. A página 404 usa o layout global.

### Scroll reveal

A página inicial usa um único `IntersectionObserver` com `data-reveal="up|left|right|fade"` e delays curtos. Cada elemento é observado somente até sua primeira entrada na viewport. Sem JavaScript ou com movimento reduzido, o conteúdo permanece visível. Em telas até 48rem, entradas laterais se tornam verticais para não criar overflow horizontal.

### Serviços prestados

`src/data/services.ts` reúne as seis categorias e as atividades informadas pela empresa, com tipos TypeScript. `ServicesSection.astro` as apresenta como HTML estático em uma lista de linhas técnicas. Cada categoria possui um link de orçamento que abre o fluxo guiado com equipamento pré-selecionado quando a associação é clara; sem JavaScript, o link abre o WhatsApp diretamente.

### Destaques da Alpha

`src/data/highlights.ts` reúne os quatro destaques informados, com título, descrição e foto real para cada um. Dobradiça, TMR e limpeza usam `src/assets/images/services/`; upgrade usa a imagem vertical de `incoming/` sem alterar o original. `HighlightsSection.astro` alterna fotografia e texto em telas largas. As duas fotos verticais usam enquadramento quadrado para preservar os assuntos principais sem distorção. Os CTAs de dobradiça, TMR e limpeza abrem o orçamento já na etapa do modelo; o destaque de upgrade começa pela escolha do equipamento.

### Orçamento guiado e perguntas frequentes

`src/data/quote.ts` define equipamentos, problemas e pré-seleções. `QuoteDialog.astro` usa `<dialog>` nativo para foco, ESC e bloqueio da página ao fundo. O modelo é opcional; `src/lib/whatsapp.ts` gera e codifica a mensagem final. Os links diretos de WhatsApp continuam disponíveis. Os CTAs principais possuem atributos `data-analytics-*` para medição futura, sem serviço de Analytics instalado.

`FaqSection.astro` apresenta seis respostas curtas em `<details>`/`<summary>` antes de Localização. Não há afirmação de diagnóstico ou orçamento gratuito.

### Motivos e fluxo de atendimento

`src/data/experience.ts` guarda os quatro motivos e as seis etapas fornecidos pela empresa. `WhyChooseSection.astro` usa uma lista numerada com divisórias; `HowItWorksSection.astro` organiza as etapas em grade no desktop e sequência vertical no celular. O espaçamento das etapas foi reduzido discretamente. O texto permanece em HTML estático.

### Fotos da empresa

`src/data/carousel.ts` contém a lista tipada `carouselPhotos`: celular, upgrade de notebook, limpeza de console, controle TMR, dobradiça de notebook e interior da loja. O componente usa Astro Image para processar essas fotos, com proporção visual 16:9 e espaço reservado para evitar mudança de layout. O placeholder técnico aparece apenas se a lista ficar vazia.

Os arquivos originais em `brand/`, `carousel/`, `services/`, `store/` e `incoming/` foram preservados. Alguns arquivos do carrossel têm extensão `.png` apesar de conteúdo JPEG; Astro os processa corretamente e publica variantes WebP. `incoming/notebook-upgrade-01.png` está em uso no destaque de upgrade e pode ser arquivado futuramente após uma decisão sobre organização dos originais.

`PhotoCarousel.astro` usa CSS Scroll Snap para toque e rolagem natural. Com uma foto, oculta os controles e não inicia autoplay; com duas ou mais, oferece botões, indicadores e navegação por teclado. O autoplay ocorre a cada 15 segundos e pausa em hover, foco, aba oculta ou preferência por movimento reduzido. Após interação, o temporizador recomeça. Não há biblioteca de carrossel.

### Avaliações do Google Maps

`GoogleReviews.astro` mostra a nota 5,0, cinco estrelas e 52 avaliações informadas pela empresa, lidas de `src/config/site.ts`. Esses números são uma referência manual e podem mudar; o botão abre os dados atuais em `googleMapsUrl`. Não usa JavaScript no navegador nem consulta API. `src/data/reviews.ts` define a estrutura de avaliações manuais verificadas, mas sua lista permanece vazia até haver textos reais.

O código da antiga integração foi preservado em `src/optional/google-places/reviews-route.ts`, `src/lib/google-reviews.ts` e `src/types/reviews.ts`. O logo de atribuição usado antes também está em `src/optional/google-places/`. Como não existe arquivo de rota em `src/pages/api/`, a integração não participa do site publicado. Reativá-la exigirá decisão explícita sobre custos, políticas aplicáveis e credenciais.

As páginas `/politica-de-privacidade` e `/termos-de-uso` descrevem os links externos e ainda precisam receber identificação jurídica, canais de contato e datas de atualização antes da publicação. O sistema utiliza Supabase; não há Redis.

### Localização e contato

`src/config/site.ts` concentra nome, endereço, horários informados, timezone `America/Sao_Paulo`, telefone visível, WhatsApp, Instagram, Facebook, e-mail, URL do Google Maps, nota e contagem de avaliações. A URL oficial do site permanece vazia até ser informada. `LocationSection.astro` apresenta endereço, telefone, horário e botões de rota e WhatsApp. O indicador usa `Intl.DateTimeFormat` no fuso da loja: mostra aberto/fechado de segunda a sábado e horário não informado no domingo. `mapEmbedUrl` está vazio: a área à direita mostra a foto real da recepção e um link externo, sem coordenadas fictícias nem iframe. Quando houver uma URL real de embed gratuito, ela poderá ser configurada e a CSP deverá permitir apenas a origem necessária.

`ContactSection.astro` mostra WhatsApp, Instagram, Facebook, e-mail e telefone com os SVGs locais. Não usa QR Code. O Footer usa os mesmos dados centrais. O CTA móvel de WhatsApp aparece após o Hero e se oculta junto ao Footer ou quando um botão existente ocupa a faixa inferior da tela.

## Domínio, sitemap e robots.txt

Ainda não foi informado um domínio oficial. Em builds na Vercel, `astro.config.mjs` usa `VERCEL_PROJECT_PRODUCTION_URL` para definir a URL pública e ativar o sitemap. Em builds locais sem essa variável, nenhum sitemap é gerado, evitando URLs inventadas. Antes da publicação, confirme canonical e sitemap no domínio definitivo e acrescente a URL absoluta do sitemap a `public/robots.txt`. O favicon usa `public/favicon.png`, cópia do original `favicon.png.png`. A imagem Open Graph padrão usa `public/og/alpha-tecnologia.png`, cópia sem alteração do banner 1200 × 630 em `src/assets/images/brand/`; a URL absoluta será emitida quando o domínio estiver configurado.

`BaseLayout.astro` inclui Open Graph, Twitter Card `summary_large_image` e JSON-LD LocalBusiness com endereço, telefone, e-mail, horários confirmados e perfis reais. Não publica avaliações no schema. Cada página possui título e descrição próprios ou usa os padrões da página inicial.

## Segurança e dados

O site atual não requer `GOOGLE_PLACES_API_KEY` nem `GOOGLE_PLACE_ID`. `.env.example` lista os nomes das variáveis do sistema, com valores vazios; `.env` e variantes locais continuam no `.gitignore` para futuras necessidades. Segredos nunca devem ser colocados em `public/`, código enviado ao navegador ou arquivos versionados, nem usar o prefixo `PUBLIC_`.

Não invente avaliações individuais, clientes, preços, garantias, estatísticas nem outros dados comerciais. Conteúdo ausente deve permanecer vazio, aparecer apenas como placeholder técnico durante o desenvolvimento ou ter sua seção omitida. Os links de WhatsApp devem passar por `src/lib/whatsapp.ts`, sem URLs repetidas nos componentes. Links externos com `target="_blank"` precisam de `rel="noopener noreferrer"`.

### Headers de segurança

- O Astro gera a **Content-Security-Policy** em `astro.config.mjs`; o adapter da Vercel a publica como header HTTP nas páginas prerenderizadas por meio de `staticHeaders: true`. A política permite recursos da própria origem, impede objetos, frames e incorporação do site (`frame-ancestors 'none'`) e não inclui `unsafe-eval` ou `unsafe-inline`.
- O Astro inclui hashes para scripts e estilos que ele próprio emitir. Isso permite o CSS inline gerado no build sem abrir `unsafe-inline`. O destaque de sintaxe Shiki foi desativado porque seus estilos inline não são compatíveis com essa política; o site não usa destaque de código.
- `vercel.json` aplica `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin` e `Permissions-Policy` que bloqueia câmera, microfone, geolocalização e pagamento. A CSP fica somente com o Astro, sem header duplicado no `vercel.json`.
- A Vercel já envia `Strict-Transport-Security` em HTTPS; o projeto não define outro valor. `X-Frame-Options` e `X-XSS-Protection` não são usados: o bloqueio de frames está em `frame-ancestors` da CSP.

Novos scripts, imagens externas, embeds e integrações devem receber permissões explícitas após revisão. A CSP oficial do Astro não é aplicada no servidor de desenvolvimento; valide por `npm run build` e por um Preview Deployment na Vercel.

### Auditoria de dependências

Em 22/09/2026, `npm audit` apontou três alertas altos na cadeia `@astrojs/vercel → @vercel/routing-utils → path-to-regexp@6.1.0`. O projeto passou a usar um `overrides` para `path-to-regexp@6.3.0`, versão já presente como dependência paralela do próprio `routing-utils`. Após a troca, `npm run check`, `npm run build` e `npm audit` passaram; a auditoria registrou **zero alertas**. Não foi usado `npm audit fix --force`.

## Preparação para Vercel

O fluxo previsto é **GitHub → Preview Deployment na Vercel → Production**. O remoto GitHub do projeto é [heroni99/Site-alpha-tecnologia](https://github.com/heroni99/Site-alpha-tecnologia). A conexão com a Vercel e o deploy ainda estão pendentes. Nenhuma variável do Google Places é necessária. Google Maps e Instagram estão em `src/config/site.ts`. A página inicial é prerenderizada.

### PENDÊNCIAS PARA PRODUÇÃO

- Domínio oficial e verificação do canonical, sitemap e `robots.txt`.
- Completar e revisar as páginas de Termos de Uso e Política de Privacidade antes da publicação.
- URL de embed real do mapa, se a empresa desejar um iframe; revisar CSP antes de ativá-lo.
- Logo pequena final. Confirmar se o favicon e o banner Open Graph fornecidos são as artes definitivas.
- Conexão com a Vercel.

### Checklist antes do deploy de produção

- [ ] Validar Header, menu mobile, Hero, links de WhatsApp e CTA final.
- [ ] Validar carrossel com fotos reais, serviços e destaques com suas fotos.
- [ ] Confirmar nota e contagem de avaliações com o Google antes da publicação; validar o botão que abre o Google Maps configurado.
- [ ] Validar endereço, horário, rota, WhatsApp, Instagram, Facebook, e-mail e telefone.
- [ ] Revisar mobile, teclado, foco visível, movimento reduzido, página 404 e console do navegador.
- [ ] Confirmar favicon final, title, description, canonical, Open Graph, JSON-LD, sitemap e robots.txt.
- [ ] Conferir CSP, headers de segurança, ausência de `/api/reviews` e ausência de segredos no Git.
- [ ] Executar `npm run check`, `npm run build` e `npm audit` no commit que será publicado.
- [ ] Revisar primeiro o Preview Deployment; publicar em Production somente após autorização.

Cada nova tarefa deve começar pela leitura de [AGENTS.md](AGENTS.md). Não avance automaticamente para catálogo ou outra fase sem pedido explícito.
