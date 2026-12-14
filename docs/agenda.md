# Agenda da equipe e rastreio

## Uso interno

- Em Configurações → Vendedores e técnicos, convide o funcionário pelo e-mail. A conta começa inativa. Atribua a função, revise as permissões individuais e ative. Vendedor pode consultar e cadastrar clientes, consultar OS, receber equipamentos e simular preços. Técnico consulta ordens atribuídas. Atribuição e edição de agenda exigem orders.assign.
- Em Configurações → Serviços e prazos, configure uma estimativa para um serviço ativo ou cadastre um novo. O valor é interno, em reais. A duração indica minutos de bancada. O prazo indica dias corridos a partir da seleção, inclusive zero para o mesmo dia. A estimativa não publica preços nem cria orçamento ou cobrança.
- Em Nova OS, escolha um serviço principal compatível com o equipamento. Confira a data sugerida, a hora opcional de entrega e os responsáveis. O registro da OS e da programação ocorre na mesma transação. As alterações posteriores no catálogo não recalculam ordens existentes.
- Em Oficina → Agenda da equipe, consulte o dia ou a semana de domingo a sábado. As horas somam a duração estimada das ordens previstas para entrega naquela data. Não representam horários livres nem reserva de bancada. Clique no cartão para consultar ou reprogramar. OS entregues, canceladas, recusadas e sem reparo ficam fora da fila. O campo de entrega é o prazo da própria OS e fica visível ao cliente no portal.
- O rastreio usa somente a projeção pública já autorizada. Exibe os eventos reais, a etapa atual e o prazo informado. Sem disparo de lembretes ou mensagens.

## Implantação

A migration 20261214020000_alpha_agenda.sql foi aplicada uma vez em produção (versão 20261214020230). Homologação remota inativa. O ensaio local usou Supabase isolado e rollback. Quando a homologação voltar, conferir seu histórico antes de aplicar a atualização pendente e registrar a versão em remote_version.

A exportação local antes-agenda-20261213-230204.json em AlphaBackups contém as funções e permissões anteriores. Para recuperação, comparar com roles e role_permissions e repor somente vínculos ausentes em transação após revisão. Para reverter a interface, restaurar o deploy Netlify de dcbb834. Preservar as tabelas de agenda e os vínculos existentes. As duas tabelas novas possuem RLS e a função pública da agenda não aceita execução anônima.

Após a migration, os totais de clientes (8), OS (8), serviços (17) e event triggers (7) permaneceram iguais. Os vínculos anteriores foram comparados com a exportação. Testes locais em supabase/tests/agenda.sql e tests/staff-http.mjs.
