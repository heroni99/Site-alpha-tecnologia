# Bloco 2 — Atendimento, precificação e acompanhamento

## Ambiente

Use a branch `bloco-2-atendimento` e o Supabase Alpha Tecnologia Homologacao. A produção e o projeto Supabase original não receberam mudanças. O site institucional mantém o fluxo guiado de orçamento, contato, avaliações e páginas públicas. O rodapé ganhou acesso a **Acompanhar ordem**.

1. Configure o ambiente ignorado pelo Git conforme o [guia da Fase 1](fase-1-fundacao.md). Use a URL e as duas chaves da homologação, além de `STAFF_APP_ORIGIN=http://127.0.0.1:4317`. Mantenha o segredo apenas no servidor.
2. Execute `npm ci` e `npm run dev -- --host 127.0.0.1 --port 4317`. O portal e o painel funcionam nessa mesma origem.
3. Use contas isoladas de proprietário, atendente e técnico e dados fictícios. O projeto de homologação já recebeu as migrations versionadas. Para um projeto isolado novo, aplique todo o diretório `supabase/migrations` em ordem.

## Base e dependências

`alpha_private` concentra equipamentos, clientes, OS e eventos, checklists, documentos, diagnósticos, precificação, orçamentos e acompanhamento. A OS é o vínculo entre atendimento e os módulos futuros. As funções da Data API verificam o perfil, a sessão e, quando aplicável, a atribuição do técnico e o MFA dos proprietários. As funções públicas do portal requerem autenticação de serviço no servidor. O navegador não recebe essa credencial.

- **Recebimento:** número da OS seguro e configurável, vínculo cliente–equipamento, chave de idempotência, checklist com versões e comprovante congelado. O bucket de fotografias é privado e a aplicação revalida autorização na leitura.
- **Comercial:** diagnóstico interno com versão e resumo separado, catálogo e metodologias editáveis, preços monetários em centavos, propostas de análise autorizadas, abatimento congelado, estimativas sem aceite e propostas formais que conservam o total emitido. Decisões e mudanças de status guardam histórico.
- **Portal:** link usa o fragmento da URL antes de trocar o token por sessão assinada. O código alternativo exige o número da OS. Limites separados protegem entrada, código e decisão. Revogação e validade são verificadas na consulta e ao ler arquivos. Fotografias e documentos exigem publicação explícita. O aceite parcial produz uma versão com os itens escolhidos.

## Roteiro de homologação manual

1. **Atendente:** em **Clientes**, cadastre uma pessoa fictícia com WhatsApp de teste. Na ficha, informe um terceiro autorizado, uma pessoa por linha. Abra uma OS de notebook, salve checklist e foto e emita o comprovante. Receba um segundo aparelho para o mesmo cliente e depois abra outra OS reutilizando o primeiro equipamento.
2. **Proprietário:** ative as permissões necessárias para a conta de teste. Altere numeração, nome público de um status e checklist de uma categoria. Abra nova OS para conferir o efeito. A OS e o comprovante anteriores devem preservar os dados registrados.
3. **Técnico:** receba uma OS atribuída, registre diagnóstico, testes e resumo comercial. Com uma conta sem a permissão de publicação, confirme que a autorização do resumo não está disponível. Teste abrir a URL de uma OS atribuída a outro técnico.
4. **Análise paga:** em uma OS nova, registre a taxa antes de iniciar diagnóstico. Tente entrar em diagnóstico com autorização pendente. Registre aceite, avance e confirme o abatimento no orçamento emitido. Repita com isenção ou crédito parcial pelas configurações de análise.
5. **Precificação:** configure e simule uma regra por método, conforme o procedimento abaixo. Crie um empate de prioridade e especificidade com dados fictícios e confirme o erro. Desative a regra de teste ao terminar.
6. **Orçamento:** emita uma estimativa, copie seus itens e emita a proposta formal. Altere a regra depois de emitir e confirme que a versão anterior conserva seu valor. Emita um novo orçamento para validar o preço novo. Confira o documento A4 com o comando **Imprimir → Salvar em PDF**.
7. **Portal:** emita link e código e abra em uma janela sem a sessão interna. Confira também pelo QR Code e pela consulta digitada. Autorize uma foto e um documento, mantendo outro privado. Verifique que visitante sem sessão não abre a foto por URL direta. Aprove parte dos itens numa proposta e recuse outra versão. Teste uma segunda decisão na mesma versão, um número diferente com o mesmo código e a revogação com a página do cliente aberta.
8. **Entrega:** avance um atendimento aprovado por manutenção, testes e pronto para retirada. Confira a identidade da pessoa registrada, confirme a retirada e emita o comprovante de entrega.

