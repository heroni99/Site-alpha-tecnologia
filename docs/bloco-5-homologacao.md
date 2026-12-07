# Bloco 5 — revisão e homologação geral

Data: 07/12/2026, America/Sao_Paulo. Branch `bloco-5-publicacao`, baseada em `2eb82d5` de `bloco-4-atendimento`, aprovado pelo proprietário. Ambiente utilizado: **Alpha Tecnologia Homologação**, referência `zkgxlxxhqayfuikmwxwl`. Nenhuma operação de teste foi dirigida ao projeto original.

## Resultado e limites de liberação

A revisão interna e os cenários descritos abaixo passaram. O sistema permanece disponível localmente para a última homologação. **Isso não representa liberação irrestrita para produção**: existem bloqueios externos de segurança, hospedagem, identidade jurídica e recuperação completa. Os controles estão enumerados em `release-gates.json`; `scripts/preflight.mjs` retorna falha enquanto qualquer requisito estiver pendente. Não marcar esses requisitos como concluídos apenas para liberar um deploy.

Durante a execução, Nicolas também autorizou preparar a publicação na Vercel após a revisão. O acesso ao conector foi autorizado novamente. Existe o projeto `alphatecnologia`, equipe `heroni99s-projects`, Node 24.x, com uma publicação institucional anterior e proteção Vercel Authentication. A interface autenticada confirmou o plano **Hobby**, incompatível com operação comercial conforme os termos consultados. Nenhuma assinatura foi alterada e a publicação existente foi preservada. Posteriormente, por nova solicitação expressa de enviar a branch e disponibilizar acesso, foi criado Preview protegido, restrito à homologação. A operação comercial de produção continua pendente da escolha de hospedagem compatível e dos bloqueios de segurança.

## Funcionalidades preservadas e revistas

| Área | Cobertura |
| --- | --- |
| Fundação | Login, cookies HttpOnly, recuperação, MFA TOTP, revogação e permissões |
| Clientes e equipamentos | Cadastro, pesquisa, perfis, categorias, campos, vínculo entre cliente/equipamento/OS |
| OS | Recebimento idempotente, andamento, técnico, checklist, fotos privadas, comprovantes e documentos |
| Comercial | Diagnóstico versionado, metodologias de cálculo, orçamento congelado, estimativa, taxas e autorização |
| Portal | Link individual, QR, número + código, aprovação, segunda decisão recusada, fotos selecionadas e revogação |
| Gestão | Fornecedores, compras, estoque, reserva/consumo/devolução, financeiro, caixa e estornos |
| Pós-serviço | Entrega identificada, política de garantia congelada, retorno vinculado e indicadores |
| Atendimento | CRM, funil, responsáveis, notas, filtros, repescagem, consentimentos, opt-out e mensagens simuladas |
| Site | Institucional, formulários/UTM, catálogo controlado e encaminhamento do portal ao CRM |

Não foram acrescentados envios reais, integração bancária, emissão fiscal, Pixel/CAPI, número WhatsApp, Chatwoot, n8n ou modelo de IA externo. Esses limites pertencem à arquitetura aprovada do Bloco 4, e não a uma integração que falhou durante este bloco.

## Problemas encontrados e corrigidos

- `tar@7.5.24`: atualização controlada e restrita à dependência de `@mapbox/node-pre-gyp` para `tar@8.1.4`; lockfile atualizado, sem `audit fix --force`. Auditoria completa e de produção: zero vulnerabilidades conhecidas na consulta realizada. NFT e build real testados.
- O consumidor NFT usa apenas localização de binários e não carrega `tar`. **A CLI de empacotar/instalar binários de node-pre-gyp não é suportada por este override**: tar 8 remove callbacks/streams antigos. Ela não é executada pelo projeto. `tests/build-dependencies.cjs` rejeita seu carregamento e confirma que o artefato da função não contém tar. Reavaliar o override se novas dependências nativas ou scripts de instalação forem introduzidos; não reutilizá-lo indiscriminadamente em outros projetos.
- Corpos POST passam a ter limite efetivo de bytes, inclusive sem Content-Length, e prazo de leitura; métodos não previstos são recusados. Fotografias conservam seu limite específico de 3 MB.
- Tentativas de MFA recebem limitação adicional no servidor. A configuração do autenticador pode ser aberta mesmo com a exigência temporariamente desligada na homologação.
- Produção recusa configuração apontando ao Supabase de homologação, origem HTTP/local ou webhook de teste habilitado. O painel também recusa produção com MFA de proprietários desabilitado no banco.
- Falhas inesperadas recebem resposta genérica e referência de atendimento. Log estruturado contém somente referência aleatória, área e status; não registra corpo, query string, cookie, senha ou e-mail.
- Paginação do CRM agora usa data e UUID, evitando perder registros criados no mesmo instante. Testado com 102 atendimentos e páginas de 100 + 2.
- Link do CRM no painel respeita a permissão efetiva. Estados e finalidades das mensagens são apresentados em português. Tabelas de CRM podem receber foco para rolagem por teclado; formulários e textos longos respeitam a largura disponível.
- Termos e privacidade deixaram de afirmar que não existe formulário/banco. Descrevem o comportamento efetivo de CRM, portal, cookies e medição local; identificação jurídica e retenção continuam dependentes do proprietário.
- Nova tela **Painel → Segurança e preparação para publicação**, com verificações reais do banco e pendências visíveis. O ambiente de homologação é identificado no cabeçalho.
- `/saude` verifica o acesso mínimo ao banco sem revelar dados. Cache em memória de 30 segundos, uma consulta compartilhada por instância e timeout de 4 segundos. Endpoint e integrações excluídos do sitemap.
- Scripts de recebimento/portal usam `localhost:4321` por padrão, removendo a referência de teste antiga a 4317.

