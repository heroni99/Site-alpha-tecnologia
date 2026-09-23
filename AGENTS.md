# Regras permanentes — Alpha Tecnologia

Leia este arquivo **antes de qualquer alteração** no projeto. Ele rege todas as próximas fases. Siga também as instruções específicas da tarefa atual; avance entre fases somente quando o pedido autorizar isso explicitamente.

## 1. Projeto e direção

- **Nome:** Alpha Tecnologia.
- **Tipo:** site institucional de assistência técnica em Araçatuba, SP.
- **Objetivo atual:** apresentar a empresa e seus serviços e gerar contatos pelo WhatsApp.
- **Evolução prevista:** adicionar um catálogo de produtos sem reconstruir o site.
- **Hospedagem:** Vercel. **Versionamento:** Git e GitHub.
- **Princípio:** simples agora, preparado para crescer depois. Evite complexidade prematura.
- **Ordem de prioridade:** segurança, performance, acessibilidade, responsividade, SEO, manutenção simples, aparência profissional e facilidade de trabalho em futuras tarefas.

## 2. Stack e dependências

Use Astro, TypeScript em modo `strict`, HTML semântico em componentes Astro, CSS puro e JavaScript nativo somente quando realmente necessário. Priorize páginas estáticas. Use Astro Assets/Image para imagens locais e `@astrojs/sitemap` quando o projeto for configurado. Reserve `@astrojs/vercel` para funcionalidades on-demand/server. Use Astro Content Collections somente quando o catálogo for criado.

Não adote nesta fase React, Vue, Svelte, Next.js, Tailwind, Bootstrap, jQuery, Axios, Swiper, Supabase, Firebase, banco de dados, CMS, autenticação, painel administrativo, Redux, Zustand, GraphQL, Docker, bibliotecas de animação ou bibliotecas de ícones pesadas.

Não adicione dependências sem necessidade real. Se uma nova dependência parecer necessária, **não a instale imediatamente**: explique a necessidade e aguarde autorização.

## 3. Identidade visual e conteúdo

Tokens de cor:

```css
--alpha-black: #050505;
--alpha-black-soft: #101010;
--alpha-surface: #151515;
--alpha-orange: #FB7401;
--alpha-orange-hover: #FF8A00;
--alpha-white: #FFFFFF;
--alpha-gray-light: #B7B7B7;
--alpha-gray: #747474;
--alpha-border: #292929;
```

- Composição aproximada: 80% preto, branco e cinza; 20% laranja. Use laranja sobretudo em CTA, pequenos detalhes, ícones, linhas, estados ativos, foco, hover e pequenos destaques. Evite grandes áreas laranja sem justificativa.
- A aparência deve remeter a tecnologia, hardware, eletrônica, informática, manutenção técnica e games de forma discreta. São adequados circuitos sutis, elementos geométricos pequenos, divisórias técnicas, grids discretos, detalhes angulares, microtexturas em CSS e brilhos laranja muito sutis.
- Evite neon excessivo, RGB, visual cyberpunk, gradientes e sombras em excesso, 3D chamativo, partículas, textos flutuantes, animações constantes, emojis, aparência infantil, template SaaS ou aparência típica de site gerado por IA. O resultado deve parecer uma assistência técnica real.
- Priorize fontes do sistema com stack semelhante a `Inter, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif`. Não importe Google Fonts nesta fase. Mantenha hierarquia tipográfica clara.
- Use os tokens semânticos de `src/styles/tokens.css` e os estilos reutilizáveis de `src/styles/utilities.css` nas próximas fases. Preserve foco visível, áreas de toque adequadas e contraste; não use `--alpha-gray` para texto corrido sobre fundo escuro.
- **Não invente** avaliações, clientes, preços, quantidade de serviços, anos de empresa, endereço, Instagram, estatísticas, número de reparos, certificações, garantias específicas ou informações comerciais. Quando faltar um dado, use string vazia ou placeholder técnico no desenvolvimento, ou oculte a seção. Nunca crie prova social falsa.

## 4. Segurança obrigatória