## Manual de precificação

**Painel → Configurar precificação.** Cadastre ou ative o serviço. Abra **Criar regra** ou edite uma existente e escolha a metodologia. O escopo pode combinar serviço, categoria, marca, modelo, tipo e qualidade da peça, fornecedor e complexidade. As faixas usam o custo unitário da peça. Campos de escopo em branco significam qualquer valor.

- **Multiplicador:** informe `3,5` para multiplicar a base escolhida por 3,5. Para margem de venda de 25% ou acréscimo de 25%, informe `25` e escolha o método apropriado. Os métodos com mão de obra separada impedem que a mão de obra entre duas vezes.
- **Componentes e limites:** selecione as parcelas da base e, se aplicável, defina acréscimo, desconto, preço mínimo, lucro ou margem mínimos e arredondamento. Métodos fixo, por faixa, complexidade e hora usam o valor indicado no editor. O valor manual exige permissão e justificativa na OS.
- **Vigência:** salvar cria nova versão. Use a data de início para agendar ou deixe em branco para vigência imediata. Maior prioridade vence; em seguida, vence o escopo mais específico. Se continuar empatado, o cálculo para para que a regra seja corrigida.
- **Simulação e lote:** use **Simular edição** antes de salvar. A simulação mostra o preço e os serviços alcançados pelo escopo. O lote cria novas versões com a metodologia e os parâmetros escolhidos, preservando escopo, faixa, prioridade e ativação de cada regra.
- **Histórico:** a partir da versão anterior, use **Usar configuração da versão** e salve como nova. **Duplicar** cria outra regra. Na OS, o documento exibe somente descrições, valores comerciais, condições, prazo e garantia.
- **Regra inicial de tela Android:** custo de R$ 200,00 resulta em R$ 700,00 e custo de R$ 200,01 em R$ 600,03. A configuração inicial não adiciona mão de obra nem desconto Pix a essa regra. Referências de notebooks, consoles e controles TMR foram cadastradas inativas até revisão comercial. As demais modalidades históricas aguardam a tabela da empresa.

## Evidências e limites

A homologação executou testes SQL transacionais com dados fictícios, testes HTTP da função Vercel com respostas simuladas e cenários HTTP reais contra Supabase para recebimento e portal. O Storage foi testado com arquivo fictício, leitura autorizada e bloqueio anônimo. A matriz QR versão 6-L foi comparada à saída de uma implementação independente. Os cenários reais incluíram idempotência, fotografia privada, aceite remoto, código e link, bloqueio de cookie forjado e revogação. O roteiro manual acima cobre validação de tela, impressão e operação no balcão.

Os documentos são páginas imprimíveis A4 com exportação pelo navegador. O QR suporta URLs ASCII de até 134 bytes; a aplicação continua exibindo link e código quando uma origem de preview ultrapassa o limite. A pesquisa interna usa os registros cadastrados. Catálogos externos, importação de cotações, estoque, financeiro, termo de garantia operacional e recibo de pagamento pertencem aos próximos blocos. A aplicação não depende de serviços pagos adicionais. O custo efetivo de produção depende do volume de fotos, armazenamento, envio de e-mails e elegibilidade dos planos.

Seguem em aberto o domínio verificado no Resend, a proteção contra senhas vazadas, o alerta alto em `tar` na cadeia de build e a verificação das condições comerciais de hospedagem. Preserve o [relatório de segurança da Fase 1](fase-1-fundacao.md). Para reverter, use o build anterior apropriado e preserve o histórico no banco; corrija o schema com migration aditiva. A publicação depende de autorização própria. O Bloco 3 continua planejado na ordem fornecedores/compras/estoque, financeiro/garantias e gestão/indicadores.
