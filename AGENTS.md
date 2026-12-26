# Instruções para agentes

## Branch preferencial: `develop`

Quando for pedida uma edição, faça-a primeiro na branch `develop`:
parta da versão mais recente dela e envie os commits para ela.
Só use outra branch, inclusive a `main`, se isso for pedido.

## Onde fica cada coisa

- `code/`: o projeto Flutter inteiro. Rode os comandos `flutter` e `dart`
  de dentro dela.
- `docs/`: documentação e, em `docs/loja/`, o material da Play Store.
- `.github/workflows/`: CI e publicação (o GitHub exige que fique na raiz).

## Antes de mudar o código

Antes de qualquer mudança nova no código, pense sempre em:

- **Versionamento:** commits pequenos e com um só assunto, com mensagem que
  explique o que mudou. Avalie se a mudança afeta a versão do app
  (`code/pubspec.yaml`) ou dados já salvos no aparelho.
- **Reusabilidade:** procure primeiro o que já existe (`code/lib/core/`) e
  reaproveite, em vez de duplicar.
- **Modularização:** cada arquivo com uma responsabilidade. O que é comum a
  várias telas fica em `code/lib/core/`; o que é de uma só, em
  `code/lib/features/<ferramenta>/`. `core/` e `app/` não importam `features/`.
- **Refatoração:** se o código atual dificulta a mudança, melhore-o antes,
  sem alterar o comportamento e em commit separado.
- **Manutenibilidade:** nomes claros, código simples, comentários que
  expliquem o porquê, e testes para o comportamento novo ou alterado.
