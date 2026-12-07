# Auditoria da proposta V4 — 07/12/2026

Fonte: [Alpha — Final para Nicolas e Pedro](https://docs.google.com/spreadsheets/d/11Irhf5mPb58mR-i8VWnqmaV0c9KbUPRQXZNPY2HEjhs/edit#gid=93001). Apenas leitura. Nenhuma célula foi alterada.

## Contagem e correspondência

A captura anterior do Bloco 3 tem 138 propostas. A V4 tem 140 linhas de serviços, excluídos título, instruções, cabeçalhos de categorias e guia. A comparação dos nomes normalizados (acentos, marcadores e espaços), incluindo a multiplicidade de cada nome, encontrou correspondência para todos os 138 registros anteriores e duas adições na V4:

- Linha 48: Limpeza Xbox 360 com pasta térmica.
- Linha 152: Tablet • conector USB-C / dock soldado.

Não há evidência de omissão na captura da fonte anterior: os serviços adicionais pertencem à nova fonte. A comparação por nome não afirma equivalência de escopo ou metodologia; as regras e classificações continuam sujeitas à revisão administrativa.

## Evolução observada durante a leitura

A primeira leitura da V4 (arquivo modificado às 05:31 UTC) tinha avaliação em C e cálculo em D, com exemplos numéricos e alertas explícitos de diferença. A revisão às 05:40 UTC moveu cálculo para C, avaliação para D e substituiu diversos exemplos na coluna B por “Sob cotação”. A revisão às 05:50:54 UTC tornou as 140 explicações mais didáticas; os preços de B e os históricos de F não mudaram entre essas duas últimas leituras. A importação leu os cabeçalhos e preservou as explicações anteriores, os preços de referência iniciais e o histórico original de F. Todos continuam pendentes.

Há 278 registros históricos no painel: 138 da captura anterior e 140 da V4. Isso não significa 278 serviços diferentes. A atualização das explicações da V4 mantém a captura precedente em `prior_capture`, além da explicação e referência da primeira leitura. Nenhuma regra aprovada nem orçamento foi atualizado.

## Divergências históricas de referência

As 28 diferenças sinalizadas na primeira leitura foram recalculadas independentemente em centavos, aplicando faixas progressivas e arredondamento para cima em múltiplos de R$5. Todas as 28 diferem do preço de exemplo proposto. A tabela abaixo descreve **cenários históricos**, não preços atuais universais; a revisão seguinte passou as linhas variáveis a “Sob cotação”.

| Linha V4 | Serviço | Custo do cenário | Proposta inicial de referência | Cálculo por faixas |
| --- | --- | --- | --- | --- |
| 18 | Teclado convencional | R$ 130,03 | R$ 320,00 | R$ 350,00 |
| 19 | Teclado rebitado | R$ 130,03 | R$ 420,00 | R$ 450,00 |
| 22 | Cooler | R$ 39,90 | R$ 200,00 | R$ 180,00 |
| 23 | Conector soldado | R$ 24,99 | R$ 280,00 | R$ 250,00 |
| 45 | Troca HDMI | R$ 12,92 | R$ 280,00 | R$ 230,00 |
| 62 | Bateria PS4 | R$ 41,94 | R$ 100,00 | R$ 95,00 |
| 63 | Bateria PS5 | R$ 39,99 | R$ 120,00 | R$ 115,00 |
| 71 | Xbox • gatilhos LT/RT | R$ 29,75 | R$ 120,00 | R$ 160,00 |
| 87 | Tela iPhone | R$ 80,00 | R$ 300,00 | R$ 280,00 |
| 88 | Bateria Android | R$ 65,00 | R$ 220,00 | R$ 195,00 |
| 89 | Bateria iPhone | R$ 70,00 | R$ 240,00 | R$ 210,00 |
| 90 | Conector Android encaixe | R$ 17,40 | R$ 140,00 | R$ 95,00 |
| 92 | iPhone 11 • conector Lightning | R$ 34,00 | R$ 250,00 | R$ 220,00 |
| 97 | Tampa traseira Android | R$ 30,00 | R$ 150,00 | R$ 160,00 |
| 104 | iPhone 12 / 12 Pro • conector Lightning | R$ 48,68 | R$ 280,00 | R$ 250,00 |
| 106 | iPhone 12 Pro Max • conector Lightning | R$ 85,00 | R$ 390,00 | R$ 370,00 |
| 107 | iPhone 13 • conector Lightning | R$ 46,89 | R$ 290,00 | R$ 295,00 |
| 109 | iPhone 13 Pro • conector Lightning | R$ 65,88 | R$ 350,00 | R$ 335,00 |
| 110 | iPhone 13 Pro Max • conector Lightning | R$ 43,99 | R$ 340,00 | R$ 290,00 |
| 116 | iPhone 12 • somente vidro traseiro | R$ 35,00 | R$ 300,00 | R$ 270,00 |
| 117 | iPhone 12 mini / Pro / Pro Max • somente vidro traseiro | R$ 35,00 | R$ 380,00 | R$ 270,00 |
| 118 | iPhone 13 • somente vidro traseiro | R$ 26,76 | R$ 300,00 | R$ 255,00 |
| 120 | iPhone 14 • tampa traseira removível (conjunto) | R$ 55,92 | R$ 280,00 | R$ 215,00 |
| 123 | iPhone 15 • tampa traseira removível (conjunto) | R$ 63,92 | R$ 320,00 | R$ 230,00 |
| 128 | iPhone • lente de vidro da câmera traseira | R$ 19,00 | R$ 130,00 | R$ 140,00 |
| 131 | iPhone • alto-falante inferior (campainha) | R$ 27,32 | R$ 150,00 | R$ 155,00 |
| 132 | iPhone • auricular de chamadas | R$ 54,44 | R$ 210,00 | R$ 260,00 |
| 152 | Tablet • conector USB-C / dock soldado | R$ 90,00 | R$ 360,00 | R$ 380,00 |

## Dois conflitos explícitos na última explicação

- Linha 32, Instalação RAM / SSD: B indica R$100 de mão de obra; regra anterior e F indicam R$80, com peça ×1,5. Confirmar a mão de obra antes de orçar.
- Linha 147, Android • bandeja SIM: tabela indica R$60 + peça ×1,5; a própria explicação alerta que a calculadora usa outra regra. Não escolher um fator automaticamente.

Também existem edições pendentes de preços fixos em relação ao histórico (por exemplo, Dobradiça complexa em B R$240 versus F R$350). São propostas editáveis, sem evidência de erro só pela diferença. Itens “NÃO OFERTAR”, preços-alvo e kits exigem validação de custo/escopo.

## Metodologias propostas

A/C/D são progressivas: cada multiplicador incide sobre a parcela do custo dentro da faixa. Não se deve aplicar o último multiplicador à peça inteira. B usa base mais multiplicador específico. O custo posto inclui fornecedor, frete e tributos atribuídos. Esses parâmetros não demonstram margem efetiva nem autorizam oferta.

Análise de R$60/R$80/R$150 tem autorização separada e não é preço do reparo. O abatimento da análise avançada continua sendo uma decisão administrativa antes da oferta. Melhorias como TMR/Hall/SSD/RAM exigem comparação com benefício equivalente, não um teto universal de reparo.

Nenhuma dessas propostas foi convertida em regra ativa, publicação de catálogo ou informação do assistente. Aprovação comercial e mapeamento das metodologias exigem revisão posterior pelo proprietário.
