# Bloco 3 — gestão empresarial

Autorizado em 07/12/2026. Branch `bloco-3-gestao`. Exclusivamente desenvolvimento e Supabase `zkgxlxxhqayfuikmwxwl`. Não autoriza Bloco 4 nem publicação.

## Fase 5 — estoque, fornecedores e compras

Painel `/painel/estoque`: cadastro/editoração/inativação de fornecedores e itens, SKU, categorias/modelos/compatibilidade, peças/produtos/insumos e destinação manutenção/revenda. Reservas por OS, liberação, consumo, entradas, devoluções limitadas ao consumo original e ajustes justificados. Saldo disponível nunca negativo nem inferior às reservas. Custo médio ponderado inclui frete/outros custos unitários; consumo e devolução preservam custo histórico. Pedidos com múltiplas linhas, confirmação, recebimentos parciais/finais e cancelamento anterior ao recebimento.

RPCs validam sessão ativa, permissões e política MFA. Tabelas privadas com RLS e sem grants diretos. Comandos idempotentes por UUID, ator e conteúdo; reutilização com conteúdo diferente retorna conflito. Locks serializam saldo, reservas e recebimento do pedido. Auditoria imutável pela API.

Leitura das três fontes autorizadas confirmada via conector Google Sheets: Alpha `Revisão Pedro!A1:K180`, NEO `BATERIAS!A1:D12`, iNNOVA `Samsung Frontal!A1:F12`. Fontes não foram alteradas. A consulta direta de CSV público também funciona: `/painel/fornecedores-fontes` disponibiliza as 11 abas NEO/iNNOVA com busca e paginação. Cada consulta parte de IDs fixos autorizados, sem aceitar URL arbitrária, com timeout de 12 segundos e limite de 2 MB/20.000 linhas/60 colunas. HTML e CSV incompleto são rejeitados. O operador confere a linha e registra fornecedor, item, preço, frete, qualidade, compatibilidade, disponibilidade explícita e data. Não gera saldo nem modifica a fonte. Se a planilha deixar de ser pública, o painel informa indisponibilidade e permite cotação manual. Não há sincronização em segundo plano nem credenciais Google persistentes.

Regressão: 20 scripts SQL do Bloco 2 executados no Supabase real com rollback e MFA obrigatório dentro de cada transação. Todos passaram. `inventory.sql` valida entradas idempotentes, reservas, consumo, devolução excessiva, custos, compra/recebimento parcial/final, tabela privada, funcionário sem permissão e anônimo. Astro check: 90 arquivos, sem diagnósticos. Build passou, mantendo as quatro páginas institucionais estáticas e imagens otimizadas.

Corrigida inconsistência de `customer_permission`: passa a respeitar a política MFA existente. A dispensa temporária em homologação permanece; padrão das migrations continua exigir MFA.

## Pendências preservadas

Produção depende de autorização, MFA obrigatório, domínio verificado para e-mail, revisão de backups/recuperação, auditoria de dependências e controles documentados na Fase 1. Nenhum preço pendente do Pedro pode tornar-se regra ativa automaticamente. A ausência de registros deve aparecer vazia, sem indicadores fictícios. Testes usam somente fixtures fictícias com rollback.

## Fase 6 — financeiro e garantias

`/painel/financeiro`: entidades empresariais e atividades serviço/revenda, categorias financeiras editáveis (fixas, variáveis, compras, tributos e receitas), títulos de competência, parcelas mensais com distribuição exata de centavos, pagamentos parciais, Pix/dinheiro/crédito/débito, taxa efetiva e configuração versionada de taxas, descontos com permissão própria, estornos rastreáveis, caixa por operador/entidade com fundo, conferência e diferença. Faturamento de orçamento aprovado e obrigação de compra preservam snapshot e impedem duplicação por origem. Não emite nota fiscal. Custos de peças provêm do estoque; custos diretos adicionais são registros separados e não geram caixa automaticamente.

Títulos com pagamentos líquidos não podem ser cancelados; primeiro estornar. Pagamentos não excedem saldo. Dinheiro exige caixa aberto do próprio operador e mesma entidade. Caixa fechado permanece imutável: o estorno pode ser registrado em novo caixa aberto da mesma entidade, sem reescrever o fechamento original. Estornos ficam no período em que ocorreram. Um título cancelado preserva o snapshot e libera a origem para refaturamento corrigido. Documentos emitidos anteriormente não mudam com novas taxas.

`/painel/garantias`: versões por serviço, prazo base/adicional e início na conclusão ou entrega. A versão é congelada na emissão do orçamento. Registro automático da garantia, histórico e abertura de nova OS com o mesmo equipamento, vínculo à original, elegibilidade na abertura e justificativa técnica. O prazo não configurado aparece pendente, sem inventar cobertura. Cadastre as políticas antes de emitir os próximos orçamentos. Custos de retrabalho pertencem à OS de retorno. Funcionário que abre retorno precisa também das permissões de recebimento e consulta de clientes.

