# Fase 1 — Fundação e administração de acessos

O institucional mantém a pré-renderização em Astro, o orçamento via WhatsApp e os links para avaliações no Google Maps. Login e painel usam o adaptador Vercel existente para executar somente as rotas internas sob demanda. O Supabase Auth gerencia senhas e MFA. O PostgreSQL gerencia permissões, auditoria e revogação.

## Ambientes e configuração inicial

O projeto original **ALPHA TECNOLOGIA** estava inativo e a consulta de tabelas retornou indisponibilidade. O projeto separado [Alpha Tecnologia Homologacao](https://supabase.com/dashboard/project/zkgxlxxhqayfuikmwxwl) foi criado na mesma organização, em São Paulo. As duas migrations desta fase foram aplicadas somente nesse projeto isolado.

1. Mantenha `alpha_private` fora dos schemas expostos pela Data API e mantenha `public` disponível para as RPCs Alpha. Aplique as migrations em ordem.
2. No Supabase Auth da homologação, habilite e-mail e senha, desabilite inscrição pública e sessões anônimas, configure SMTP para caixas de teste, habilite TOTP e confirme a política de validade de links. Autorize a URL exata de retorno da aplicação em Redirect URLs.
3. No ambiente local use `.env.local`. Em eventual Preview, configure os valores no ambiente Preview da Vercel. Use o mesmo projeto para ambas as chaves.

| Variável | Valor |
| --- | --- |
| `SUPABASE_URL` | URL do projeto de homologação |
| `SUPABASE_PUBLISHABLE_KEY` | Chave publicável desse projeto |
| `SUPABASE_SECRET_KEY` | Chave secreta desse projeto. Somente no servidor |
| `STAFF_APP_ORIGIN` | Origem HTTPS da aplicação. Em desenvolvimento local, aceita `http://127.0.0.1:4317` |

4. Em **Authentication → Emails → Templates**, aplique o [HTML do convite](../supabase/templates/invite.html) com o assunto **Seu convite para o painel | Alpha Tecnologia** e o [HTML da recuperação](../supabase/templates/recovery.html) com o assunto **Redefinição de senha | Alpha Tecnologia**. Preserve as variáveis do Supabase e mantenha a reescrita de links desativada. O formulário consome o token quando a pessoa envia a nova senha por POST.

A URL de redirecionamento enviada pela aplicação é `<STAFF_APP_ORIGIN>/acesso/senha`. Restrinja a exportação de URLs ou query strings dessas rotas em ferramentas de logs. O aplicativo retorna `no-store` e `same-origin` nas rotas de acesso.

### Conferir o arquivo de ambiente no Windows

Abra a pasta que contém o `package.json` do projeto. Nesta cópia, ela é a pasta interna `Site-alpha-tecnologia-main` dentro da pasta extraída de mesmo nome. Salve `.env.local` como texto UTF-8, sem a extensão `.txt`. Escreva `SUPABASE_SECRET_KEY` uma vez, na forma `SUPABASE_SECRET_KEY=valor`, sem alterar a URL nem a chave publicável existentes. Reinicie o servidor local depois de salvar.

```powershell
git check-ignore -v -- .env.local
node --env-file=.env.local -e "console.log(process.env.SUPABASE_SECRET_KEY?.startsWith('sb_secret_') ? 'Variável carregada' : 'Variável ausente ou inválida')"
```

Esse comando apenas verifica se a variável tem o formato esperado. O aceite exige uma resposta bem-sucedida da API administrativa de homologação e o fluxo de senha pelo painel.

### Provisionamento inicial dos proprietários

Crie as duas contas de Auth individualmente a partir das identidades verificadas de Nicolas e Pedro. Associe os UUIDs por uma conexão administrativa e forneça o convite por canal verificado. Execute essa associação uma vez por ambiente.

```sql
insert into alpha_private.staff (user_id, display_name, owner, active)
values
  ('<UUID de Nicolas>'::uuid, 'Nicolas', true, true),
  ('<UUID de Pedro>'::uuid, 'Pedro', true, true);
```

No primeiro login, cada proprietário gera um novo QR Code, lê com o autenticador e confirma os seis dígitos. No mesmo celular, expanda a chave manual. A geração substitui cadastros TOTP pendentes. Se uma chave já ativada for exposta, procure o operador autorizado do Auth para verificar a identidade e substituir o fator. A gestão administrativa exige AAL2 também no banco. Recuperar a senha não elimina a verificação em duas etapas.

## Operação pelos proprietários

1. Em **Acessos**, informe nome e e-mail em **Cadastrar funcionário** e envie o convite. O perfil começa inativo. Se um convite para uma conta ainda pendente expirar, tente novamente com o mesmo e-mail. Para conta já confirmada, oriente a pessoa a usar **Esqueci minha senha**.
2. Na ficha do funcionário, habilite Atendente, Técnico ou ambos e marque **Acesso ativo**. A permissão individual pode herdar da função, permitir ou bloquear. O bloqueio individual prevalece sobre as funções.
3. Use **Revogar sessões** para exigir novo login e manter o acesso ativo. Para desligar alguém, desmarque **Acesso ativo** e salve. A sessão anterior não recupera acesso quando a conta é reativada.
4. Use **Consultar histórico de acessos** para ver os 100 eventos mais recentes, com autor, perfil afetado, horário e alterações. Dados de auditoria ficam protegidos no banco.
5. O funcionário abre o convite ou a recuperação por e-mail, define a própria senha e entra em `/login`.

Preços, serviços, multiplicadores, taxas de análise, garantias, fornecedores e mensagens terão configuração persistida e editável no painel quando seus módulos forem implementados. Alterações rotineiras nesses valores devem dispensar SQL, mudanças de código e deploys.

## Validação

- `npm run check` e `npm run build` verificam tipos e o artefato Vercel. O institucional continua pré-renderizado.
- `supabase/tests/staff_access.sql` testa autorização e revogação em uma transação revertida. Execute como administrador no banco de teste, após as migrations.
- `node tests/staff-http.mjs "<entry.mjs da função _render>"` verifica o artefato SSR, cabeçalhos, login, cookies, bloqueio por taxa, autorização e logout. As respostas do Auth nesse teste são simuladas.
- `tests/staff-homologacao.mjs` usa contas descartáveis em projeto isolado. Exige `ALPHA_TEST_OWNER`, `ALPHA_TEST_EMPLOYEE` e `ALPHA_TEST_PASSWORD` fornecidos fora do código. Concluído contra Supabase real com login, registro de perfil, MFA, isolamento de funcionário, auditoria e revogação. O cadastro de Auth dessas contas foi feito por fixture administrativa para validar a autorização sem depender de e-mail.
- O limite do banco foi testado com a função de login autorizada para `service_role`, recusando a nona tentativa por conta na janela e bloqueando a execução por `authenticated`. Na aplicação há também um limite por IP, e a API Auth direta mantém seus próprios limites.
- O convite e a recuperação foram testados com o Supabase real. A aplicação local apontou exclusivamente para a homologação durante a definição de senha, login e verificação de permissões.


### Relatório de e-mail da homologação

| Verificação | Resultado |
| --- | --- |
| SMTP Resend | O Resend marcou convite e recuperação como **Delivered** ao destinatário autorizado no Proton. |
| Convite | Enviado pelo Supabase Dashboard. O Auth registrou a emissão e o Resend exibiu o template em português com o botão apontando para o retorno de convite. |
| Recuperação | A API do Supabase Auth retornou HTTP 200, registrou a solicitação e o Resend confirmou a entrega com o assunto em português. |
| Retorno local | O Site URL do projeto isolado aponta para `http://127.0.0.1:4317/acesso/senha`. Os dois tipos de retorno abriram o formulário local com tokens de teste sem consumir credenciais reais. A resposta inclui `Cache-Control: no-store` e `Referrer-Policy: same-origin`. |
| Chave administrativa | A substituta foi carregada do arquivo local ignorado pelo Git. A API administrativa respondeu HTTP 200. A chave anterior recebeu HTTP 401. |
| Definição inicial de senha | O token real do convite foi consumido no Supabase Auth. A conta confirmou o e-mail, definiu senha e autenticou com sucesso. |
| Recuperação e login pelo painel | A solicitação partiu do aplicativo local. O formulário aceitou o token real, redefiniu a senha e recusou a reutilização. O funcionário acessou o painel com a senha nova após ativação. |
| MFA, isolamento e revogação | O proprietário foi encaminhado para o TOTP antes da área administrativa e recebeu acesso após AAL2. O atendente recebeu HTTP 403 ao abrir a gestão de acessos. Após a revogação pelo proprietário, a sessão deixou de abrir o painel e o banco registrou o evento de auditoria. As contas temporárias deixaram a homologação sem acesso ativo. |

O ambiente utiliza Resend SMTP na porta 465 com remetente de teste `onboarding@resend.dev`. A validação de entrega se limita ao endereço associado à conta Resend e autorizado para o teste. O envio para a equipe depende de um domínio verificado no Resend. Para repetir o teste, faça o aceite do convite antes da recuperação e abra os e-mails no mesmo computador em que a aplicação local estiver rodando. [Restrição do domínio de teste no Resend](https://resend.com/docs/knowledge-base/403-error-resend-dev-domain)

O Security Advisor indicou proteção contra senhas vazadas desativada e oito avisos informativos de RLS no schema privado. As tabelas privadas usam RLS sem políticas de acesso direto de propósito. O acesso passa pelas funções autorizadas. A chave administrativa compartilhada anteriormente recebeu HTTP 401 na API Auth da homologação. Verifique a disponibilidade da proteção de senha no plano escolhido antes de liberar um ambiente de produção. [Proteção contra senhas vazadas](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection)
## Dependências e reversão

Astro foi atualizado para 7.4.14 e o adaptador Vercel para 11.0.22. A auditoria de produção passou de 13 pacotes sinalizados para 1, sem alertas críticos. Resta um alerta alto em `tar`, transitivo do instalador de binários chamado pela ferramenta de rastreamento no build. O pacote não foi encontrado na função do artefato da Vercel e as rotas não recebem arquivos tar. A exposição remanescente está na cadeia de build. [Advisory de tar](https://github.com/advisories/GHSA-7c32-79xj-j3jp)

Antes de liberar produção, valide a recuperação do banco em ambiente isolado, defina retenção para auditoria e contadores de autenticação e registre os responsáveis pela recuperação do Auth. Para reverter a aplicação, restaure o deployment anterior e confira o institucional. Preserve as migrations e o histórico. Prefira uma migration corretiva para mudanças no banco.

O aceite funcional da Fase 1 foi concluído na homologação local integrada ao Supabase hospedado. A Fase 2 depende de autorização explícita. Seu escopo inclui clientes, equipamentos, ordens de serviço, checklist, fotografias, comprovantes, dashboard e rastreamento público por link, QR Code e número da OS com código de segurança.

O formulário de login usa Referrer-Policy same-origin para preservar o Origin nos envios nativos. A verificação continua rejeitando origem nula ou externa. O envio foi conferido no navegador local com credenciais fictícias. A origem local atual é http://localhost:4321.

## Acesso temporário simplificado na homologação

Por solicitação do proprietário, a homologação utiliza login com e-mail e senha sem exigir TOTP. A política privada owner_access_policy guarda require_mfa=false apenas nesse ambiente. A migration inicia a política com true para novos ambientes. Para reativar a exigência na homologação, um operador administrativo deve configurar require_mfa=true. A aplicação consulta a mesma política usada pelas funções do banco. O teste transacional confirmou acesso de proprietário com AAL1 no modo temporário e recusa de AAL1 ao reativar a exigência.
