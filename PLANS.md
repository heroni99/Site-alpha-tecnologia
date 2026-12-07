# Plano mestre da Alpha Tecnologia

A autorização vigente abrange o Bloco 5/Fase 10, após a aprovação do Bloco 4 pelo Nicolas em 07/12/2026. Branch `bloco-5-publicacao`, baseada em `bloco-4-atendimento`. A publicação também foi solicitada após a revisão, sem autorização para custos, mensagens reais, número comercial ou enfraquecimento de segurança. Ela depende de resolver os bloqueios de produção e hospedagem documentados. O acesso do Pedro permanece pendente de e-mail; nenhuma conta foi presumida.

| Fase | Resultado esperado |
| --- | --- |
| 2 | Clientes, equipamentos, recebimento, checklist configurável, fotos privadas, OS, comprovantes, status, atribuição, histórico e dashboard |
| 3 | Diagnósticos, modelos técnicos, catálogo interno, motor visual de regras, simulação, regras com vigência, orçamento imutável por versão, PDF e permissões |
| 4 | Consulta por link, QR Code e número mais código, documentos autorizados e aceite de versões com expiração e revogação |
| 5 | Fornecedores, compras, cotações, peças e estoque |
| 6 | Pagamentos, estornos, caixa, entrega e garantias |
| 7 | Indicadores rastreáveis e gestão |
| 8 | WhatsApp manual, CRM, mensagens e automações |
| 9 | Catálogo público e administração do conteúdo |
| 10 | Homologação geral, documentação operacional, treinamento e preparação da publicação |

A OS vincula os módulos. O cadastro inicial exige nome e WhatsApp, sem importação. Equipamentos têm identidade própria e podem retornar em novas OS. Status usam códigos estáveis e nomes configuráveis. Checklists, termos e regras de preço exigem versões históricas. A política de preços deve distinguir margem e markup, resolver conflitos de forma determinística e preservar os componentes congelados de cada orçamento. Os testes devem cobrir R$ 200,00 e R$ 200,01 na regra de telas Android. Serviços históricos e preços ausentes aguardam a tabela da empresa. Prazo de orçamento e acesso do cliente partem de valores configuráveis. Arquivos e diagnósticos internos são privados.

## Andamento

- Fundação preservada no commit `2dcebc7`. A varredura por formatos conhecidos de chaves no índice, no histórico Git acessível e nas cópias locais encontrou a chave ativa apenas no arquivo de ambiente ignorado. A chave divulgada anteriormente foi rejeitada com HTTP 401 na homologação.
- Fase 2 iniciada pelo cadastro rápido e pela pesquisa de clientes. Os demais critérios da fase seguem pendentes até implementação e testes.
- Recebimento disponível em Clientes → Receber equipamento. A OS registra equipamento novo ou já cadastrado, condições, acessórios, prioridade e prazo em uma transação. Há lista, busca, Kanban de consulta e detalhe. A homologação SQL verificou a repetição da solicitação, o vínculo cliente–equipamento e o isolamento de técnicos e anônimos.
- A tela da OS permite atribuir técnico ativo, atualizar o andamento inicial, cancelar e reabrir conforme a permissão. O histórico registra operador, data e motivo. Uma revisão concorrente recebe conflito e as transições comerciais dependem da Fase 3.
- Checklists possuem modelos por categoria, seleção não testada por padrão e versões editáveis pelos proprietários. Publicar uma versão afeta as próximas OS. A homologação verificou a preservação do modelo anterior, a validação de respostas e o bloqueio de edição de modelos para atendentes.
- Fotografias em JPEG, PNG ou WebP, até 3 MB por envio, ficam em bucket privado. O aplicativo verifica a permissão para cada acesso e registra anexos no histórico. O teste de armazenamento real confirmou upload, download privado, rejeição anônima e limpeza da imagem fictícia.
- Comprovante interno imprimível em A4 ou PDF pelo navegador. A emissão congela os dados de recebimento e o checklist. O teste SQL verificou emissão única e preservação depois de alterações no checklist.
- Dashboard operacional com totais de ordens abertas, vencidas e recebidas no dia, respeitando a visibilidade do perfil. Proprietários podem configurar nomes, cores e posições dos status, com auditoria.
- Lista e Kanban pesquisam no servidor antes de limitar a resposta. Os filtros combinam status, prioridade e atraso. A validação SQL confirmou filtros combinados e isolamento por atribuição.
- Proprietários podem criar categorias e campos técnicos de texto ou número. O recebimento mostra os campos da categoria e preserva os dados dos equipamentos se um campo for desativado.
- Fichas de clientes permitem dados complementares, histórico, pessoas autorizadas a retirar e arquivamento protegido. O arquivo mantém o histórico e bloqueia o arquivamento enquanto houver OS abertas.
- A numeração permite editar prefixo, ano e tamanho mínimo; a sequência permanece única e os números antigos ficam preservados.
- O cenário HTTP real com atendente descartável validou login, cadastro, recebimento idempotente, checklist, fotografia privada, comprovante, dashboard e logout. Os registros fictícios e a fotografia foram removidos após o teste.
- Retirada exige OS pronta, identificação conferida e cliente ou terceiro autorizado no cadastro. O teste SQL confirmou a recusa de terceiros não autorizados e a transição auditada para entregue. O fluxo para marcar como pronta será ligado ao diagnóstico e reparo.
- Fase 3 iniciada com diagnósticos técnicos versionados, permissão separada para autorizar resumo de cliente e modelos editáveis por categoria. SQL confirmou isolamento, gravação pelo técnico atribuído e bloqueio de autorização pública sem permissão.
- O proprietário configura serviços e metodologias em Configurar precificação. A resolução usa prioridade, especificidade, faixa e vigência, recusa empates e calcula valores em centavos. A homologação confirmou R$ 700,00 para custo de R$ 200,00 e R$ 600,03 para R$ 200,01 em telas Android, além de troca de margem para multiplicador mais mão de obra, conflito e desativação.
- Orçamentos têm itens calculados pelo motor, alteração manual com permissão e justificativa, emissão, registro presencial e cópia para nova versão. A versão emitida congela o total e o documento comercial omite custos e regras internas. O teste SQL cobriu deduplicação, limite do preço, imutabilidade, autorização e reemissão.
- A análise técnica possui taxa e abatimento editáveis, proposta, autorização separada e registro de isenção. Análise paga pendente bloqueia diagnóstico. A emissão congela o abatimento sem alterar itens e versões anteriores.
- O portal da Fase 4 foi testado via HTTP real com cliente fictício: emissão, QR Code, entrada por link e código, cookie autenticado, aprovação e revogação. O SQL confirmou autorização parcial vinculada à versão e isolamento entre ordens. O QR foi comparado módulo a módulo com uma implementação independente.
- O editor de precificação ganhou simulação da edição sem publicar e aplicação em lote. A validação confirmou que lote desatualizado é desfeito integralmente e preserva escopo, faixa, prioridade e ativação.
- A publicação de fotos no portal exige seleção explícita em cada OS. A homologação confirmou que uma foto não publicada, um visitante sem sessão e uma credencial revogada não conseguem baixar a imagem. Proprietários editam os nomes públicos dos status e o portal oferece contato pelo WhatsApp.
- Modelos versionados permitem definir texto, empresa e contato para a OS, autorizações de análise e manutenção, relatório técnico liberado e comprovante de entrega. Emissão congela o modelo; publicação ao cliente é individual por documento.
- Estimativas são versões congeladas sem aceite. Podem ser copiadas para nova versão formal após confirmação. A homologação verificou que publicar estimativa não muda o status da OS e não aceita aprovação.
- Referências comerciais fornecidas de notebooks, consoles e controles TMR estão cadastradas, inativas até revisão. O [guia de homologação do Bloco 2](docs/bloco-2-homologacao.md) documenta o uso e os testes.
- Domínio Resend verificado, proteção contra senhas vazadas, alerta de `tar` e condições de uso comercial da hospedagem seguem pendentes para produção.
# Histórico — Bloco 3

