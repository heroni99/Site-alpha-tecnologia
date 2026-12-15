# Garantias por ordem de serviço

Em Oficina → Ordens de serviço, abra uma OS e edite Garantia em meses em Andamento. Salve com o status atual ou avance a etapa. O padrão é de três meses de calendário. Confira a garantia escrita no orçamento antes de emitir ou alterar prazos. Texto livre não recalcula o prazo.

Na primeira passagem para pronto para retirada, o banco registra a data local de São Paulo e fixa o vencimento por serviço. Uma política vinculada com duração maior prevalece. Sem itens de catálogo, a garantia fica na OS. A retirada não reinicia a contagem. Em Garantias, a barra mostra a fração restante. O último dia é inclusivo. As OS históricas entregues sem garantia registrada não recebem novos prazos.

O portal usa a última data de cobertura da OS. QR, código manual, comprovantes, fotos e solicitações dependem da mesma consulta no banco. A revogação manual continua disponível. O bloqueio não recolhe cópias já salvas. Uma OS em andamento sem conclusão exige revogação manual se o acompanhamento precisar ser interrompido. Em cancelamento, recusa ou impossibilidade de reparo sem garantia, continua valendo a validade de emissão.

## Verificação e recuperação

Ensaio local em transação com rollback usando warranty_clock, finance_warranty, customer_tracking, release_workflow e order_operations. Testes HTTP com dados simulados. A migração de produção 20261215103119 preservou 9 OS e 1 vínculo, sem gerar garantias retroativas. Homologação inativa.

Antes da atualização foi exportada a definição das seis funções e das colunas das duas tabelas afetadas em AlphaBackups, fora do Git. Para reverter a interface, restaure o deploy anterior na Netlify. Mantenha o bloqueio da função tracking_order. Em falha de banco, restrinja o portal e ensaie a correção em cópia isolada, comparando as definições exportadas com pg_get_functiondef. Preserve os registros já emitidos e aplique uma migração corretiva sem remover colunas.
