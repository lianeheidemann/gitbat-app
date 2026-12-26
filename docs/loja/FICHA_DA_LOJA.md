# Ficha da loja

Textos prontos para colar na Play Console, dentro dos limites de caracteres.
Versão em inglês: [`../en/STORE_LISTING.md`](../en/STORE_LISTING.md).

## Nome do app (até 30 caracteres)

```
GitBat
```

## Descrição curta (até 80 caracteres)

```
Crie GIF, WebP, SVG e montagens animadas no celular, sem internet.
```

## Descrição completa (até 4000 caracteres)

```
Crie GIFs, WebPs animados, SVGs e montagens direto no celular, sem enviar nada para a internet.

VÍDEO PARA GIF, WEBP OU MP4
• Corte o trecho e o enquadramento, gire e espelhe
• Velocidade de 0,25x a 4x e de 5 a 24 quadros por segundo
• Resolução em porcentagem do vídeo original
• Molduras, bordas, texto, stickers e ajuste de cor
• Peso previsto do GIF antes de converter; toque em "Recalcular" para medir com o seu próprio vídeo

EDITAR IMAGEM
• Recorte, giro, borda e molduras de celular e navegador
• Aumente a área em volta da foto sem cortar nem redimensionar
• Pincel, transparência e borracha mágica para remover objetos
• Ajuste de cor, stickers e texto

EDITAR SVG
• Recorte, gire, mude cores, desenhe e escreva
• Salve como SVG, sem perder qualidade, ou como imagem PNG ou WebP

MONTAGEM
• Grades prontas ou áreas do seu jeito
• Fundo transparente, de cor ou de imagem
• Stickers, texto com suas próprias fontes e pincel em cada foto
• Com um GIF ou WebP animado, a montagem inteira sai animada

CONVERTER FORMATO
• De MP4, GIF ou WebP animado para GIF, WebP ou MP4
• Escolha quantas vezes a animação se repete no MP4

FUNDO TRANSPARENTE
GIF, WebP, PNG e SVG podem sair sem fundo, prontos para usar em qualquer página.

DO SEU JEITO
Tema claro ou escuro e 33 paletas de cores. Desfaça e refaça à vontade.

PRIVACIDADE DE VERDADE
Tudo acontece no seu aparelho. O app não tem permissão de acesso à internet, não coleta dados e não pede acesso à galeria: ele abre apenas os arquivos que você escolhe.

FORMATOS ACEITOS
Vídeo: MP4, MOV, AVI, MKV, WEBM e 3GP. Imagem: JPG, PNG, WebP, GIF e SVG.

Os vídeos MP4 são criados sem som.

Sem anúncios. Sem cadastro. Sem cobrança.
```

## Imagens

| Item | Especificação | Situação |
|---|---|---|
| Ícone | PNG, 512×512 | pronto: `docs/loja/icone_512.png` |
| Gráfico de destaque | 1024×500 | pronto: `docs/loja/grafico_destaque_1024x500.png` |
| Capturas de tela | de 2 a 8; lado menor ≥ 320 px, maior ≤ 3840 px | falta tirar |

Para gerar de novo o ícone e o gráfico, na raiz do repositório:

```bash
pip install Pillow
python3 code/tool/gerar_icones.py
```

O script também refaz o ícone do app em todas as densidades.

### Roteiro das capturas

1. Tela inicial com as cinco ferramentas
2. Vídeo: editor com o peso previsto
3. Editar imagem: foto com moldura de celular
4. Montagem com fundo transparente
5. Editar SVG com a aba de cor aberta
6. Converter formato

Com o celular conectado por USB:

```bash
# limpa a barra de status
adb shell settings put global sysui_demo_allowed 1
adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 1000
adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false

adb exec-out screencap -p > captura1.png

# devolve a barra ao normal
adb shell am broadcast -a com.android.systemui.demo -e command exit
```

## Respostas dos formulários

Valem para o app como está neste repositório. Mudam se ele passar a ter
anúncios, analytics ou envio para servidor.

| Formulário | Resposta |
|---|---|
| Segurança dos dados: coleta ou compartilha dados? | Não |
| Anúncios | Não contém |
| Acesso ao app | Todas as funções disponíveis, sem login |
| Público-alvo | 13 anos ou mais |
| Classificação de conteúdo (IARC) | "Não" em tudo; resultado esperado: Livre / 3+ |
| Notícias, finanças, saúde, governo | Não |
| Permissões sensíveis | Nenhuma |
| Política de privacidade | URL pública com o texto de [`../pt-Br/POLITICA_DE_PRIVACIDADE.md`](../pt-Br/POLITICA_DE_PRIVACIDADE.md) |

## Categoria

- **Categoria:** Ferramentas
- **Tags sugeridas:** GIF, conversor de vídeo, editor de imagem, montagem