`finance_warranty.sql` passou no Supabase real: centavos nas parcelas, pagamento parcial e repetido, desconto, saldo e caixa, estorno, estorno duplicado, caixa fechado, garantia automática, prazo adicional, retorno e faturamento duplicado, negação de acesso sem permissão/anônimo. Garantias sem prazo podem receber política explicitamente pelo proprietário, com justificativa e auditoria; atualizar políticas não reescreve garantias já definidas.

## Fase 7 — indicadores, revisão comercial e auditoria

`/painel/indicadores` oferece dia/semana/mês/ano e datas livres, faturamento por competência, recebimentos, desembolsos, taxas, saldo total a pagar/receber, resultado de caixa, ticket, OS recebidas/abertas/entregues, decisões de versões de orçamento/conversão, serviços realizados/lucrativos, demanda/categoria, entregas por técnico, estoque mínimo e retornos/custos de retrabalho. Os financeiros aceitam filtro por entidade; operação e estoque são compartilhados. A rentabilidade por OS/categoria considera custos efetivamente lançados. A rentabilidade por serviço rateia os custos da OS proporcionalmente ao valor dos itens, explicitamente na tela. Custos posteriores atualizam a rentabilidade da OS de origem; retrabalho é separado pela data de abertura do retorno. Resultados vazios permanecem zerados/vazios.

Lucro bruto registrado = faturamento dos títulos − descontos desses títulos − custos diretos vinculados. Resultado financeiro = recebimentos efetivos − pagamentos − taxas, com estornos no período do estorno. Não se apresenta lucro líquido contábil: estoque comprado, competência, impostos, despesas e custos não informados exigem conciliação. Lançamentos avulsos sem OS são sinalizados como sem custo direto vinculado. Não há cálculo fictício de mão de obra ou margem.

`/painel/revisao-precos` preserva 138 propostas da aba Revisão Pedro, capturadas em 07/12/2026, com linha/fonte/valor anterior/regra/custo/preço/tipo/reposição. Todas continuam pendentes após os testes. Proprietário escolhe categoria/serviço e confirma preço fixo, parcela fixa de mão de obra + multiplicador de peça/frete ou manual, mínimo, arredondamento e prioridade. A aprovação cria regra ativa versionada; edição completa de todas as metodologias segue em `/painel/precificacao`. Simulações e orçamentos antigos continuam imutáveis. Taxas propostas de R$60/R$80/R$150 têm aprovação própria com abatimento e prazo explícitos; nenhum abatimento avançado é inventado. A comparação com reposição congela versão do orçamento, natureza reparo/preventiva/melhoria, custo estimado e referência da pesquisa, mostrando proporção, lucro e margem estimados sem teto universal.

`/painel/auditoria-gestao`: histórico empresarial paginado por operador/data/ação, somente proprietários. Permissões individuais novas: `stock.read`, `stock.manage`, `purchases.manage`, `finance.read`, `finance.manage`, `finance.discount`, `warranty.manage`, `reports.read`. Para operar um módulo, conceda também a consulta correspondente e `panel.access`. Atalhos são mostrados conforme permissões; servidor e banco revalidam cada ação. Nenhum custo, fornecedor ou resultado foi adicionado ao portal público.

## Verificação final

- 24 scripts SQL passaram no Supabase real, incluindo os 20 existentes do Bloco 2 e quatro do Bloco 3. Fixtures transacionais são revertidas. Correções finais foram retestadas especificamente após cada ajuste.
- `business_report.sql`: R$100 faturados, R$40 recebidos, R$5 de desconto, R$20 de custo, R$1 de taxa → lucro bruto R$75, caixa R$39, saldo R$55. Valida também aprovação de regra sem alterar propostas da fonte.
- `business_corrections.sql`: estorno após fechamento em outro caixa, conservação do fechamento original, cancelamento, taxa R$80, auditoria, capacidades e exigência AAL2/dispensa temporária. Corrigida ambiguidade SQL no cancelamento encontrada nesse teste.
- `tests/business-homologacao.mjs`: HTTP real em localhost:4321 integrado ao Supabase, com proprietário descartável e senha aleatória temporária fora do repositório. Login, cadastro de item/fornecedor, entrada, baixa/devolução, entidade/categoria, caixa, título, pagamento parcial/desconto, estorno, fechamento, relatórios, páginas e rejeição CSRF passaram. Dados, conta e arquivo temporário foram removidos; banco conferido sem itens/faturas/conta de teste remanescentes.
- `tests/supplier-sheets.mjs`: parser CSV, limites, rejeição de HTML/entrada incompleta/URL arbitrária e leitura real NEO (1044 linhas) e iNNOVA (394 linhas). Nenhuma escrita nas planilhas.
- Navegador: sessão do Nicolas abriu estoque, financeiro, garantias, revisão, indicadores e consulta NEO (busca iPhone 14). Layout de garantias conferido em 390×844; tabelas têm rolagem própria. Console dos indicadores sem erros observados. Testes HTTP simulados de login/cookies/CSRF/CSP/revogação/recuperação também passaram.
- Astro check final: 99 arquivos, zero erros/avisos/sugestões. Build preserva quatro páginas institucionais estáticas. `.env.local` segue ignorado; tabelas privadas sem grants para anon/authenticated/PUBLIC. Varredura final não deve ser interpretada como auditoria externa independente.

