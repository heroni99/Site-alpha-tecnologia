# Bloco 4 — CRM, WhatsApp e site

Autorizado após homologação manual do Bloco 3 pelo Nicolas, em 07/12/2026. Branch `bloco-4-atendimento`, baseada em `4f66715`. Fases originais: 8 (atendimento/CRM/mensagens/automações), 9 (catálogo e conteúdo/site). Fase 10/Bloco 5 e produção não autorizados.

## Decisões de arquitetura

Alpha é a fonte de clientes, OS, orçamentos, consentimentos e fila de mensagens. Não duplicar regras comerciais em n8n ou Chatwoot. Chatwoot poderá ser uma caixa de entrada para operadores; n8n poderá consumir eventos idempotentes da Alpha. Não foram contratados, instalados, conectados nem enviadas mensagens. A Cloud API oficial será o transporte futuro. Em homologação, mensagens possuem estado `simulated`, nunca `sent`; o adaptador não possui rotina de envio real. Sem conexão do número comercial.

Referências oficiais consultadas: [Meta: plataforma](https://developers.facebook.com/documentation/business-messaging/whatsapp/about-the-platform), [webhooks](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/overview), [templates e janela de atendimento](https://developers.facebook.com/documentation/business-messaging/whatsapp/templates/overview), [Chatwoot](https://www.chatwoot.com/hc/user-guide/articles/1677832735-how-to-setup-a-whats_app-channel), [n8n: trigger e webhook único por app](https://docs.n8n.io/integrations/builtin/trigger-nodes/n8n-nodes-base.whatsapptrigger/). Uma eventual integração deve escolher um único receptor dos webhooks Meta e distribuir eventos internamente, sem concorrência de assinaturas. Templates locais não significam aprovação pela Meta. Fora da janela de atendimento, somente templates aprovados pela Meta; custos/regras precisam ser revalidados antes da futura autorização de uso real.

## Revisão inicial

AGENTS, README, STATUS, PLANS, migrations e documentação dos blocos anteriores relidos. Git inicialmente limpo. Astro check inicial: 99 arquivos sem diagnósticos. Nenhuma dependência nova necessária. Preservadas RLS privada, autorização por sessão, auditoria e dispensa temporária de MFA somente em homologação. Pendências anteriores: tar transitivo no build, proteção de senhas vazadas, domínio Resend e preparação de backups/produção. Pedro permanece sem nova conta nesta etapa.

## Fase 8 — CRM, mensagens e automações

CRM com funil editável, etiquetas, busca/origem, atribuição, repescagem, notas imutáveis, vínculos consistentes e conversão por origem (etapa atual). Mensagens são rascunhos versionados por evento, com simulação bloqueada sem consentimento, histórico de consentimento e opt-out. Triggers de status/orçamento apenas preparam rascunhos, sem envio. Custos e margens não fazem parte das mensagens. Scripts SQL usam fixtures fictícias e rollback.

`/painel/crm` centraliza os atendimentos e exibe histórico, mensagens, consentimentos e dados UTM. A lista tem 100 registros por página, com busca, etapa, responsável, pendência de aprovação e repescagem aplicados no servidor. Ligações de cliente/equipamento/OS/orçamento são verificadas no banco; vínculos conflitantes são recusados. Ao abrir uma ficha, os demais atendimentos do mesmo cliente ficam acessíveis conforme as permissões. Notas e eventos são imutáveis pela API. A configuração não permite desativar a última etapa ativa. A paginação usa data de criação; para importações em massa com timestamps idênticos, evoluir para cursor composto antes de adotar importação em lote (não implementada neste bloco).

Permissões: `crm.read` (atribuídos, criados pelo operador e fila sem responsável), `crm.read_all`, `crm.manage`, `messages.compose`; o atendente recebe consulta/gestão/preparação com isolamento por atendimento. Proprietários mantêm acesso completo. Consulta de clientes e OS continua sujeita às permissões existentes. As métricas do CRM usam somente registros visíveis; não equivalem ao faturamento financeiro. Há agrupamento por origem física e por origem/mídia/campanha UTM. Conversão significa etapa comercial atual marcada como convertida.

Os templates versionados cobrem orçamento, andamento, pronto, repescagem e pós-venda. Variáveis permitidas são nome, número da OS, status público, total do orçamento e acesso ao portal. Observações internas, custo, fornecedor e margem não são interpolados. Alterações de status e emissão de orçamento geram candidatos deduplicados, congelando o contexto e a versão de template. Repescagens agendadas são preparadas por ação explícita do proprietário, uma vez por atendimento/data; não há cron, disparo autônomo ou infraestrutura contratada.

Consentimento é separado em utilidade, marketing e todas as comunicações, com evidência e histórico. O opt-out por SAIR/PARAR/STOP/CANCELAR bloqueia a próxima simulação. A decisão é consultada também por telefone/cliente compartilhado entre atendimentos, evitando contornar o opt-out abrindo outra ficha. Uma nova autorização explícita deve ter evidência registrada. Revisão de finalidade dos templates preserva a categoria anterior por padrão.

### Transporte oficial preparado

`/integracoes/whatsapp` permanece desabilitado (HTTP 503). As quatro variáveis novas estão vazias no `.env.example`: `WHATSAPP_TEST_WEBHOOK_ENABLED`, `WHATSAPP_TEST_PHONE_NUMBER_ID`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN`. Nenhum valor foi configurado ou exposto. Uma futura validação autorizada usa exclusivamente um app/número **de teste**, verificação de challenge, HMAC SHA-256 em comparação constante, assinatura antes de parse, limite de corpo de 64 KB e allowlist do identificador do número de teste.

O parser preserva BSUID quando a Meta não fornece telefone. Eventos recebidos/status/falhas são deduplicados por identidade do evento e registrados no schema privado; remetente desconhecido cria uma ficha de teste em fila, sem inventar identidade de cliente ou conceder consentimento. Conteúdo não textual solicita revisão humana; não há download automático de mídia. Templates locais e o construtor puro de payload não representam aprovação pela Meta. **Não há implementação de transporte de envio real neste bloco.**

### Assistente preparado

`/painel/assistente` gera uma sugestão determinística, sem LLM, custo de API ou envio. Consulta apenas a projeção do catálogo comercial publicado/vigente. Um preço ausente ou variável não é estimado. Prazos, disponibilidade, garantia, reclamações e perguntas sem informação confirmada são encaminhados ao humano; análise exige confirmação da categoria/taxa/autorização e não é confundida com preço do reparo. As respostas conduzem a visita presencial ou retirada combinada, sem prometer logística, custo ou prazo.

O horário configurável usa São Paulo: segunda a sexta e sábado; domingo fechado. Fora do horário, retorna a mensagem configurada e pausa o atendimento para humano. Globalmente vem desabilitado; cada ficha vem em controle humano. A transferência registra evento e muda o controle da ficha para humano. Um futuro provedor generativo deve consumir esse mesmo contrato limitado, sem acesso a tabelas administrativas ou ferramentas de escrita.

## Fase 9 — site, catálogo e portal

O institucional continua estático com seus serviços, imagens, links, contatos e recursos anteriores. Foram acrescentados links para catálogo e acompanhamento e um CTA de formulário, sem substituir os contatos existentes. `/contato` e `/servicos` são SSR para refletir configurações administrativas sem deploy. `/painel/site-conteudo` edita introdução, avisos, título e versões de publicação dos novos módulos. O conteúdo institucional anterior permanece preservado.

O formulário usa Origin same-origin, corpo limitado a 12 KB, honeypot, nonce UUID com HMAC e validade de 30 minutos, rate limit por IP/telefone e deduplicação no banco. Registra uma solicitação em fila; não mescla automaticamente com cliente existente só por telefone. O consentimento para responder é obrigatório; marketing e mensuração são opcionais e desmarcados. UTM source/medium/campaign/content/term são limitados e propagados por links do site sem cookies ou armazenamento persistente. Texto é escapado pelo Astro. A versão mobile remove o botão flutuante sobre os consentimentos e mantém um único landmark main.

O catálogo exige publicação explícita do proprietário vinculada a regra ativa com autoria administrativa. Propostas pendentes e regras iniciais sem aprovação explícita não são publicadas. Exibe somente título, descrição, condições e preço fixo aprovado quando independente de custo; demais serviços publicados aparecem sob orçamento. Se a regra ganha nova versão, a publicação antiga deixa de aparecer até revisão. Editar publicação gera nova versão, inclusive retirada. Inicialmente o catálogo fica vazio, com orientação para consultar a equipe.

No portal individual, “Solicitar ajuda sobre esta OS” usa a sessão de acompanhamento já validada e revalida expiração/revogação no banco antes de registrar evento no CRM ligado à OS, ao equipamento e ao cliente corretos. Não aceita ID de OS arbitrário do navegador nem expõe o histórico interno. Aprovação de orçamento, fotos selecionadas, comprovantes e revogação continuam preservados.

### Meta Ads

Há eventos **locais** Lead (nonce da solicitação) e Contact (conversão do funil), com consentimento de mensuração separado e chave única. Etapa comercial não é tratada como compra nem receita. Nenhum Pixel, SDK de anúncios, token, cookies de terceiro ou envio à Meta foi instalado. Antes de uma futura ativação, revisar política de privacidade, evento/payload permitido, deduplicação browser/servidor e autorização do proprietário. Os eventos locais não são comprovante de que uma campanha converteu fora do sistema.

## Precificação V4

Ver [auditoria detalhada](precificacao-v4-auditoria.md). Contagem validada por nome normalizado e multiplicidade: todos os 138 anteriores têm correspondência; a V4 adiciona Limpeza Xbox 360 com pasta térmica e Tablet • conector USB-C / dock soldado. A fonte mudou durante a leitura; foram reconhecidos os cabeçalhos e preservados valores/explicações anteriores. O banco tem 138 propostas históricas anteriores + 140 V4 pendentes, não 278 serviços distintos. A última revisão da explicação é de 07/12/2026 05:50:54 UTC.

As 28 diferenças históricas de referência foram recalculadas em centavos por faixas. Na revisão seguinte, linhas variáveis passaram a “Sob cotação”; não devem ser apresentadas como 28 erros atuais de preço fixo. A última explicação mantém conflitos explícitos de mão de obra RAM/SSD (100 versus 80) e fator da bandeja SIM (1,5 na tabela versus outra regra na calculadora). Aprovação da V4 está suspensa no painel desta importação. Nenhuma proposta se tornou regra ativa, orçamento, serviço público ou resposta do assistente. Fontes Google foram somente lidas.

## Verificações e resultados

- 26 scripts SQL executados no Supabase real de homologação com rollback: os 24 anteriores e novos CRM/site-comunicação. Todos passaram. Alterações finais foram verificadas novamente nos testes específicos.
- `crm.sql`: idempotência, isolamento por responsável, negação anônima, controle de revisão, consentimento, simulação sem envio e opt-out.
- `site_communications.sql`: publicação com preço aprovado, retirada automática até revisão de nova regra, projeção sem campos internos, gateway restrito a service_role, lead/UTM deduplicado, webhook repetido, BSUID e solicitação por token do portal; token inválido recusado e handoff humano persistido.
- `tests/communications.mjs`: assinatura íntegra/adulterada, challenge, número fora da sandbox, BSUID, template e opt-in, preço aprovado versus preço inexistente, horário, pausa/desativação e tamanho máximo de corpo. Sem chamadas de envio.
- `tests/crm-homologacao.mjs`: HTTP real em localhost:4321 integrado ao Supabase. Formulário com UTM, POST repetido, assinatura inválida, CSRF, login, CRM, notas, consentimento, bloqueio, simulação, opt-out, acesso por token e solicitação do portal vinculada à OS; páginas de catálogo, conteúdo e assistente. Passou. O primeiro ensaio revelou que o teste copiava checkboxes desmarcados como marcados; o coletor foi corrigido para copiar somente inputs hidden e o cenário passou. A interface real mantém marketing/mensuração desmarcados, conferido no navegador.
- Conta com senha aleatória criada via Auth administrativo somente para o teste. Registros fictícios, sessões/conta e arquivo temporário removidos. Consulta final confirmou zero contas business de teste e zero fichas fictícias remanescentes.
- Navegador do Nicolas: CRM, atribuição/filtros, conteúdo e catálogo sem publicações indevidas. Formulário conferido em 390×844: sem sobreposição sobre consentimentos e um main. Sem erros de console observados no catálogo. Nenhuma senha do Nicolas foi lida ou solicitada.
- Testes do artefato SSR de autenticação/cookies/CSRF/CSP/revogação/recuperação passaram. Astro check: 108 arquivos sem diagnósticos; build aprovado preservando quatro páginas institucionais estáticas. O teste de carregamento e segredo não imprime valores.

## Pendências e limites explícitos

Não foram validados entrega/recebimento reais pela Meta, aprovação de templates, conexão de WABA, número comercial, cobrança Meta, Chatwoot, n8n ou métricas efetivamente entregues à Meta. Isso depende de autorização futura e, quando necessário, credenciais de teste seguras. Os webhooks estão preparados e testados por contrato/SQL; o endpoint real está desligado. Não há assistente generativo conectado, chat autônomo nem scheduler contratado. Nenhum serviço pago, produção ou Bloco 5 foi iniciado.

Continuam: tar transitivo alto na cadeia de build (um pacote, zero críticos no audit atual), proteção contra senhas vazadas, domínio Resend, recuperação/backups/retenção e revisão de hospedagem antes de produção. MFA segue temporariamente dispensado em homologação por solicitação anterior. Security Advisor apresenta o aviso de senhas vazadas e informes intencionais de RLS sem acesso direto nas tabelas privadas. Não há grants de tabela em alpha_private para anon/authenticated/PUBLIC. Códigos e classificações de templates Meta precisam ser revisados antes de qualquer envio autorizado.

## Roteiro de homologação manual

1. Abra `http://localhost:4321/painel/crm` como Nicolas. Crie atendimento fictício, edite etiquetas/etapa/responsável e acrescente nota. Vincule cliente/equipamento/OS/orçamento fictícios e confira os bloqueios de vínculos incompatíveis.
2. Agende repescagem para hoje e prepare rascunhos duas vezes: deve haver um por atendimento/data. Teste filtros e métricas de origem. Com outro funcionário, confira negação de acesso a ficha atribuída fora da sua visibilidade.
3. Prepare uma mensagem de repescagem sem consentimento: a simulação deve bloquear. Registre consentimento fictício com evidência e simule. O estado deve ser “simulated”, nunca envio real. Simule recebimento de SAIR e prepare outra: deve bloquear. Não conecte o número real.
4. Edite template criando nova versão; confira que rascunhos anteriores preservam a versão. Configure horário e mensagem de handoff. Para testar prévia, habilite o assistente global e permita assistência em uma ficha fictícia; pergunte preço inexistente, garantia ou disponibilidade: deve encaminhar ao humano e pausar a ficha. Depois desabilite novamente.
5. Abra `/contato?utm_source=homologacao&utm_medium=teste&utm_campaign=bloco4`; preencha dados fictícios. Marketing e mensuração devem começar desmarcados. Confira no CRM a solicitação, origem/UTM e consentimentos. Repita um POST com mesmo nonce somente em teste: não deve duplicar lead/evento.
6. Em `/painel/site-conteudo`, revise textos. Para testar publicação, crie um serviço/regra **fictícios** no editor de precificação e publique somente esse serviço com descrição/condições fictícias. Confira `/servicos`; altere a regra e verifique que o catálogo exige nova revisão. Retire o serviço fictício ao terminar. Não aprove V4 para fazer este teste.
7. Acesse o portal de uma OS fictícia pelo link/código, registre solicitação e confira o evento vinculado no CRM. Revogue o acesso e confirme que o portal não aceita nova solicitação. Verifique novamente aprovação de orçamento e acesso seletivo aos documentos/fotos.
8. Em Revisão de preços, use os filtros “140 propostas V4” e “138 propostas anteriores”. Leia os alertas de RAM/SSD e bandeja SIM e o histórico dos exemplos. Nenhum valor pendente deve aparecer no catálogo ou na prévia do assistente.
9. Registre o aceite e eventuais ajustes. Bloco 5, produção e qualquer comunicação externa permanecem aguardando nova autorização.

## Commits

Fase 8 inicial: `97c4d8e`. Auditoria V4 e integração final/site estão em commits separados na branch `bloco-4-atendimento`; os identificadores finais constam no histórico Git e no relatório do chat.
