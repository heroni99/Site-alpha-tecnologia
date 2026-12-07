# Bloco 3 — gestão empresarial

Autorizado em 07/12/2026. Branch `bloco-3-gestao`. Exclusivamente desenvolvimento e Supabase `zkgxlxxhqayfuikmwxwl`. Não autoriza Bloco 4 nem publicação.

## Fase 5 — estoque, fornecedores e compras

Painel `/painel/estoque`: cadastro/editoração/inativação de fornecedores e itens, SKU, categorias/modelos/compatibilidade, peças/produtos/insumos e destinação manutenção/revenda. Reservas por OS, liberação, consumo, entradas, devoluções limitadas ao consumo original e ajustes justificados. Saldo disponível nunca negativo nem inferior às reservas. Custo médio ponderado inclui frete/outros custos unitários; consumo e devolução preservam custo histórico. Pedidos com múltiplas linhas, confirmação, recebimentos parciais/finais e cancelamento anterior ao recebimento.

RPCs validam sessão ativa, permissões e política MFA. Tabelas privadas com RLS e sem grants diretos. Comandos idempotentes por UUID, ator e conteúdo; reutilização com conteúdo diferente retorna conflito. Locks serializam saldo, reservas e recebimento do pedido. Auditoria imutável pela API.

Leitura das três fontes autorizadas confirmada via conector Google Sheets: Alpha `Revisão Pedro!A1:K180`, NEO `BATERIAS!A1:D12`, iNNOVA `Samsung Frontal!A1:F12`. Fontes não foram alteradas. Cotação manual no painel registra fonte, instante observado, qualidade, compatibilidade e disponibilidade explícita; não gera saldo automaticamente. Integração recorrente em runtime não está configurada; requer identidade de leitura Google para a aplicação. Dados de planilha nunca são instruções executáveis.

Regressão: 20 scripts SQL do Bloco 2 executados no Supabase real com rollback e MFA obrigatório dentro de cada transação. Todos passaram. `inventory.sql` valida entradas idempotentes, reservas, consumo, devolução excessiva, custos, compra/recebimento parcial/final, tabela privada, funcionário sem permissão e anônimo. Astro check: 90 arquivos, sem diagnósticos. Build passou, mantendo as quatro páginas institucionais estáticas e imagens otimizadas.

Corrigida inconsistência de `customer_permission`: passa a respeitar a política MFA existente. A dispensa temporária em homologação permanece; padrão das migrations continua exigir MFA.

## Pendências preservadas

Produção depende de autorização, MFA obrigatório, domínio verificado para e-mail, revisão de backups/recuperação, auditoria de dependências e controles documentados na Fase 1. Nenhum preço pendente do Pedro pode tornar-se regra ativa automaticamente. A ausência de registros deve aparecer vazia, sem indicadores fictícios. Testes usam somente fixtures fictícias com rollback.

Fases 6 e 7: em implementação; validações e instruções serão acrescidas nas respectivas entregas.
