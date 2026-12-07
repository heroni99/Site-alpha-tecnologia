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

## Fase 6 — financeiro e garantias

`/painel/financeiro`: entidades empresariais e atividades serviço/revenda, categorias financeiras editáveis (fixas, variáveis, compras, tributos e receitas), títulos de competência, parcelas mensais com distribuição exata de centavos, pagamentos parciais, Pix/dinheiro/crédito/débito, taxa efetiva e configuração versionada de taxas, descontos com permissão própria, estornos rastreáveis, caixa por operador/entidade com fundo, conferência e diferença. Faturamento de orçamento aprovado e obrigação de compra preservam snapshot e impedem duplicação por origem. Não emite nota fiscal. Custos de peças provêm do estoque; custos diretos adicionais são registros separados e não geram caixa automaticamente.

Títulos com pagamentos líquidos não podem ser cancelados; primeiro estornar. Pagamentos não excedem saldo. Dinheiro exige caixa aberto do próprio operador e mesma entidade. Caixa fechado permanece imutável; estorno de pagamento em dinheiro é bloqueado após fechamento, exigindo conciliação administrativa. Demais estornos ficam no período em que ocorreram. Documentos emitidos anteriormente não mudam com novas taxas.

`/painel/garantias`: versões por serviço, prazo base/adicional e início na conclusão ou entrega. A versão é congelada na emissão do orçamento. Registro automático da garantia, histórico e abertura de nova OS com o mesmo equipamento, vínculo à original, elegibilidade na abertura e justificativa técnica. O prazo não configurado aparece pendente, sem inventar cobertura. Cadastre as políticas antes de emitir os próximos orçamentos. Custos de retrabalho pertencem à OS de retorno. Funcionário que abre retorno precisa também das permissões de recebimento e consulta de clientes.

`finance_warranty.sql` passou no Supabase real: centavos nas parcelas, pagamento parcial e repetido, desconto, saldo e caixa, estorno, estorno duplicado, caixa fechado, garantia automática, prazo adicional, retorno e faturamento duplicado, negação de acesso sem permissão/anônimo. Astro check: 92 arquivos sem diagnósticos; build aprovado. A Fase 7 está em implementação.