## Segurança do banco

As 78 tabelas da aplicação estão no schema privado, com RLS habilitado e sem grants diretos para `anon`, `authenticated` ou `PUBLIC`. Não há políticas permissivas de tabela; o acesso ocorre pelos gateways revisados. Os RPC públicos da aplicação são SECURITY INVOKER, com search_path vazio e execução anônima revogada. Os helpers SECURITY DEFINER permanecem privados e validam autorização; os gateways públicos de portal, lead, limites e saúde são exclusivos do servidor/service_role.

Os testes de perfis cobrem proprietário, atendente, técnico atribuído, técnico de outra OS, usuário sem acesso, acesso revogado e anônimo. O bucket de fotografias permanece privado. Token do portal: 32 bytes aleatórios, digest no banco, troca do fragmento por cookie HttpOnly assinado e duração limitada; código adicional vinculado ao número da OS; consulta sujeita a limites e revogação.

Um teste automático confirma RLS, ausência de grants, invoker/search_path e restrição de endpoints. Isso não substitui auditoria independente nem representa garantia de inexistência de vulnerabilidades.

## Testes executados

| Verificação | Resultado |
| --- | --- |
| 26 suítes SQL dos blocos anteriores no Supabase real | Passaram, transações com rollback |
| `release_workflow.sql` | Recebimento → diagnóstico → orçamento → aceite do portal → manutenção/testes → pronto → faturamento/pagamento → entrega → garantia/retorno; passou sem atalhos de status |
| `release_security.sql` | RLS/grants/gateways/bucket/V4/perfis; passou |
| `release_recovery.sql` | Snapshot e restauração de cliente/equipamento/OS/checklist/eventos fictícios no schema real, mais rollback de falha; passou |
| HTTP real: business, CRM, recebimento e tracking | Login, estoque, fornecedores, caixa, pagamentos, desconto/estorno, lead/UTM, idempotência, CSRF, consentimento, opt-out, portal/QR, fotos, comprovante e revogação; passaram |
| Concorrência HTTP/RPC real | Cinco solicitações com a mesma chave geram uma operação; payload diferente é recusado; quatro consumos concorrentes não tornam estoque negativo; duas liquidações concorrentes não ultrapassam o saldo |
| Autenticação real descartável | Token gerado sem enviar e-mail, definição de senha pela tela real, reutilização recusada, login, revogação da sessão anterior, MFA com código inválido recusado e TOTP válido elevando a AAL2 |
| Storage real | Upload/download privado, anônimo e URL pública recusados; arquivo removido |
| SSR de produção com serviço simulado | CSP, cookies, CSRF, login, bloqueio/revogação, logout e recuperação; passou |
| Comunicações | Assinatura/challenge, BSUID, sandbox, consentimento, assistente restrito a preços publicados, horário e pausa; passou, sem envio |
| Requisições | Limites com/sem tamanho declarado, stream excedente, timeout e configuração insegura de produção; passaram |
| Interface | 20 telas em 390, 768 e 1366 px: sem overflow horizontal, um H1 e campos com rótulos. Formulário financeiro expandido em celular também conferido; sem erros de console na amostra |
| Astro/TypeScript | 119 arquivos, zero erros, avisos ou sugestões |
| Build | Passou; quatro páginas institucionais prerenderizadas e 67 imagens otimizadas preservadas |
| npm audit / omit=dev | Zero vulnerabilidades na consulta do Bloco 5 |
| Segredos | Chave carregada sem exibição, zero ocorrências no código versionável/estáticos, `.env.local` ignorado e `.env.example` com valores vazios |
| Migrações | 47 arquivos locais mapeados às 47 aplicações na homologação, com hashes normalizados e checagem de integridade |

