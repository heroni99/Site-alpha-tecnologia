# Bloco 4 — CRM, WhatsApp e site

Autorizado após homologação manual do Bloco 3 pelo Nicolas, em 07/12/2026. Branch `bloco-4-atendimento`, baseada em `4f66715`. Fases originais: 8 (atendimento/CRM/mensagens/automações), 9 (catálogo e conteúdo/site). Fase 10/Bloco 5 e produção não autorizados.

## Decisões de arquitetura

Alpha é a fonte de clientes, OS, orçamentos, consentimentos e fila de mensagens. Não duplicar regras comerciais em n8n ou Chatwoot. Chatwoot poderá ser uma caixa de entrada para operadores; n8n poderá consumir eventos idempotentes da Alpha. Não foram contratados, instalados, conectados nem enviadas mensagens. A Cloud API oficial será o transporte futuro. Em homologação, mensagens possuem estado `simulated`, nunca `sent`; o adaptador não possui rotina de envio real. Sem conexão do número comercial.

Referências oficiais consultadas: [Meta: plataforma](https://developers.facebook.com/documentation/business-messaging/whatsapp/about-the-platform), [webhooks](https://developers.facebook.com/documentation/business-messaging/whatsapp/webhooks/overview), [templates e janela de atendimento](https://developers.facebook.com/documentation/business-messaging/whatsapp/templates/overview), [Chatwoot](https://www.chatwoot.com/hc/user-guide/articles/1677832735-how-to-setup-a-whats_app-channel), [n8n: trigger e webhook único por app](https://docs.n8n.io/integrations/builtin/trigger-nodes/n8n-nodes-base.whatsapptrigger/). Uma eventual integração deve escolher um único receptor dos webhooks Meta e distribuir eventos internamente, sem concorrência de assinaturas. Templates locais não significam aprovação pela Meta. Fora da janela de atendimento, somente templates aprovados pela Meta; custos/regras precisam ser revalidados antes da futura autorização de uso real.

## Revisão inicial

AGENTS, README, STATUS, PLANS, migrations e documentação dos blocos anteriores relidos. Git inicialmente limpo. Astro check inicial: 99 arquivos sem diagnósticos. Nenhuma dependência nova necessária. Preservadas RLS privada, autorização por sessão, auditoria e dispensa temporária de MFA somente em homologação. Pendências anteriores: tar transitivo no build, proteção de senhas vazadas, domínio Resend e preparação de backups/produção. Pedro permanece sem nova conta nesta etapa.

## Fase 8 em execução

CRM com funil editável, etiquetas, busca/origem, atribuição, repescagem, notas imutáveis, vínculos consistentes e conversão por origem (etapa atual). Mensagens são rascunhos versionados por evento, com simulação bloqueada sem consentimento, histórico de consentimento e opt-out. Triggers de status/orçamento apenas preparam rascunhos, sem envio. Custos e margens não fazem parte das mensagens. Scripts SQL usam fixtures fictícias e rollback.
