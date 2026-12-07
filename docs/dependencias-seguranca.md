# Revisão de dependências — 07/12/2026

`tar@7.5.24` apresentava alerta alto na cadeia Vercel adapter → NFT → node-pre-gyp. A correção publicada é da linha 8 e remove callbacks/streams da API anterior. [Advisory](https://github.com/advisories/GHSA-7c32-79xj-j3jp), [changelog](https://github.com/isaacs/node-tar/blob/main/CHANGELOG.md).

O override é restrito a `@mapbox/node-pre-gyp → tar@8.1.4`, sem alterar o adapter ou instalar outra integração. O projeto usa node-pre-gyp apenas pela localização de binários do NFT: o build e o rastreamento da função real passaram sem carregar tar. `tests/build-dependencies.cjs` recusa seu carregamento e as rotinas antigas de instalação/empacotamento. **Essas rotinas CLI antigas não são compatíveis com o override e não devem ser executadas**; se alguma dependência futura passar a utilizá-las, revisar/remover o override e atualizar o consumidor antes de prosseguir.

Resultados: npm audit completo e omit=dev com zero vulnerabilidades; Astro check e build aprovados. Não houve `audit fix --force`. Zero alertas conhecidos não significa ausência garantida de vulnerabilidades. Repetir a auditoria antes de publicar e a cada atualização de dependências; preferir remover o override quando o upstream suportar oficialmente a API nova.