O teste de restauração de registros é **parcial**. Não foi realizado pg_dump + restauração integral de Auth, Storage e banco em outro projeto; faltam cliente PostgreSQL/credencial de conexão e destino de recuperação aprovado. Não confundir esse ensaio com backup completo recuperável. Não houve teste de carga sustentada ou dispositivos físicos; as larguras foram simuladas no navegador.

As falhas iniciais dos ensaios foram corrigidas: campo técnico deve usar `identified`; restauração precisa substituir o checklist que o trigger recria; escape de delimitador SQL no gerador local foi corrigido antes da migration efetiva. Nenhuma dessas tentativas deixou registros parciais.

## Dados fictícios e preços

Clientes, OS, CRM, estoque, títulos, fotografias e conta descartável desta rodada foram removidos por identificação exata, em homologação. Contagens finais dessas tabelas operacionais: zero. Seis contas históricas `example.invalid` já estavam inativas antes do bloco e continuam sem acesso; seus vínculos de auditoria foram preservados. Não serão copiadas para produção.

A V4 foi consultada novamente, somente leitura: aba `Final para Nicolas e Pedro`, A1:F160, modificação `2026-12-07T05:50:54.615Z`, cabeçalho da terceira coluna `Como é calculado`. Essa é a mesma revisão das explicações já preservada no Bloco 4; nenhuma reimportação foi necessária. Permanecem **140 propostas V4 pendentes**, além das 138 referências históricas. RAM/SSD (linha 32) e bandeja SIM (147) continuam sinalizados. Nenhum preço, regra aprovada ou orçamento anterior foi alterado.

## Pendências que impedem produção irrestrita

1. **Senhas vazadas:** o advisor continua com um aviso. A proteção nativa do Supabase só existe em Pro ou superior. Nenhum plano foi alterado. Não foi instalada consulta externa alternativa nem apresentada uma lista local simples como proteção equivalente. Resolver com decisão expressa de plano/arquitetura antes da produção. [Documentação oficial](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).
2. **MFA:** a política da homologação continua `false`, conforme solicitação anterior de acesso simples. A implementação TOTP foi testada, mas Nicolas precisa cadastrar seu próprio autenticador e a política de produção deve ser `true`. Não foi alterada sua senha nem configurado um fator em seu nome. Pedro permanece pendente de e-mail/autorização.
3. **Vercel:** confirmar plano e condições comerciais antes de operação real. A autorização de publicação não autoriza assinatura paga. Não presumir que o plano Hobby é apropriado a uma empresa.
4. **Domínio/origens:** definir origem HTTPS oficial e redirects exatos; não copiar localhost para o ambiente online. Domínio próprio não é exigido tecnicamente para uma prévia Vercel HTTPS.
5. **Resend:** falta domínio de envio verificado; `onboarding@resend.dev` limita entrega ao destinatário permitido. Não houve envio de mensagens reais neste bloco. Rever Site URL, allowlist e templates no ambiente de destino antes de habilitar convites/recuperação online.
6. **Backup:** definir operador, chave de criptografia, cópia externa, retenção e executar restauração integral em destino isolado. Backup de banco não inclui bytes dos arquivos do Storage.
7. **Jurídico/operacional:** identificação jurídica, canal de privacidade, retenção, políticas comerciais e confirmação das avaliações exibidas. Não foram inventados dados para preencher essas decisões.
8. **Monitoramento:** endpoint, logs sanitizados e sonda local preparados; agendamento e destinatário de alertas não foram conectados. São necessários antes da operação dependente do sistema.

As integrações externas não conectadas permanecem desabilitadas. Assistente continua sem envio e sem preços inventados. Limite contratual de parcelas é uma informação do método de pagamento; contas avulsas são parceladas independentemente da forma de liquidação. O livro-caixa registra fatos e pode indicar saldo inconsistente; não substitui conferência física. Regras adicionais de bloqueio comercial exigem definição própria, sem reescrever o histórico.

## Última homologação manual

Usar somente dados fictícios nesta etapa e a conta proprietária existente. Não enviar sua senha ou chave do autenticador ao chat.

