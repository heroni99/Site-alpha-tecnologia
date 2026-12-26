# Alpha Tecnologia | Atendimento
## Retomada local autorizada em 26/12/2026

O proprietário autorizou recuperar o ZIP do Dot, preservar preços manuais, resolver conflitos, validar o hash final e publicar apenas código compatível. Não autorizou migrations, alterações no banco ou variáveis de produção.

- ZIP sanitizado conferido com SHA-256 dos 19 arquivos do manifesto. Candidato original 4aff4361d529cc9130b5cdb4d790aacd84216ed7 indisponível como objeto Git local. O patch foi aplicado em worktree limpa de 88031dfd1a7a2efe2295660c8aae3583bba9307f e reproduziu exatamente a árvore fb248a7b8aa43388b033aabb438e014de71cb63a. Commit recuperado e6718d1. Não importou histórico, credenciais nem ensaios do Cloud.
- Produção reconfirmada pela API oficial pública. Site site-alpha-tecnologia, branch preparacao-netlify, commit 88031dfd1a7a2efe2295660c8aae3583bba9307f, Published 6b2af8d29de8c0e66f274831, publicado em 2026-12-22T22:25:41.050Z. Este é o ponto de retorno. Deploy anterior fa1e81e / 6b2acb29dacc434c38647916 não foi selecionado.
- Alterações locais anteriores preservadas em suas worktrees, inclusive pedidos-2212-local em 2a28faa. Porte manual em d9e3903 e correção 9368289. Sem cherry-pick do pacote visual, candidatos SQL ou alterações de autenticação.
- Serviço principal pede valor manual. Os itens adicionais aceitam valor diferente do catálogo. Selecionar serviço não define preço. A API de intake vigente soma o preço do catálogo se receber service. Para evitar isso sem mudar o banco, o serviço principal é enviado como item manual com referência ao serviço, e service é enviado nulo para a agenda. O prazo previsto continua enviado. A agenda não recebe vínculo de serviço principal neste modo. A referência e o valor ficam no planejamento da OS.
- Contrato alpha_private.intake conferido por SELECT no catálogo original. Não houve execução de RPC de escrita remota. No laboratório alpha_dot_review, o SQL tests/manual-intake.sql confirmou total manual de 31750 centavos, reenvio sem duplicar e ausência de orçamento ou aprovação implícita. JWT de teste simulado, tabelas auth locais reais, dados fictícios, transação revertida.
- Catálogo público de RPCs e argumentos lido somente por SELECT. Não há RPC nova na release. Nenhuma mudança em supabase/, variáveis, manifesto, dependências ou controles de produção.
- Dois itens novos solicitados na continuidade, aprovação na abertura e editor único, estão na branch local feature-os-aprovacao-edicao. Dependem das candidatas SQL e não fazem parte desta publicação. Não ativar controles sem o banco compatível. A autorização atual proíbe aplicar essas candidatas em produção.
- Node de validação 24.24.0, instalação npm ci isolada. Evidências externas em ../evidencias-dot. Um primeiro build paralelo disputou cache de node_modules compartilhado e foi descartado. A cópia de Netlify foi reinstalada separadamente antes de repetir. A suíte HTTP detectou a necessidade de carregar o catálogo quando só o serviço principal está selecionado, corrigida em 9368289.
- Antes do push, repetir os portões no hash que inclui este documento, registrar SHA, ls-remote e Published. Push único para preparacao-netlify, sem force e sem outras branches. Aguardar Published do SHA exato e executar scripts/smoke-prod.mjs uma vez. Se falhar, avisar e não fazer novo push.
- Resultados de publicação e SHA final serão anexados ao HANDOFF.md da pasta compartilhada e às evidências, sem criar deploy adicional só para atualizar o relatório.

## Pré-voo em 26/12/2026 UTC
Cloud Site-alpha-tecnologia, Node 24.22.3, npm 11.19.1. Checkout original work limpo, única branch local, HEAD 88031dfd1a7a2efe2295660c8aae3583bba9307f. git ls-remote e fetch de origin/preparacao-netlify confirmaram o mesmo hash antes de editar. Branch local exclusiva perf/atendimento-cloud. Sem alpha-backup.bundle no workspace, integridade e alterações da máquina do proprietário não verificadas.
Histórico preservado. 47f31d3 já portou performance, fa1e81e preserva rascunho. O intervalo fa1e81e..88031df inclui d7cd864 (lixeira, supabase/migrations/20261222222047_order_trash_actions.sql e alpha_order_action) e 88031df (menu QR, WhatsApp e clone). Deploy Published e catálogo real pendentes. Publicação bloqueada enquanto qualquer portão não estiver confirmado.

