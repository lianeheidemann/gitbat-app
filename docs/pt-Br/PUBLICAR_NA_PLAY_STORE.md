# Publicar na Google Play Store

Do zero ao app no ar. As regras da loja foram conferidas em **agosto de
2026** e mudam todo ano: confira os [links oficiais](#links-oficiais) antes de
cada envio.

## Status das etapas

- ✅ Concluída
- 🟡 Parcialmente concluída
- ⬜ Pendente
- ⚪ A confirmar

Os indicadores refletem o que está documentado ou confirmado até o momento. A conta de desenvolvedor foi iniciada, mas a verificação precisa ser confirmada; a geração de APKs não comprova a geração de um AAB assinado.

## Visão geral

| Etapa | Tempo | Custo |
|---|---|---|
| Preparar o computador e compilar | 1 a 3 horas | grátis |
| Conta de desenvolvedor | 15 min + 1 a 3 dias de verificação | US$ 25, uma vez |
| Ficha da loja | 2 a 4 horas | grátis |
| **Teste fechado: 12 pessoas, 14 dias** | **no mínimo 14 dias** | grátis |
| Revisão | 1 a 7 dias | grátis |

Conte com 3 a 5 semanas. O teste fechado é o que mais demora: convide as
pessoas já.

Você vai precisar de: uma conta Google permanente, cartão internacional,
documento de identidade, comprovante de endereço e 12 testadores.

## 1. ⚪ Preparar o computador

1. Instale o **Flutter 3.47.0**, a mesma versão do CI:
   <https://docs.flutter.dev/get-started/install>
2. Instale o **Android Studio**. No *SDK Manager*, marque **Android 16 (API
   36)**, **NDK (Side by side)** e **Android SDK Command-line Tools**.
3. Rode `flutter doctor` e resolva o que aparecer com ✗. As licenças se
   aceitam com `flutter doctor --android-licenses`.

## 2. ⚪ Rodar o projeto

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

## 3. ✅ Identidade do app

| Item | Valor | Onde fica |
|---|---|---|
| `applicationId` | `br.com.lianeheidemann.videotogif` | `code/android/app/build.gradle.kts` |
| Nome visível | GitBat | `code/android/app/src/main/AndroidManifest.xml` |
| Ícone | pronto, em todas as densidades | `code/android/app/src/main/res/` |

> **Nunca mude o `applicationId`**, mesmo com o nome antigo do app. Trocá-lo
> cria outro app, que não atualiza o instalado.

Para mudar o ícone, edite e rode `code/tool/gerar_icones.py`
([detalhes](../loja/FICHA_DA_LOJA.md#imagens)).

## 4. ⚪ Chave de assinatura

A chave prova que as atualizações vêm de você. Se já existe uma, mesmo com
nome antigo como `chave-upload-videotogif.jks`, **continue usando a mesma**.

> Gere a chave no seu computador, nunca em nuvem, CI ou máquina temporária.

```bash
keytool -genkeypair -v \
  -keystore ~/chave-upload-gitbat.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

O `keytool` vem com o Android Studio, em `jbr/bin/`. Para conferir a chave:

```bash
keytool -list -v -keystore ~/chave-upload-gitbat.jks
```

Copie `code/android/key.properties.example` para
`code/android/key.properties` e preencha:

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

## 5. 🟡 Gerar o pacote

A loja aceita só **AAB**, não APK. Há dois caminhos.

### No seu computador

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

Sem os segredos, os APKs saem com a chave de depuração, só para teste, e o AAB
não é gerado.

> Quem pode alterar workflows no repositório consegue extrair a chave. Dê
> acesso de escrita a poucas pessoas ou gere o AAB só no seu computador.

### Número da versão

Em `code/pubspec.yaml`, `version: 1.3.0+43` significa nome `1.3.0` e
`versionCode` 43. A loja recusa um `versionCode` que não seja maior que o
anterior.

| Onde compila | `versionCode` |
|---|---|
| No computador | o número depois do `+`; aumente a cada envio |
| No GitHub | o número da execução do workflow, que cresce sozinho |

Se alternar entre os dois, confira na Play Console qual foi o último usado.

## 6. 🟡 Criar a conta

1. Acesse <https://play.google.com/console/signup> e escolha **conta pessoal**.
2. Pague os US$ 25.
3. Envie o documento e o endereço para verificação.

O Google pode mostrar dados de contato do desenvolvedor na ficha do app. Veja
antes quais dados ficam públicos.

## 7. 🟡 Preencher as fichas

Em **Criar app**, a Console lista as tarefas obrigatórias.

| Tarefa | O que usar |
|---|---|
| Textos, imagens e capturas | [`FICHA_DA_LOJA.md`](../loja/FICHA_DA_LOJA.md) |
| Segurança dos dados, público, anúncios, classificação | [respostas prontas](../loja/FICHA_DA_LOJA.md#respostas-dos-formulários) |
| Política de privacidade | [`POLITICA_DE_PRIVACIDADE.md`](POLITICA_DE_PRIVACIDADE.md), publicada numa URL pública (GitHub Pages, por exemplo) |

Não marque "crianças" no público-alvo: isso ativa regras bem mais rígidas.

O app não pede permissões sensíveis, porque usa o seletor de arquivos do
Android. Uma galeria própria exigiria justificar o acesso a fotos e vídeos.

## 8. ⬜ Teste fechado

Obrigatório para contas pessoais criadas depois de 13/11/2023: **12 testadores
inscritos por 14 dias seguidos**, usando o app de verdade.

1. Em **Teste → Teste fechado**, crie uma faixa e envie o AAB.
2. Adicione os e-mails das contas Google dos testadores.
3. Envie o link de aceitação. Cada pessoa aceita e instala **pela Play Store**.
4. Peça que usem o app com frequência e contem o que encontraram.

Convide 15 pessoas ou mais, para ter folga se alguém desistir.

## 9. ⬜ Publicar

1. Depois dos 14 dias, toque em **Solicitar acesso à produção**.
2. Conte o que aprendeu no teste e o que mudou. Respostas genéricas são
   recusadas.
3. Aprovado o acesso, vá em **Produção → Criar nova versão**, envie o AAB,
   revise e inicie o lançamento.

## 10. ⬜ Depois de publicar

- **Atualizações:** use sempre um `versionCode` maior.
- **Travamentos:** acompanhe em *Android vitals*. Acima de 1,09% dos usuários,
  o app perde visibilidade.
- **`targetSdk`:** desde 31/08/2026 a loja exige API 36, que o projeto já usa.
  A exigência sobe cerca de uma vez por ano.
- **Política de privacidade:** a URL precisa continuar no ar.

## Checklist

Pronto no repositório:

- [x] Ícone e gráfico de destaque
- [x] Textos da ficha e respostas dos formulários
- [x] Modelo da política de privacidade
- [x] Aviso de licença do FFmpeg no app ([`LICENCAS.md`](LICENCAS.md))
- [x] `targetSdk = 36`

Depende de você:

- [ ] Chave criada, com cópia em dois lugares
- [ ] AAB gerado com `versionCode` maior que o anterior
- [ ] Versão de release testada num celular
- [ ] De 2 a 8 capturas de tela
- [ ] Política de privacidade publicada
- [ ] Formulários respondidos
- [ ] 12 ou mais testadores no teste fechado

## Links oficiais

- [Play Console](https://play.google.com/console)
- [Exigência de API de destino](https://support.google.com/googleplay/android-developer/answer/11926878)
- [Teste fechado com 12 testadores](https://support.google.com/googleplay/android-developer/answer/14151465)
- [Segurança dos dados](https://support.google.com/googleplay/android-developer/answer/10787469)
- [Imagens da ficha](https://support.google.com/googleplay/android-developer/answer/9866151)
- [Assinatura de apps Flutter](https://docs.flutter.dev/deployment/android)