- [ ] Abrir `/painel/prontidao` e conferir cada pendência.
- [ ] Cadastrar cliente/equipamento, receber OS, preencher checklist, anexar foto e emitir comprovante.
- [ ] Atribuir técnico, registrar diagnóstico e montar orçamento com regra já aprovada; emitir nova versão e conferir termos.
- [ ] Em janela sem sessão da equipe, acessar QR/link e número + código; aprovar itens, conferir foto/documento liberado e testar revogação.
- [ ] Registrar compra/entrada, reservar e consumir peça para a OS, devolver consumo e verificar saldo.
- [ ] Registrar pagamento parcial, desconto autorizado, estorno e fechamento do caixa; conferir indicadores e competência versus caixa.
- [ ] Concluir reparo/testes, entregar com identidade conferida e registrar retorno em garantia ligado ao mesmo equipamento.
- [ ] Conferir funil, observações privadas, repescagem e opt-out; simular comunicação sem enviar.
- [ ] Conferir catálogo e formulário no celular; nenhum custo, fornecedor ou margem deve aparecer publicamente.
- [ ] Revisar as 140 propostas pendentes, principalmente RAM/SSD e bandeja SIM, sem aprovar em lote.
- [ ] Preparar seu autenticador e planejar recuperação administrativa; aprovar as decisões externas listadas acima.

Procedimentos de implantação, custos, backup e incidente: [operação e publicação](operacao-publicacao.md). A liberação online deve registrar exatamente o ambiente, commit e banco utilizados.

## Conferência dos links de entrada

Após o relato de ausência dos acessos em `alphatecnologia.vercel.app`, o histórico da Vercel confirmou que a produção ainda usa o commit inicial `29464e8` da branch main. A versão dos blocos implementados não foi implantada. No código atual, o menu passou a identificar explicitamente **Rastrear OS**, e o rodapé oferece **Rastrear ordem de serviço** e **Acesso dos funcionários** (`/login`). O link para login não existia no rodapé; sua inclusão facilita encontrar o acesso, sem alterar autenticação ou permissões. Os bloqueios de implantação permanecem registrados; não se trata de cache do navegador.

## Publicação da prévia protegida

Branch enviada ao GitHub: [bloco-5-publicacao](https://github.com/heroni99/Site-alpha-tecnologia/tree/bloco-5-publicacao). Artefato de aplicação inicial: commit a274ec8, deployment dpl_3GvBtsEPG7iyukUjg29pG3dYxaND, estado READY, target Preview. O alias estável acompanha os próximos commits desta branch.

Acesso: [homologação online](https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app/), [funcionários](https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app/login), [rastreio](https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app/acompanhar). Vercel Authentication mantido; não compartilhar links temporários de bypass.

Variáveis do Supabase configuradas como sensíveis somente no target Preview e na branch de homologação. STAFF_APP_ORIGIN aponta ao alias estável; webhook WhatsApp desabilitado. Nenhuma variável de Production foi alterada.

Verificações remotas: /saude, /login, /acompanhar e página inicial retornaram 200; banco respondeu ok; menu Rastrear OS e rodapé Acesso dos funcionários conferidos em navegador autenticado na Vercel; chave administrativa ausente no HTML público conferido. O login com a senha pessoal do proprietário fica a cargo dele; não foi solicitada nem inserida sua senha.

Supabase de homologação: acrescentado somente o redirect exato https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app/acesso/senha, sem wildcard e preservando localhost. Templates de convite/recuperação foram corrigidos para remover prefixo padrão em inglês e HTML anterior incompleto; usam RedirectTo e TokenHash, com tipo invite/recovery. Nenhum e-mail foi enviado. SMTP continua sujeito à restrição de destinatários do domínio Resend de testes.

A publicação comercial definitiva e todos os bloqueios do relatório continuam pendentes. Não usar dados reais de clientes nesta prévia.

## Recebimento e organização da ordem

Abra **Nova ordem de serviço** no painel. Pesquise um cliente existente ou use **Cadastrar e receber equipamento**. Após registrar um console, use **Abrir e receber outro equipamento** para cadastrar o controle com o mesmo cliente. Cada equipamento recebe sua própria ordem e pode ter prazo e retirada independentes.

Na tela da ordem, confira os atalhos de equipamento, cliente e valores. Em **Comprovante de recebimento**, imprima a via com o acompanhamento habilitado e leia o QR Code no celular. Confirme que o portal exibe o número e o status da ordem impressa. Na prévia protegida, o navegador do celular precisa de acesso ao ambiente de homologação da Vercel.

O recebimento sequencial usa uma OS por equipamento. O recebimento de vários equipamentos em uma única OS, a captura externa de evidências, os recados e a aprovação independente de adicionais seguem como etapas de implementação.
