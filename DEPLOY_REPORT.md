# Implantação da Alpha Tecnologia

## Novas variáveis da Netlify

Em 11/12/2026, conferi no painel as quatro variáveis cadastradas com valores por contexto: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY` e `STAFF_APP_ORIGIN`. A chave secreta aparece marcada como **Secret**. A origem e a URL do Supabase original foram configuradas em Production, com os contextos restantes separados. O painel confirmou que o site segue privado. A nova implantação e o teste de saúde HTTP serão verificados separadamente.

## Validação operacional protegida

Em produção, a consulta de leitura confirmou 48 registros no histórico de migrations, função de saúde retornando `true` e MFA de proprietários obrigatório. Ainda há zero proprietários ativos e a identidade do titular usada na homologação não consta no Auth de produção. As permissões efetivas dos gateways de saúde e rastreio foram conferidas. Ambos permitem execução por `service_role` e recusam `anon` e `authenticated` diretamente.

**Storage — passou.** O arquivo do backup foi restaurado em um bucket privado descartável no Supabase local, pelo gateway em `127.0.0.1:54321`. O download autenticado devolveu os mesmos 9.144 bytes, com SHA-256 `5fb740a568cda6879ef14e5af3f2e5fd1851aee748f48d3e34069e22b2b4b43e`. A consulta anônima pela rota pública foi recusada com HTTP 400. Removi apenas o objeto e o bucket desse ensaio e confirmei que o bucket deixou de existir.

**Netlify — pendente de credenciais.** `GET /saude` sem sessão devolveu 401, como esperado para o site privado. O ambiente de trabalho não tem sessão da CLI Netlify. O proprietário confirmou que ainda precisa preencher as variáveis do Supabase original na plataforma. A confirmação do banco via HTTP autenticado, o provisionamento da conta de proprietário, MFA, login, logout, recuperação, permissões e o fluxo de OS fictícia pelo endereço da Netlify permanecem **NÃO VERIFICADOS**. Nenhuma OS fictícia foi criada em produção nesta rodada. A publicação pública depende da aprovação final do proprietário.

## Migrations aplicadas ao banco de produção

Após a solicitação de liberação, o único objeto do bucket legado `product-images` foi copiado para `%LOCALAPPDATA%\AlphaBackups\storage`. A cópia tem 9.144 bytes, conforme os metadados, e SHA-256 iniciado em `5FB740A5` e terminado em `2B4B43E`. Conferi as 39 contagens do banco original contra o backup restaurado antes da aplicação.

Apliquei 47 migrations ao Supabase original, com o ajuste ensaiado na primeira. As 39 contagens legadas permaneceram iguais e os hashes de `audit_post` e `guard_post` coincidiram com o baseline. O histórico passou de 1 a 48 registros. O banco apresentou 78 tabelas privadas com RLS, MFA obrigatório para proprietários e `public.alpha_health_check()` retornando `true` em SQL. A checagem não equivale ao endpoint HTTP da Netlify.

Netlify Production aguarda as variáveis `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY` e `STAFF_APP_ORIGIN`. O e-mail usado na homologação ainda não tem conta correspondente no Auth de produção. Novo deploy, acesso público, login com MFA e rastreio de OS continuam **NÃO VERIFICADOS**.

## Ensaio local das 47 migrations

O ensaio foi retomado em `alpha-db-rehearsal`, PostgreSQL 17.12, banco `alpha_migration_test`, rede interna `alpha-rehearsal-isolated` e nenhuma porta publicada. A primeira migration constava como aplicada, com 7 tabelas privadas e 39 tabelas públicas. As 46 restantes foram executadas com `psql -X -v ON_ERROR_STOP=1` como `postgres`. Cada execução retornou código 0. As 47 migrations históricas passaram na conferência do manifesto e permaneceram intactas. Os logs estão em `%LOCALAPPDATA%\AlphaSupabaseRehearsal\migration-logs` e `test-logs`.

| Verificação | Resultado local |
| --- | --- |
| Migrations | 47/47. A primeira usa dois ajustes exclusivamente na cópia |
| Tabelas legadas | 39 antes e 39 depois. As 39 contagens de `baseline-contagens.txt` e `final-contagens.txt` coincidem |
| Funções legadas | `audit_post` e `guard_post` mantiveram o proprietário `postgres`, ACL `{postgres=X/postgres}` e os hashes MD5 do baseline. Os dois triggers correspondentes continuam habilitados e vinculados a `public.alpha_posts` |
| RLS e acesso direto | RLS em 78/78 tabelas privadas. Nenhuma das tabelas privadas concede acesso efetivo direto a `anon` ou `authenticated`. `service_role` tem acesso direto a uma tabela, conforme grants da migration de administração |
| Políticas e gateways | 39 políticas em `public`. Nenhuma política em `alpha_private`. Das 92 funções `public.alpha_*`, nenhuma é SECURITY DEFINER. O schema privado contém 104 funções SECURITY DEFINER, incluindo a estrutura legada |
| Saúde e MFA | `public.alpha_health_check()` retornou `true` com `service_role`. Execução recusada para `anon` e `authenticated` na suíte de segurança. `owner_access_policy.require_mfa` retornou `true` |
| Suítes SQL | 29/29 com código 0, incluindo `release_security.sql`, `release_workflow.sql`, `release_recovery.sql`, `staff_access.sql`, `customer_tracking.sql` e `site_communications.sql` |

**Compatibilidade proposta para revisão.** Preparar um artefato específico para a primeira execução no banco legado, com o diff ensaiado. Reutilizar `alpha_private` com `CREATE SCHEMA IF NOT EXISTS` e revogar execução apenas das cinco funções novas da fundação, em vez de revogar a execução de todas as funções do schema. Inspecionar previamente o proprietário, ACLs e colisões no destino, aplicar com parada no primeiro erro e registrar a versão e o hash do artefato no histórico de implantação. Manter os outros 46 arquivos com o conteúdo verificado pelo manifesto. Repetir o inventário e as comparações logo após a aplicação.

**NÃO VERIFICADO.** A restauração filtrada tem zero event triggers. Isso deixa fora do ensaio as reações automáticas a DDL, inclusive `ensure_rls`, os avisos de alteração de schema do PostgREST e a configuração automática de acessos a extensões. A RLS explícita foi verificada no catálogo local. A equivalência de `supabase_realtime_admin` também segue pendente. Um registro de metadados de Storage está presente na cópia, com a cópia física do objeto ainda pendente de confirmação. O catálogo confirma os vínculos dos dois triggers legados, e uma comparação completa de dependências transitivas antes e depois ainda não foi demonstrada. A configuração HTTP, a autenticação e o rastreio na Netlify permanecem fora deste ensaio.

O resultado sustenta a compatibilidade SQL na cópia restaurada, com os ajustes acima. A implantação futura exige revisão das diferenças do Supabase gerenciado, verificação da cópia física do Storage e autorização explícita. A execução desta rodada foi exclusivamente local.

## Backup local localizado

O arquivo criptografado `alpha-original-20261210-220251-45a780f4.7z` foi localizado na pasta privada `%LOCALAPPDATA%\AlphaBackups`. O SHA-256 calculado nesta checagem começa com `6A8ADA66` e termina em `84D145`. A existência do arquivo e o hash foram confirmados. A abertura com a senha, a restauração em cópia, as 47 migrations e a cópia separada do objeto de Storage continuam **NÃO VERIFICADAS**. Uma consulta no original retornou `ok = 1` e confirmou que `public.alpha_health_check()` e `alpha_private.staff` ainda estão ausentes.

## Atualização após o teste no SQL Editor

Em 10/12/2026, a captura do proprietário mostrou `SELECT 1 AS ok` retornando `1` em **ALPHA TECNOLOGIA / main / Production**. O conector também voltou a responder. A causa do timeout anterior permanece **NÃO DETERMINADA**.

O inventário de leitura confirmou 39 tabelas em `public`, 39 políticas nesse schema e uma versão registrada no histórico de migrations (`20261022004308`). Contagens exatas dos objetos consultados: 3 registros em `public.customers`, 0 em `public.service_orders` e 1 em `auth.users`. Nenhum conteúdo desses registros foi lido. Extensões instaladas: `pg_stat_statements`, `pgcrypto`, `plpgsql`, `supabase_vault` e `uuid-ossp`.

**Conflito confirmado.** O schema `alpha_private` existe, com duas funções legadas (`audit_post` e `guard_post`) e zero tabelas. O RPC `public.alpha_health_check()` está ausente. A primeira migration usa `CREATE SCHEMA alpha_private` sem condição e falharia se aplicada diretamente. O ensaio em cópia deve verificar proprietário, privilégios, dependências e a possibilidade de criar os novos objetos sem substituir as funções existentes. Backup e ensaio continuam pendentes. A ação de testar `SELECT 1` indicada no relatório original foi concluída.

O inventário seguinte confirmou que `postgres` é proprietário de `alpha_private`, sem acesso de schema para `anon` ou `authenticated`. Há um objeto em Storage e o bucket `alpha-order-photos` ainda não existe. A cópia precisa incluir separadamente o arquivo de Storage, pois a exportação PostgreSQL inclui apenas seus metadados. [Documentação do Supabase](https://supabase.com/docs/guides/platform/backups)

Verificação em 10/12/2026, 19h25–19h27, horário de São Paulo. Branch `preparacao-netlify`, código de implantação `0b8866c`. **Produção operacional pendente.**

## Respostas observadas

| Ambiente e método | `/` | `/acompanhar` | `/saude` | Evidência |
| --- | --- | --- | --- | --- |
| [Vercel pública](https://alphatecnologia.vercel.app/), conector oficial | 200 HTML | 503, Configuração operacional pendente | 503, status unavailable | `Server: Vercel`, rastreio `private, no-store`, saúde `no-store` |
| [Vercel homologação](https://alphatecnologia-dwwxnk942-heroni99s-projects.vercel.app/), conector autenticado | 200 HTML | 200 HTML | 200, status ok | `Server: Vercel`, rastreio `private, no-store`, saúde `no-store` |
| [Netlify privada](https://site-alpha-tecnologia.netlify.app/), `curl.exe -sS --max-time 8 -i` sem sessão | 401 HTML | 401 HTML | 401 HTML | `Server: Netlify`, `X-Nf-Request-Id`, título `Login Redirect` |

Na Vercel, o middleware recusa a rota por `productionConfigurationSafe`. O inventário de Production contém `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` e `SUPABASE_SECRET_KEY`, mas não contém `STAFF_APP_ORIGIN`. A falta da origem é suficiente para o 503. Na Netlify, o 401 é da proteção da plataforma. O 503 após autenticação foi relatado na conversa. Sua reprodução autenticada nesta rodada fica **NÃO VERIFICADA**. O npm `cache-dir` é um aviso de build.

O deploy anterior da Vercel, commit `29464e8`, devolveu 404 em `/acompanhar` e a Vercel o lista como inelegível para rollback. O outro candidato repete a configuração incompatível. Nenhum domínio foi reatribuído. O ambiente de homologação foi preservado. O endereço de produção planejado é `site-alpha-tecnologia.netlify.app`, ainda privado. A Netlify informa que seu Free aceita uso comercial dentro da franquia. Os termos da Vercel consultados em 10/12/2026 limitam o Hobby a uso pessoal ou não comercial. [Netlify Free](https://www.netlify.com/solutions/web-applications/) · [Termos da Vercel, seção 4](https://vercel.com/legal/terms#4-hobby-plan)

## Variáveis

| Variável | Finalidade | Obrigatória em produção | Leitura |
| --- | --- | --- | --- |
| `SUPABASE_URL` | API do Supabase original em HTTPS | Sim | `request-safety.ts`, `staff.ts`, `staff-admin.ts` |
| `SUPABASE_PUBLISHABLE_KEY` | Cliente autenticado do painel | Sim | `staff.ts` |
| `SUPABASE_SECRET_KEY` | RPCs do servidor, saúde, limitação de tentativas e assinatura de rastreio | Sim, somente servidor | `staff-admin.ts`, `tracking.ts` |
| `STAFF_APP_ORIGIN` | Origem HTTPS e retorno para definição de senha | Sim | `request-safety.ts`, `staff-admin.ts` |
| `WHATSAPP_TEST_WEBHOOK_ENABLED` | Aciona webhook de teste | Não. Produção recusa `true` | `request-safety.ts`, `integracoes/whatsapp.ts` |
| `WHATSAPP_TEST_PHONE_NUMBER_ID`, `WHATSAPP_APP_SECRET`, `WHATSAPP_VERIFY_TOKEN` | Integração de teste | Não | `integracoes/whatsapp.ts` |
| `NETLIFY`, `CONTEXT`, `URL` | Plataforma, contexto do build e URL canônica | Fornecidas pela Netlify | `astro.config.mjs`, `request-safety.ts`. O indicador de produção da Netlify também é incorporado no build |
| `VERCEL_ENV`, `VERCEL_PROJECT_PRODUCTION_URL` | Contexto Vercel e URL canônica | Fornecidas pela Vercel | `request-safety.ts`, `astro.config.mjs` |

A política MFA dos proprietários é lida por RPC no middleware. Nenhuma variável foi configurada na Netlify nesta rodada. Sem sessão CLI/API Netlify e sem destino de banco validado, a configuração permanece pendente.

## Banco original e migrations

O Supabase informa `ACTIVE_HEALTHY` e PostgreSQL 17.6.1. O endpoint HTTPS anônimo `/rest/v1/` respondeu 401, o que confirma a resposta do gateway. Pelo conector oficial, `SELECT 1 AS ok` expirou com `Connection terminated due to connection timeout`. Isso ocorre mesmo com consulta mínima. Causa específica **NÃO DETERMINADA**. DNS da conexão direta retornou AAAA. Conexão SQL autenticada via pooler ou direta, compute, limites, incidentes, locks e sessões **NÃO VERIFICADOS**. O ambiente não dispõe de `psql`, `pg_dump`, Docker ou CLI Supabase no PATH.

O inventário anterior encontrou 39 tabelas em `public`, história com uma migration e nenhuma tabela em `alpha_private`. As tabelas públicas incluem `customers` e `service_orders`. O formato diverge do modelo privado atual. Origem exata dessas tabelas, presença de dados reais, contagens, extensões, roles e RLS do original **NÃO VERIFICADOS**.

`node scripts/check-migrations.mjs` confirmou integridade e ordem dos 47 arquivos. Os nomes, hashes e versões da homologação estão no [manifesto ordenado](docs/migrations-manifest.json). A fundação cria `alpha_private` e depende de `auth.users` e dos papéis Supabase `anon`, `authenticated`, `service_role`. Fotos dependem de `storage.buckets` e das tabelas de ordens. As migrations seguintes usam as tabelas da fundação, gateways RPC `public.alpha_*`, RLS no schema privado e grants por perfil. A última migration adiciona o gateway de saúde. Inventário por objeto e diff contra o original **NÃO VERIFICADOS**, pois não há exportação do schema original.

Backup, ensaio em cópia descartável, aplicação das 47 migrations e comparação de contagens **NÃO EXECUTADOS**. Nenhuma operação de escrita foi realizada no banco. Após obter o export, o [roteiro de operação](docs/operacao-publicacao.md#backup-e-restauração) descreve como verificar o arquivo e ensaiar a restauração isolada. Um rollback de aplicação deve restaurar somente o deploy anterior compatível. A restauração de dados exige ensaio e reconciliação antes de qualquer gravação no original.

## Validação funcional no endereço final

| Cenário | Resultado |
| --- | --- |
| Consulta válida e inválida de OS fictícia e limitação de tentativas | NÃO VERIFICADO. Banco e acesso público pendentes |
| Login de funcionário, lista, criação e atualização da OS fictícia | NÃO VERIFICADO. Banco e login de produção pendentes |
| MFA do proprietário e recusa sem segundo fator | NÃO VERIFICADO em produção. Guarda confirmada no código |
| Acesso privado sem sessão e perfil sem permissão | NÃO VERIFICADO na aplicação. A camada Netlify respondeu 401 antes do app |
| Cliente e funcionário em 390 × 844 | NÃO VERIFICADO. Fluxos de produção indisponíveis |
| Limpeza da OS fictícia | Não aplicável. Nenhuma OS de produção foi criada |

## Próximo passo para destravar o banco

**Ação exata.** No Supabase, abra o projeto original **ALPHA TECNOLOGIA → SQL Editor → New query** e rode `select 1 as ok;`. Informe apenas se retornou `1` ou apresentou timeout. Se o painel também expirar, abra **Reports → Database** para conferir se o projeto aparece pausado, com incidente ou sem capacidade disponível. Nenhuma senha ou chave é necessária para relatar o resultado.

**Motivo.** O SQL Editor testa se a indisponibilidade também ocorre no painel oficial. Se funcionar, o próximo passo é exportar o banco e ensaiar as migrations em uma cópia. Se também expirar, o problema precisa ser resolvido no projeto original antes da implantação.

**Já verificado.** Gateway HTTPS responde, consulta mínima pelo conector expira, Netlify privada responde 401 e a saúde da homologação retorna 200.

**Como confirmar.** O SQL Editor deve retornar uma linha com `ok = 1`. Após backup, ensaio, migrations e configuração em Production, a confirmação de ponta a ponta será `/saude` com HTTP 200 no endereço final, rastreio público de OS fictícia e login com MFA.
