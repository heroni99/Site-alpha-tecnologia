# Agenda da equipe e rastreio

## Uso interno

- Em Configurações → Vendedores e técnicos, convide o funcionário pelo e-mail. A conta começa inativa. Atribua a função, revise as permissões individuais e ative. Vendedor pode consultar e cadastrar clientes, consultar OS, receber equipamentos e simular preços. Técnico consulta ordens atribuídas. Atribuição e edição de agenda exigem orders.assign.
- Em Configurações → Serviços e prazos, configure uma estimativa para um serviço ativo ou cadastre um novo. O valor é interno, em reais. A duração indica minutos de bancada. O prazo indica dias corridos a partir da seleção, inclusive zero para o mesmo dia. A estimativa não publica preços nem cria orçamento ou cobrança.
- Em Nova OS, escolha um serviço principal compatível com o equipamento. Confira a data sugerida, a hora opcional de entrega e os responsáveis. O registro da OS e da programação ocorre na mesma transação. As alterações posteriores no catálogo não recalculam ordens existentes.
- Em Oficina → Agenda da equipe, consulte o dia ou a semana de domingo a sábado. As horas somam a duração estimada das ordens previstas para entrega naquela data. Não representam horários livres nem reserva de bancada. Clique no cartão para consultar ou reprogramar. OS entregues, canceladas, recusadas e sem reparo ficam fora da fila. O campo de entrega é o prazo da própria OS e fica visível ao cliente no portal.
- O rastreio usa somente a projeção pública já autorizada. Exibe os eventos reais, a etapa atual e o prazo informado. Sem disparo de lembretes ou mensagens.

## Implantação

A migration 20261214020000_alpha_agenda.sql está pendente nos ambientes remotos. Antes de implantar, conferir histórico e backup, testar em homologação e aplicar somente a nova migration. Registrar a versão remota confirmada no manifesto. Publicar depois o código. Para reverter a interface, restaurar o deploy anterior sem remover dados da agenda. Testes locais com registros fictícios em supabase/tests/agenda.sql e tests/staff-http.mjs.
