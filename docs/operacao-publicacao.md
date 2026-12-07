# Operação, custos e publicação

Revisão: 07/12/2026. Este roteiro prepara a implantação; não autoriza contratar serviços, enfraquecer controles ou substituir o ambiente existente. O relatório de execução está em [Bloco 5](bloco-5-homologacao.md).

## Situação da hospedagem

O conector Vercel e a interface autenticada confirmaram a equipe `heroni99s-projects`, projeto `alphatecnologia` (`prj_O1YYzPcaalWz4jNOYx16y4Qqv3on`), framework Astro, Node 24.x, e publicação institucional anterior. A interface identifica o plano **Hobby**. Os deployments estão protegidos por Vercel Authentication (`all_except_custom_domains`). Nenhuma configuração de proteção foi desligada.

Hobby é restrito a uso pessoal/não comercial; a implantação empresarial requer plano compatível ou outra hospedagem expressamente escolhida. Não presumir exceção comercial só porque o endereço é de Preview. [Condições oficiais](https://vercel.com/legal/terms), [planos](https://vercel.com/pricing). Nicolas autorizou publicação após a revisão, mas mantém a proibição de contratar serviços pagos: **a escolha de hospedagem comercial permanece bloqueada**, sem criar cobrança nem substituir o site existente. Posteriormente foi publicada somente a prévia protegida de homologação, por nova solicitação expressa; ela não libera operação comercial.

## Variáveis e isolamento

| Variável | Uso e proteção |
| --- | --- |
| `SUPABASE_URL` | URL do projeto do ambiente; homologação e produção precisam de referências distintas |
| `SUPABASE_PUBLISHABLE_KEY` | Chave publicável correspondente ao mesmo projeto |
| `SUPABASE_SECRET_KEY` | Segredo somente do servidor, configurado como variável protegida; nunca PUBLIC_ |
| `STAFF_APP_ORIGIN` | Origem exata HTTPS do ambiente online; local: `http://localhost:4321` |
| `WHATSAPP_TEST_WEBHOOK_ENABLED` | Ausente/desabilitada em produção; teste apenas na homologação autorizada |
| `WHATSAPP_TEST_PHONE_NUMBER_ID` | Identificador de teste, sem conectar o número comercial |
| `WHATSAPP_APP_SECRET` / `WHATSAPP_VERIFY_TOKEN` | Somente servidor, se o webhook de teste vier a ser autorizado |
| `VERCEL_PROJECT_PRODUCTION_URL` | Domínio fornecido pela plataforma; gera canonical/sitemap no build |
| `VERCEL_ENV` | Fornecido pela plataforma; produção aciona as recusas adicionais de segurança |

Não copiar a `.env.local` para Git, chat, screenshots, upload de fonte ou variáveis de todos os ambientes indiscriminadamente. `.gitignore` e `.vercelignore` a excluem. `.env.example` contém apenas nomes e valores vazios. No painel Vercel, separar Preview e Production e marcar o segredo como sensível. Não usar segredo de produção em Preview. Na troca de chave, revogar a antiga após testar a nova; o HMAC de portal depende dessa chave, portanto sua rotação invalida links/cookies antigos e exige reemissão controlada.

Na homologação, a origem local foi preservada. Depois de conhecer a URL online definitiva, configurar `STAFF_APP_ORIGIN`, Supabase Site URL e allowlist de redirects exatos `/acesso/senha`, revisar templates e testar o token sem consumir links de usuários reais. Não habilitar wildcard de domínio para contornar erros de redirect. Templates de convite/recuperação devem usar o destino correto e TokenHash com tipo correto. O usuário define sua senha e seu autenticador; operadores não guardam senhas compartilhadas.

## Banco e migrações

Os 47 arquivos SQL estão em `supabase/migrations`; o manifesto `migrations-manifest.json` registra ordem, SHA-256 normalizado para LF e versão/nome efetivamente aplicados na homologação. O histórico remoto recebeu timestamps do conector, diferentes dos nomes locais. Há um nome histórico diferente (`alpha_crm_site_and_assistant` local corresponde a `alpha_crm_command_revision_fix` remoto), mapeado explicitamente. **Não executar db push cegamente na homologação existente**: a diferença de versões faria migrações já aplicadas parecerem novas.

Antes de qualquer aplicação em destino definitivo:

1. Confirmar conta, organização, referência e finalidade; consultar tabelas, dados e ledger do destino. O projeto original inativo não foi alterado por este bloco.
2. Executar `node scripts/check-migrations.mjs`; revisar manifest/ledger com o operador. Em banco existente, estabelecer o baseline por conteúdo e histórico, com backup, antes de reparar metadados. Não renomear/apagar migrações anteriores para esconder divergências.
3. Em banco realmente vazio, aplicar uma vez os arquivos locais, em ordem lexicográfica, registrando os mesmos identificadores locais no ledger de destino. Em banco com dados, preparar plano incremental específico; não executar `reset` nem recriar schemas.
4. Não copiar tabelas operacionais, contas fictícias, sessões ou filas de mensagens da homologação. Criar proprietários por bootstrap seguro. Dados comerciais/configurações só entram após revisão; as 140 propostas V4 continuam pendentes e não viram regras aprovadas.
5. Preservar `owner_access_policy.require_mfa=true` em produção. O valor `false` atual é uma alteração exclusiva da homologação, e não o default da migration.
6. Rodar as 29 suítes SQL contra um clone de teste do destino, HTTP/Storage e isolamento antes da entrada em operação. Guardar evidências e nova versão do manifesto.

Não foi executado replay integral das 47 migrações em outro projeto vazio durante este bloco: não havia destino de restauração aprovado. A validação desta entrega inclui a migration nova no banco real, regressões e integridade do histórico existente.

## Backup e restauração

O plano gratuito requer cópias próprias. Backup do banco contém metadados, **não os bytes das fotografias do Storage**. [Orientação oficial](https://supabase.com/docs/guides/platform/backups).

Preparar antes da operação:

- Operador titular e substituto; acesso com MFA à hospedagem, Supabase, DNS e e-mail. Não depender de uma única sessão de navegador.
- Exportação diária e antes de migrations, com conexão PostgreSQL TLS, cliente compatível, schema/grants/roles relevantes, dados privados, identidades Auth e ledger. Usar o procedimento oficial para a versão do Supabase e conferir a cobertura de schemas gerenciados; não presumir que um dump padrão inclui tudo.
- Copiar separadamente os objetos do bucket privado, mantendo caminhos, MIME, tamanhos e checksums, além das configurações de Auth/SMTP/templates/redirects. Segredos devem ficar em cofre separado; não em documento versionado.
- Criptografar imediatamente, guardar duas cópias em locais separados e controlar acesso. `backups/` é ignorado por Git e Vercel, mas **ignorar não criptografa**. Não manter dump legível em Downloads ou em nuvem pública.
- Registrar data, referência, commit, versões, contagens, hashes, operador e verificação. Proposta de retenção: 7 diárias + 4 semanais, sujeita à política legal de retenção aprovada. Proposta de RPO: 24 horas; antes de transição crítica, nova cópia. RTO só será assumido após ensaio integral cronometrado.

Ensaio de restauração integral, ainda pendente:

1. Criar/selecionar destino descartável isolado **sem cobrança nova** e conferir explicitamente a referência. Nunca ensaiar sobre produção.
2. Descriptografar em local controlado; conferir hash e testar a integridade do arquivo. Preparar roles/schemas/extensões na ordem oficial do Supabase. Não usar `--clean` ou desabilitar triggers contra o ambiente ativo.
3. Restaurar estrutura/dados/grants/identidades e depois bytes do Storage. Triggers podem recriar registros: o ensaio parcial detectou que inserir uma OS recria o checklist. Conferir os históricos congelados e evitar duplicar/substituir versões com defaults.
4. Ajustar sequências, ledger e URLs do destino; revogar sessões antigas e impedir comunicação externa. Conferir contagens, totais financeiros, vínculos, documentos, fotografias e permissões por perfil.
5. Executar smoke test completo, registrar tempo real e diferenças. Só depois marcar o requisito de restauração como concluído.

Nesta máquina não foram encontrados `pg_dump`/`psql`, e não foi configurada credencial PostgreSQL/destino completo. O teste `release_recovery.sql` restaurou somente registros fictícios do fluxo em transação e confirmou o rollback de falha. Isso não atesta recuperação integral de um desastre.

## Monitoramento e suporte

`GET /saude` e `HEAD /saude`: 200 com `{"status":"ok"}` quando o gateway mínimo do banco responde; 503 indisponível. Sem segredos, IDs internos ou informações financeiras. Cache de 30 s por instância, consulta compartilhada, timeout de 4 s. Não é teste de integridade financeira nem SLA.

Sonda pontual: `node scripts/monitor.mjs https://ORIGEM-CONFIRMADA`; retorna status/latência sem imprimir URL com credencial. Não aceita segredo na URL. Não agenda nem envia alertas.

Antes da operação, escolher monitor e destinatário autorizados; sugerido verificar a cada cinco minutos e alertar após três falhas consecutivas. Não foi contratado monitor externo nem criado agendamento. Logs do servidor recebem `alpha_request_failed`, referência aleatória, área e status; comparar com `X-Request-Id` ao investigar. Não solicitar senha, chave MFA ou link de recuperação ao cliente. Verificar diariamente falhas, consumo de banco/Storage/e-mail e acessos administrativos. Definir retenção de logs e não adicionar dumps de requisições por conveniência.

## Validação e publicação

Comandos locais, a partir da pasta interna que contém package.json:

```powershell
npm ci
npm run check
npm run build
node scripts/verify.mjs
node --env-file=.env.local scripts/check-secrets.mjs
node --env-file=.env.local --experimental-strip-types scripts/preflight.mjs
```

Na máquina atual, os comandos npm foram executados por `pnpm dlx npm`. Os ensaios reais adicionais usam contas descartáveis e o projeto de homologação explicitamente fixado nos scripts. Após testar, remover objetos de Storage identificados e executar limpeza transacional limitada ao ator/tag em `scripts/cleanup-http-fixture.sql`, antes de remover a conta de teste. Nunca substituir essa limpeza por exclusões amplas por texto como “teste”.

Roteiro de liberação, após resolver os bloqueios:

1. Obter a homologação manual, registrar as decisões pendentes e conferir `release-gates.json` com evidências. A autorização de publicar já recebida não autoriza custos nem desconsiderar os bloqueios de segurança.
2. Confirmar plano compatível, equipe, projeto, banco, commit, origem, redirects e variáveis separadas. Preparar MFA e proteção contra senhas vazadas no destino. Confirmar o envio autenticado com domínio Resend verificado.
3. Criar backup verificável e confirmar rollback; suspender alterações administrativas durante a janela de migration. Aplicar somente SQL incremental revisado.
4. Gerar Preview protegido e testar SSR/CSP, cookies Secure, CSRF, origem, login/recuperação, MFA, perfis, portal, arquivos e fluxo fictício. Não desabilitar Deployment Protection para facilitar o teste; acesso temporário somente pelo mecanismo oficial e sem compartilhar bypass.
5. Para a implantação final em Vercel compatível, verificar novamente o projeto explícito. Preparar deployment com variáveis de Production sem atribuir domínio, testar o mesmo artefato e só então promover. Um Preview promovido pode ser reconstruído com variáveis diferentes; não assumir identidade do artefato.
6. Conferir página institucional, canonical/sitemap/robots, painel, saúde e links novos. Observar erros e consumos na janela inicial; permitir uso real somente após smoke test. Não habilitar WhatsApp ou medição externa como efeito colateral do deploy.

`.vercelignore` impede upload de ambientes locais, backups, testes, scripts, banco e documentação técnica como fonte do deployment. Os scripts de validação são executados localmente antes da entrega. Não executar deploy com `--force` para ignorar falha, ou copiar o banco de homologação inteiro para “ganhar tempo”.

## Incidente e rollback

1. Identificar referência, horário, ambiente, último commit e erro. Conter: pausar automações/envio (continuam desligadas), suspender comandos afetados e preservar evidências sem registrar credenciais.
2. Se for somente aplicação, reatribuir o último deployment compatível e conhecido. Registrar o rollback. O rollback Vercel muda atribuição automática; revisar isso antes de futuras promoções. Não aplicar downgrade de banco junto por suposição.
3. Se houver mudança de schema, priorizar correção incremental compatível. As migrations deste bloco são aditivas; a versão anterior ignora os RPC novos. Não apagá-los nem desfazer dados para voltar a uma interface antiga.
4. Se houver dados corrompidos, manter o ambiente afetado para investigação e restaurar a cópia em destino isolado. Identificar operações ocorridas depois do backup e reconciliar OS, estoque, pagamentos e estornos. Restaurar diretamente sobre o banco ativo pode perder todas essas operações e exige plano/autoridade específica.
5. Em comprometimento de credencial, revogar sessões, desativar acesso afetado e rotacionar chave no servidor. Reemitir acessos do portal que dependiam do HMAC antigo. Confirmar que a chave anterior foi recusada e que permissões continuam válidas.
6. Reexecutar autenticação, isolamento, portal, Storage e fluxo integrado. Só retornar ao uso quando o resultado estiver documentado e validado.

## Custos previstos — nenhuma contratação realizada

Valores de referência em USD, consultados em 07/12/2026; impostos, câmbio, excedentes e condições da conta precisam de conferência antes de qualquer contratação.

| Serviço | Gratuito / situação atual | Opção paga de referência |
| --- | --- | --- |
| Supabase | Free: 500 MB de banco, 1 GB de Storage, pausa por inatividade; sem proteção nativa contra senhas vazadas | Pro a partir de US$ 25/mês; primeiro projeto incluído, projetos adicionais a partir de US$ 10/mês. Dois ambientes ativos podem elevar o total |
| Vercel | Conta atual Hobby, US$ 0; restrição de uso pessoal/não comercial | Pro referência US$ 20/mês por assento de desenvolvedor e eventuais excedentes |
| Resend | Free: 3.000 e-mails/mês e 100/dia; domínio verificado necessário para destinatários gerais | Pro referência US$ 20/mês, não necessário apenas para verificar domínio próprio |
| Domínio | Nenhum comprado neste bloco; HTTPS vercel.app dispensa compra para acesso técnico | Registro/renovação anual variável; proprietário escolhe nome e registrador |
| WhatsApp / Meta | Integração não conectada, nenhum envio/custo gerado | Custo por uso depende de categoria/país/condições; estimar somente após autorização |
| Chatwoot / n8n / IA | Não instalados nem contratados | Zero nesta entrega; auto-hospedagem também exige infraestrutura e manutenção |
| Backup / monitor | Ensaio e sonda local sem serviço adicional | Armazenamento externo, alertas e PITR dependem de escolha explícita; não incluídos por presunção |

O cenário de referência Vercel Pro + Supabase Pro com um projeto parte de **US$ 45/mês**, antes de domínio/excedentes; manter segundo projeto pago ativo pode acrescentar US$ 10/mês ou mais. Isso é comparação, não assinatura autorizada nem garantia de fatura. Para manter custo de hospedagem zero, será necessário escolher e validar alternativa comercial gratuita compatível com SSR/segredos/arquivos privados; nenhuma migração de hospedagem foi feita automaticamente.

Fontes: [Supabase pricing](https://supabase.com/pricing), [segurança de senha](https://supabase.com/docs/guides/auth/password-security), [Vercel pricing](https://vercel.com/pricing), [Resend pricing](https://resend.com/pricing).

## Prévia de homologação disponível

https://alphatecnologia-git-bloco-5-publicacao-heroni99s-projects.vercel.app

Apenas a branch `bloco-5-publicacao` e target Preview recebem as variáveis de homologação. Preservar essa separação em novos pushes. As publicações automáticas desta branch atualizam o alias de testes; não promovê-las nem mesclar na branch de produção para contornar o preflight. O redirect exato de senha da prévia foi incluído na allowlist do Supabase de homologação e os templates foram corrigidos, mantendo o acesso local. Não houve envio de e-mail nem alteração de domínio de produção.