- Nunca coloque chaves de API em código client-side, segredos em arquivos versionados, em `public/` ou em arquivos Astro enviados ao navegador. Segredos devem existir somente em variáveis de ambiente server-side; nunca use prefixo `PUBLIC_` para segredos.
- Mantenha `.env` no `.gitignore`. Mantenha `.env.example` somente com nomes das variáveis e valores vazios, sem segredos. Atualize o exemplo quando uma variável for introduzida.
- Nunca use `dangerouslySetInnerHTML` com conteúdo externo, injete HTML externo sem sanitização, execute conteúdo fornecido por usuário, use `eval()`, `new Function()` ou `document.write()`, ou interpole entrada do usuário em HTML.
- Não crie CORS aberto sem necessidade nem use `Access-Control-Allow-Origin: *` sem justificativa.
- Não registre segredos em logs nem exponha erros internos detalhados a visitantes. Valide dados de APIs externas antes de usar. Revise dependências desconhecidas antes de propor sua adoção.
- Não faça alterações destrutivas sem autorização. Nunca execute `npm audit fix --force` automaticamente.
- Todo link externo com `target="_blank"` deve usar `rel="noopener noreferrer"`. Revise as diretivas da CSP quando novas integrações ou recursos de navegador forem adicionados; permita apenas as origens necessárias.
- Preserve a CSP oficial do Astro e verifique o header final nas páginas prerenderizadas e nas futuras páginas HTML on-demand. Não duplique a CSP em `vercel.json`. Mantenha os demais headers de segurança da Vercel coerentes com a política do Astro.

## 5. WhatsApp e dados futuros

- Centralize toda a lógica de WhatsApp. Número atual: `5518998127012`. Mensagem geral: `Olá! Vim pelo site da Alpha Tecnologia e gostaria de informações sobre um serviço.`
- Use `src/lib/whatsapp.ts` para gerar links gerais e específicos por serviço. Não repita URLs completas de WhatsApp nos componentes.
- Não implemente o catálogo agora. Quando solicitado, use Astro Content Collections, schema tipado, camada de dados isolada e componentes independentes da fonte. Fluxo conceitual: `UI → product service/repository → fonte de dados`. A fonte poderá ser JSON/Content Collection inicialmente e API/banco de dados futuramente; a UI não deve depender da implementação da fonte.
- Nesta fase, a seção de avaliações usa somente `googleMapsUrl` de `src/config/site.ts` para abrir o Google Maps. Não faça chamadas à Places API nem exija chave ou Place ID em produção. O código antigo da integração fica isolado para eventual revisão futura; não o reative sem pedido explícito.

## 6. Imagens e arquivos públicos

- Guarde fotos reais preferencialmente em `src/assets/images/`, separadas em `brand/`, `carousel/`, `services/`, `store/` e `products/` quando essas categorias existirem.
- Use os recursos oficiais de imagem do Astro quando possível. Reserve `public/` aos arquivos que precisam ser servidos sem transformação, como favicon, `robots.txt` e manifest.
- Não crie imagens fictícias da empresa.

## 7. Acessibilidade, performance e SEO

- Use HTML semântico, headings hierárquicos, navegação por teclado, foco visível, contraste adequado, `alt` apropriado, botões reais para ações, links reais para navegação e áreas de toque adequadas no celular. Use ARIA somente quando necessário e respeite `prefers-reduced-motion`.
- Mantenha JavaScript mínimo, sem hydration desnecessária nem framework frontend. Use imagens responsivas com dimensões explícitas e lazy loading quando adequado; evite layout shift, CSS excessivo e scripts de terceiros desnecessários.
- Prepare a arquitetura para `title`, meta description, canonical, Open Graph, sitemap, `robots.txt`, favicon, JSON-LD LocalBusiness e futuras páginas de serviços e produtos. Não publique schema com avaliações falsas nem dados comerciais desconhecidos.

## 8. Fluxo de trabalho por fase

1. Leia este `AGENTS.md` antes de editar.
2. Confirme o escopo da fase e preserve a arquitetura simples. Não implemente funcionalidades de fases futuras por antecipação.
3. Após cada fase de implementação, execute a verificação TypeScript/Astro e o build de produção; corrija erros e examine warnings relevantes.
4. Revise o console quando houver interface executável, os arquivos modificados e a ausência de segredos versionados.
5. Relate o que mudou, o que foi verificado e eventuais limites. Pare ao concluir o escopo solicitado.

**As fases 0–18 estão documentadas no README.** Em novas tarefas, implemente apenas o escopo solicitado. Não antecipe o catálogo ou outras funcionalidades futuras.
