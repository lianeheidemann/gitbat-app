# Publicar na Google Play Store

Do zero ao app no ar. As regras da loja foram conferidas em **agosto de
2026** e mudam todo ano: confira os [links oficiais](#links-oficiais) antes de
cada envio.

## Situação

✅ feita · 🟡 em parte · ⬜ falta fazer · ➖ opcional

| | Etapa | Por quê | Tempo |
|---|---|---|---|
| ➖ | [1. Preparar o computador](#-etapa-1--preparar-o-computador) | o GitHub já compila o app | 1 a 3 horas |
| ➖ | [2. Rodar o projeto](#-etapa-2--rodar-o-projeto) | só para compilar no computador | minutos |
| ✅ | [3. Identidade do app](#-etapa-3--identidade-do-app) | nome, `applicationId` e ícone prontos | — |
| ⬜ | [4. Chave de assinatura](#-etapa-4--chave-de-assinatura) | **próxima:** a chave ainda não existe | 15 min |
| 🟡 | [5. Gerar o pacote](#-etapa-5--gerar-o-pacote) | APKs prontos; o AAB depende da etapa 4 | 30 min |
| 🟡 | [6. Criar a conta](#-etapa-6--criar-a-conta) | conta criada; falta confirmar a verificação | 1 a 3 dias |
| 🟡 | [7. Preencher as fichas](#-etapa-7--preencher-as-fichas) | textos e imagens prontos; faltam capturas, política e formulários | 2 a 4 horas |
| ⬜ | [8. Teste fechado](#-etapa-8--teste-fechado) | depende das etapas 5 e 7 | **no mínimo 14 dias** |
| ⬜ | [9. Publicar](#-etapa-9--publicar) | depende da etapa 8 | 1 a 7 dias |
| ⬜ | [10. Depois de publicar](#-etapa-10--depois-de-publicar) | começa com o app na loja | contínuo |

**Próxima: etapa 4**, criar a chave. Sem ela, o app não pode ir para a loja.

O teste fechado é o que mais demora: convide as 12 pessoas já. O único custo é
a conta de desenvolvedor, US$ 25, pagos uma vez.

Ao concluir uma etapa, troque o ícone e o motivo aqui e no título dela, neste
guia e na [versão em inglês](../en/PUBLISHING_TO_THE_PLAY_STORE.md).

## ➖ Etapa 1 — Preparar o computador

> **Opcional:** o GitHub já compila o app. Só é preciso para compilar no seu
> computador.

1. Instale o **Flutter 3.47.0**, a mesma versão do CI:
   <https://docs.flutter.dev/get-started/install>
2. Instale o **Android Studio**. No *SDK Manager*, marque **Android 16 (API
   36)**, **NDK (Side by side)** e **Android SDK Command-line Tools**.
3. Rode `flutter doctor` e resolva o que aparecer com ✗. As licenças se
   aceitam com `flutter doctor --android-licenses`.

## ➖ Etapa 2 — Rodar o projeto

> **Opcional:** depende da etapa 1 e só serve para testar mudanças no seu
> computador.

Com o celular conectado e a depuração USB ligada:

```bash
git clone https://github.com/lianeheidemann/gitbat-app.git
cd gitbat-app/code
flutter pub get
flutter test
flutter run
```

Se houver erro de NDK, instale a versão indicada em `ndkVersion`, no arquivo
`code/android/app/build.gradle.kts`.

## ✅ Etapa 3 — Identidade do app

> **Feita:** o nome, o `applicationId` e o ícone estão prontos no projeto.

| Item | Valor | Onde fica |
|---|---|---|
| `applicationId` | `br.com.lianeheidemann.videotogif` | `code/android/app/build.gradle.kts` |
| Nome visível | GitBat | `code/android/app/src/main/AndroidManifest.xml` |
| Ícone | pronto, em todas as densidades | `code/android/app/src/main/res/` |

> **Nunca mude o `applicationId`**, mesmo com o nome antigo do app. Trocá-lo
> cria outro app, que não atualiza o instalado.

Para mudar o ícone, edite e rode `code/tool/gerar_icones.py`
([detalhes](../loja/FICHA_DA_LOJA.md#imagens)).

## ⬜ Etapa 4 — Chave de assinatura

> **Falta:** a chave ainda não foi criada. É a próxima etapa.

- [ ] Chave criada
- [ ] Arquivo e senha guardados em dois lugares

A chave prova que as atualizações vêm de você. Se já existe uma, mesmo com
nome antigo como `chave-upload-videotogif.jks`, **continue usando a mesma**.

> Gere a chave no seu computador, nunca em nuvem, CI ou máquina temporária.

```bash
keytool -genkeypair -v \
  -keystore ~/chave-upload-gitbat.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

O `keytool` vem com o Java. Se você não tem o Android Studio, basta instalar o
[JDK](https://adoptium.net). No Windows, rode os comandos no Git Bash. Para
conferir a chave:

```bash
keytool -list -v -keystore ~/chave-upload-gitbat.jks
```

Para compilar pelo GitHub, siga para a [etapa 5](#-etapa-5--gerar-o-pacote). Só
se for compilar no seu computador, copie `code/android/key.properties.example`
para `code/android/key.properties` e preencha:

```properties
storePassword=a-senha-que-voce-escolheu
keyPassword=a-mesma-senha
keyAlias=upload
storeFile=/caminho/completo/para/chave-upload-gitbat.jks
```

> **Nunca** envie o `.jks` nem o `key.properties` para o Git (o `.gitignore`
> já bloqueia os dois). Guarde o `.jks` e a senha em dois lugares seguros.

Com o Play App Signing, padrão em apps novos, o Google guarda a chave final.
Se você perder a sua chave de upload, pode pedir a troca ao suporte.

## 🟡 Etapa 5 — Gerar o pacote

> **Em parte:** o GitHub já gera os APKs. O AAB, que vai para a loja, depende da
> etapa 4.

- [x] APKs gerados pelo GitHub
- [x] `targetSdk = 36`, exigido pela loja
- [ ] Segredos da assinatura cadastrados no GitHub
- [ ] AAB gerado com `versionCode` maior que o anterior
- [ ] Versão de release testada num celular

A loja aceita só **AAB**, não APK. O GitHub gera os dois.

### Pelo GitHub

O workflow `release.yml` testa, compila e publica um Release. Ele roda quando:

- uma tag `v*` é enviada: `git tag v1.3.1 && git push origin v1.3.1`;
- um push na `main` altera `code/pubspec.yaml` ou o próprio `release.yml`;
- você o inicia em **Actions → Release → Run workflow**.

| Arquivo do Release | Uso |
|---|---|
| `gitbat-<versão>-arm64-v8a.apk` | celulares atuais |
| `gitbat-<versão>-armeabi-v7a.apk` | aparelhos antigos, de 32 bits |
| `gitbat-<versão>-universal.apk` | qualquer aparelho, porém maior |
| `gitbat-<versão>.aab` | Play Console (só com a assinatura configurada) |

Para configurar a assinatura, converta a chave em texto:

```bash
base64 -w0 ~/chave-upload-gitbat.jks > chave-base64.txt
# no macOS: base64 -i ~/chave-upload-gitbat.jks -o chave-base64.txt
```

Em **Settings → Secrets and variables → Actions**, crie os segredos abaixo e
depois apague o `chave-base64.txt`.

| Segredo | Conteúdo |
|---|---|
| `KEYSTORE_BASE64` | todo o conteúdo de `chave-base64.txt` |
| `KEYSTORE_PASSWORD` | senha do arquivo |
| `KEY_PASSWORD` | senha da chave |
| `KEY_ALIAS` | `upload` |

Depois, inicie o workflow de novo. O Release passa a trazer o AAB.

Sem os segredos, o AAB não é gerado, e cada Release sai com uma chave de
depuração diferente. O APK não instala por cima do anterior: é preciso
desinstalar antes, o que apaga os itens importados no app.

> Quem pode alterar workflows no repositório consegue extrair a chave. Dê
> acesso de escrita a poucas pessoas ou gere o AAB só no seu computador.

### No seu computador (alternativa)

De dentro de `code/`:

```bash
flutter build appbundle --release
```

O arquivo sai em `code/build/app/outputs/bundle/release/app-release.aab`.
Antes de enviar, teste no celular a versão de release:

```bash
flutter build apk --release
flutter install --release
```

Se ela travar ao converter e a de depuração não, confira as regras do FFmpeg
em `code/android/app/proguard-rules.pro`.

### Número da versão

Em `code/pubspec.yaml`, `version: 1.3.0+43` significa nome `1.3.0` e
`versionCode` 43. A loja recusa um `versionCode` que não seja maior que o
anterior.

| Onde compila | `versionCode` |
|---|---|
| No computador | o número depois do `+`; aumente a cada envio |
| No GitHub | o número da execução do workflow, que cresce sozinho |

Se alternar entre os dois, confira na Play Console qual foi o último usado.

## 🟡 Etapa 6 — Criar a conta

> **Em parte:** a conta já foi criada. Falta confirmar se o Google concluiu a
> verificação.

- [x] Conta criada
- [ ] Verificação de identidade concluída

1. Acesse <https://play.google.com/console/signup> e escolha **conta pessoal**.
2. Pague os US$ 25.
3. Envie o documento e o endereço para verificação.

O Google pode mostrar dados de contato do desenvolvedor na ficha do app. Veja
antes quais dados ficam públicos.

## 🟡 Etapa 7 — Preencher as fichas

> **Em parte:** o material do projeto está pronto. Falta o que depende de você.

- [x] Textos da ficha e respostas dos formulários
- [x] Ícone e gráfico de destaque
- [x] Modelo da política de privacidade
- [x] Aviso de licença do FFmpeg no app ([`LICENCAS.md`](LICENCAS.md))
- [ ] De 2 a 8 capturas de tela
- [ ] Política de privacidade publicada
- [ ] Formulários respondidos na Play Console

Em **Criar app**, a Console lista as tarefas obrigatórias.

| Tarefa | O que usar |
|---|---|
| Textos, imagens e capturas | [`FICHA_DA_LOJA.md`](../loja/FICHA_DA_LOJA.md) |
| Segurança dos dados, público, anúncios, classificação | [respostas prontas](../loja/FICHA_DA_LOJA.md#respostas-dos-formulários) |
| Política de privacidade | [`POLITICA_DE_PRIVACIDADE.md`](POLITICA_DE_PRIVACIDADE.md), publicada numa URL pública (GitHub Pages, por exemplo) |

Não marque "crianças" no público-alvo: isso ativa regras bem mais rígidas.

O app não pede permissões sensíveis, porque usa o seletor de arquivos do
Android. Uma galeria própria exigiria justificar o acesso a fotos e vídeos.

## ⬜ Etapa 8 — Teste fechado

> **Falta:** depende das etapas 5 e 7.

- [ ] 12 ou mais testadores inscritos
- [ ] 14 dias seguidos de teste

Obrigatório para contas pessoais criadas depois de 13/11/2023: **12 testadores
inscritos por 14 dias seguidos**, usando o app de verdade.

1. Em **Teste → Teste fechado**, crie uma faixa e envie o AAB.
2. Adicione os e-mails das contas Google dos testadores.
3. Envie o link de aceitação. Cada pessoa aceita e instala **pela Play Store**.
4. Peça que usem o app com frequência e contem o que encontraram.

Convide 15 pessoas ou mais, para ter folga se alguém desistir.

## ⬜ Etapa 9 — Publicar

> **Falta:** depende dos 14 dias da etapa 8.

- [ ] Acesso à produção aprovado
- [ ] Versão enviada e lançada

1. Depois dos 14 dias, toque em **Solicitar acesso à produção**.
2. Conte o que aprendeu no teste e o que mudou. Respostas genéricas são
   recusadas.
3. Aprovado o acesso, vá em **Produção → Criar nova versão**, envie o AAB,
   revise e inicie o lançamento.

## ⬜ Etapa 10 — Depois de publicar

> **Falta:** começa quando o app estiver na loja.

- **Atualizações:** use sempre um `versionCode` maior.
- **Travamentos:** acompanhe em *Android vitals*. Acima de 1,09% dos usuários,
  o app perde visibilidade.
- **`targetSdk`:** desde 31/08/2026 a loja exige API 36, que o projeto já usa.
  A exigência sobe cerca de uma vez por ano.
- **Política de privacidade:** a URL precisa continuar no ar.

## Links oficiais

- [Play Console](https://play.google.com/console)
- [Exigência de API de destino](https://support.google.com/googleplay/android-developer/answer/11926878)
- [Teste fechado com 12 testadores](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Segurança dos dados](https://support.google.com/googleplay/android-developer/answer/10787469)
- [Imagens da ficha](https://support.google.com/googleplay/android-developer/answer/9866151)
- [Assinatura de apps Flutter](https://docs.flutter.dev/deployment/android)