## Diário do diagnóstico
O proxy Cloud encerrou CONNECT com 403 antes de HEAD/GET do Netlify (GET /login e GET api.netlify.com/api/v1/sites/site-alpha-tecnologia.netlify.app). Código da origem não observado. O domínio em DEPLOY_REPORT.md é histórico. Sem credenciais ou plugin Netlify disponíveis. A política de rede é restrita, sem alteração solicitada ou executada. Não há comparação possível com Published neste momento.
O conector Supabase confirmou o projeto ALPHA TECNOLOGIA ativo em sa-east-1 e homologação inativa. Leitura apenas de catálogo pg_proc, pg_namespace e privilégios. Das 97 funções alpha_ públicas, todas as 91 RPCs chamadas literalmente em src existem. Os nomes de argumentos coincidem com StaffDatabase e TestProviderEvent, inclusive alpha_order_action(target uuid, operation text, expected integer) que retorna jsonb e dá EXECUTE a authenticated e não a anon. alpha_search_serial e alpha_intake_profile constam só em tipos e estão ausentes no banco. Esta leitura não prova qual banco o Published utiliza.
A suíte original scripts/verify.mjs passou no Vercel 88031df. Netlify local foi compilado com NETLIFY=true, CONTEXT=production e URL de teste. O handler ssr.mjs gerado é exercitado com cliente real do Supabase e transporte simulado restrito a domínio .invalid. Sem /saude na partida a frio. A primeira chamada do middleware indica cold, init no cabeçalho é idade, não startup.
Amostra de reconhecimento de 40 ms por chamada, proprietário AAL2 fictício. Detalhe faz 12 chamadas em 8 etapas, incluindo 5 após autorização. O POST de status repete essas leituras antes do 303, totalizando 24 chamadas em 17 etapas com o GET. Salvar faz 20 chamadas em 16 etapas. O 303 para o detalhe já é direto. Menu já se sobrepõe aos dados no painel, agenda, OS nova, detalhe e lista. Os números de produção anteriores não foram usados como baseline.

Estatísticas agregadas de pg_stat_statements do projeto ativo, sem textos SQL nem registros de negócio, MEDIDO EM PRODUÇÃO em 26/12 UTC. Tempo de execução PostgreSQL médio / máximo em ms e quantidade de chamadas históricas. Não há correlação entre esses agregados e uma requisição específica do site.

|RPC|Média|Máx.|n|
|---|---:|---:|---:|
|alpha_intake|82.91|121.63|7|
|alpha_change_order|26.48|62.56|3|
|alpha_order_board|26.11|55.80|42|
|alpha_agenda|25.73|341.82|199|
|alpha_quotes_for_order|24.28|39.58|75|
|alpha_order_operations|22.60|67.87|72|
|alpha_order_term|21.22|56.34|5|
|alpha_business_capabilities|14.80|52.88|374|
|alpha_diagnostic_for_order|13.86|26.88|54|
|alpha_tracking_admin|10.60|29.92|101|
|alpha_find_customers|10.36|92.39|142|
|alpha_reception_options|9.89|25.53|93|
|alpha_analysis_for_order|9.43|21.77|58|
|alpha_intake_plan|7.67|13.91|35|
|alpha_reception_fields|7.00|16.28|59|
|alpha_find_orders|6.11|21.00|51|
|alpha_order_device_fields|5.38|11.65|51|
|alpha_current_staff|4.92|215.70|543|
|alpha_owner_mfa_required|2.86|117.58|509|

Agenda já usa list e options em paralelo. Options inclui manage, assign e people por papel. A análise é por OS e depende de acesso. Cache compartilhado descartado, inclusive em caso de TTL curto. Sem prefetch, sem dados de sessão fora da requisição. Nenhuma duplicação adicional de getUser foi observada no mesmo GET. Manter consulta ao Auth e perfil atual com sessão vigente, política de proprietário e AAL. Verificação local de assinatura e expiração por [getClaims](https://supabase.com/docs/reference/javascript/auth-getclaims) com JWKS em cache não consulta necessariamente Auth, não descobre sozinha revogação, desativação, troca de perfil ou MFA exigido. Com chave simétrica a consulta continua remota. Sem flag ou mudança de autenticação.