## Segurança e limitações antes de produção

`npm audit` em 07/12/2026: um pacote com severidade alta (`tar@7.5.24`), zero críticos. Cadeia: `@astrojs/vercel@11.0.22 → @vercel/nft@1.11.20 → @mapbox/node-pre-gyp@2.0.3 → tar`. As versões publicadas consultadas dos pais continuam essas. `tar@8.1.4` altera API (callbacks/streams); o consumidor atual usa a API antiga. Não foi forçado override nem atualização incompatível. O pacote não foi localizado entre os arquivos rastreados da função e a aplicação não extrai arquivos tar de usuários: exposição identificada na cadeia de build/instalação. A pendência continua bloqueando aprovação de produção até mitigação ou revisão consciente do processo. [Mudanças oficiais da API tar](https://github.com/isaacs/node-tar/blob/main/CHANGELOG.md), [advisory de memória/extrator](https://github.com/advisories/GHSA-7c32-79xj-j3jp).

Security Advisor: um aviso de proteção contra senhas vazadas desativada e informes de RLS sem políticas nas 65 tabelas privadas, intencionais por não haver acesso direto. [Proteção de senhas](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection). MFA permanece temporariamente dispensado **somente na homologação**, conforme pedido anterior. Nenhuma nova credencial ou serviço pago foi contratado. Resend mantém restrição do domínio de teste. Revalidar backups/restauração, retenção e condições de hospedagem antes de qualquer produção.

Taxas de operadora, CNPJ/entidades, categorias de despesas, políticas de garantia e propostas de preço exigem preenchimento/aprovação administrativa com dados reais antes do uso comercial. Não se trata de falha de integração: não foram inventadas regras comerciais. Pedro será adicionado depois de o sistema ser homologado, por decisão expressa do Nicolas em 07/12/2026. Integrações fiscais, adquirentes/bancos e sincronização automática de planilhas não estão conectadas; o controle financeiro deste bloco é administrativo, sem transferir dinheiro nem emitir nota fiscal.

## Roteiro de homologação manual

1. Acesse `http://localhost:4321/painel` com a conta do Nicolas. Se necessário, execute `pnpm dlx npm run dev -- --host 127.0.0.1 --port 4321` na pasta interna que contém `package.json` e `.env.local`. Nunca compartilhe a senha.
2. Em Estoque, cadastre um fornecedor e um item **fictícios**, entre 10 unidades com custo/frete, crie uma OS fictícia e reserve 4. Consuma 3; confira 7 em saldo/1 reservado. Devolva 2 do consumo; confira 9 em saldo/1 reservado. Tente exceder a devolução e o saldo: deve bloquear. Confirme uma compra com duas linhas e receba parcialmente, depois conclua.
3. Consulte NEO/iNNOVA, filtre um modelo e confira uma cotação vinculada ao item fictício. O preço da fonte não deve alterar automaticamente estoque ou regras comerciais.
4. Em Financeiro, cadastre categorias fictícias e taxas, abra caixa de teste, lance título de R$100,01 em três parcelas e confira os centavos. Faça pagamento parcial, desconto autorizado e estorno. Feche com contagem e confira diferença; estorno posterior deve exigir outro caixa aberto da mesma entidade. Não são transações bancárias.
5. Publique política de garantia em um serviço de teste antes de emitir seu orçamento. Complete/entregue a OS e confira registro automático. Abra retorno e confira vínculo à original/equipamento, elegibilidade e justificativa. Lance custos no retorno.
6. Em Revisão Pedro, examine as propostas sem aprovar preços reais durante o teste. Use regra/serviço fictício no editor completo para testar metodologias e arredondamento. Compare orçamento fictício à reposição e confira lucro/margem estimados. Atualizar uma regra não pode mudar orçamento já emitido.
7. Confira dia/semana/mês/ano nos indicadores e compare com os lançamentos de teste e a auditoria. Com funcionário sem permissões financeiras, tente abrir URLs diretas: devem negar. O portal do cliente deve continuar exibindo somente dados publicados da OS.
8. Registre o aceite ou os ajustes desejados. Bloco 4 e publicação permanecem aguardando nova autorização.

## Commits

- `95dd77f`: Fase 5 — estoque, fornecedores e compras.
- `d652c8b`: Fase 6 — financeiro, caixa e garantias.
- Fase 7 e correções da revisão final: commit dedicado na branch `bloco-3-gestao` (identificador no histórico Git e relatório do chat).