Autorização explícita do proprietário: executar sequencialmente as Fases 5 (estoque/fornecedores/compras), 6 (financeiro/garantias) e 7 (indicadores), preservando os blocos anteriores. Branch `bloco-3-gestao`, ambiente de homologação. Bloco 4 e produção continuam bloqueados até nova autorização. Ver `docs/bloco-3-homologacao.md`.

## Histórico — Bloco 4 (aprovado)

Bloco 3 homologado manualmente. Branch `bloco-4-atendimento`, baseada em `4f66715`. Fases 8/9 implementadas em homologação: CRM e funil, consentimento/opt-out, rascunhos e simulações, arquitetura de webhook oficial de teste e assistente sem envio, formulário com UTM, catálogo com aprovação/publicação explícita e integração do portal com CRM. V4 preservada como 140 propostas pendentes, além das 138 históricas, com auditoria de correspondência e cálculos. Ver `docs/bloco-4-homologacao.md` e `docs/precificacao-v4-auditoria.md`. Sem produção, número comercial, mensagens reais, serviços pagos, instalação Chatwoot/n8n ou Bloco 5.


## Execução atual — Bloco 5

Revisão de segurança, usabilidade e regressão concluída nos cenários de homologação documentados. `tar` atualizado de forma controlada; zero vulnerabilidades npm na consulta. Nova migration aditiva aplicada apenas na homologação; 29 suítes SQL (26 anteriores + 3 novas), HTTP, Storage, concorrência e MFA/recuperação reais testados. Scripts de integridade, varredura de segredos, prontidão e saúde preparados. Ver `docs/bloco-5-homologacao.md`, `docs/operacao-publicacao.md`, `docs/migrations-manifest.json` e `docs/release-gates.json`.

Bloqueios externos: Vercel Hobby incompatível com operação comercial, senhas vazadas nativas exigindo Supabase Pro, MFA definitivo dos proprietários, domínio/origens/SMTP, identidade jurídica/retenção e ensaio integral de backup/restore. Nenhum plano foi contratado e nenhuma mensagem enviada. Após nova solicitação do proprietário, foi publicado apenas um Preview protegido da branch `bloco-5-publicacao`, com banco de homologação e sem substituir Production. Não marcar o sistema como liberado para operação real enquanto esses requisitos não forem atendidos.
