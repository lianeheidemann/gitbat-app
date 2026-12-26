# Como o app prevê o peso do GIF

O modelo por trás do número que aparece no editor de vídeo e, no fim,
receitas para escolher as configurações. O código está em
`code/lib/core/services/size_estimator.dart`. A estimativa vale só para GIF.

## A fórmula

Um GIF é uma sequência de quadros de até 256 cores. O **primeiro** quadro é
uma imagem completa; os **demais** guardam só o retângulo que mudou.

```
bytes ≈ cabeçalho + paleta
        + largura × altura × k_chave
        + (quadros − 1) × largura × altura × k_delta
```

São dois `k` porque os dois tipos de quadro têm preços muito diferentes. Com
um só, o custo do primeiro quadro se espalhava pelos outros, e um cartão de
título parado chegava a ser previsto com quase 18 vezes o peso real.

Cada `k` é o produto de duas partes:

```
k = complexidade do vídeo × fator das configurações
```

| Parte | O que é | Como se obtém |
|---|---|---|
| Complexidade | quanto a cena se move e tem detalhe | medindo o vídeo |
| Fator | FPS, cores, suavização, escala, velocidade | por cálculo |

Por isso basta medir **uma vez por vídeo**: a medida continua valendo
enquanto você mexe nos outros controles.

Com moldura ou borda, a área em volta do vídeo só pesa no primeiro quadro,
porque não muda.

## Complexidade

Em bytes por pixel por quadro, nas **condições de referência**: 12 FPS, 256
cores, suavização equilibrada, paleta única, velocidade 1x e metade da largura
original.

| Tipo de vídeo | Complexidade |
|---|---|
| Pessoa falando, câmera parada | 0,05 – 0,10 |
| Vídeo comum de celular | 0,12 – 0,20 |
| Câmera em movimento, muita textura | 0,25 – 0,40 |
| Confete, fogos, água, chuva | 0,40 ou mais |

Antes da medição, o app deduz a complexidade pelo bitrate do arquivo original.

## Fator das configurações

Todos valem 1,0 nas condições de referência.

| Controle | Fórmula | Vale no 1º quadro? | Motivo |
|---|---|---|---|
| FPS | `(12 / fps) ^ 0,30` | não | quadros mais próximos são mais parecidos |
| Cores | `(cores / 256) ^ 0,45` | sim | menos cores comprimem melhor |
| Suavização | 0,72 a 1,55 | sim | pontilhado é ruído, e ruído comprime mal |
| Paleta | 0,95 a 1,30 | sim | paleta por quadro impede reaproveitar as cores |
| Velocidade | `velocidade ^ 0,12` | não | acelerar aumenta a diferença entre quadros |
| Escala | `(redução / 0,5) ^ 0,12` | sim | reduzir a imagem suaviza o detalhe |

Dobrar o FPS, portanto, não dobra o arquivo: aumenta cerca de 62%.

## O botão "Recalcular"

Ao tocar nele, o app:

1. escolhe 2 pontos do trecho, a 20% e a 60%;
2. converte até 1 segundo em cada ponto, com as configurações atuais;
3. converte de novo só o primeiro quadro, com a mesma paleta;
4. inverte a fórmula e obtém as duas complexidades:

   ```
   k_chave = (bytes_1_quadro − cabeçalho) / (largura × altura) ÷ fator do 1º quadro
   k_delta = (bytes_janela − bytes_1_quadro) / ((quadros − 1) × largura × altura) ÷ fator
   ```

5. junta as duas amostras com peso maior para a mais pesada, porque errar
   para cima incomoda menos.

| Origem do número | Margem mostrada |
|---|---|
| Valor médio, sem dados do vídeo | ±55% |
| Bitrate do arquivo original | ±40% |
| Medição com "Recalcular" | ±15% |

A tela de resultado compara o peso previsto com o real.

## Precisão medida

`code/tool/medir_precisao.py` converte cinco vídeos sintéticos com os mesmos
filtros do app. Condições: 400×224 px, 12 FPS, 256 cores, suavização
equilibrada, 43,1 s (517 quadros), duas amostras de 1 segundo.

| Vídeo | Real | Previsto | Erro | Com um só `k` |
|---|---|---|---|---|
| Cartão de título (parado) | 0,04 MB | 0,02 MB | −44% | **+1683%** |
| Fundo parado, objeto em movimento | 0,42 MB | 0,43 MB | +1% | +56% |
| Cena agitada | 5,29 MB | 5,32 MB | +1% | +6% |
| Gradiente em movimento | 17,81 MB | 16,62 MB | −7% | −6% |
| Ruído (não comprime) | 42,80 MB | 42,98 MB | +0% | +1% |

No cartão de título, −44% são só 17 KB. Por isso o teste cobra erro absoluto
abaixo de 100 KB e erro relativo acima disso.

Para refazer as medições, com `ffmpeg` e `ffprobe` instalados:

```bash
python3 code/tool/medir_precisao.py
```

O script imprime as constantes para colar em
`code/test/size_estimator_medicoes_test.dart`. As regras do modelo são
testadas em `code/test/size_estimator_test.dart`.

## Receitas

### O que mexer primeiro

1. **Duração**: metade do tempo, metade do peso, sem perder qualidade.
2. **Resolução**: metade da largura, um quarto do peso.
3. **FPS**: de 24 para 12 economiza cerca de 38%. Abaixo de 8, engasga.
4. **Cores**: 128 costuma bastar. Abaixo de 64 surgem faixas em céu e pele.
5. **Suavização**: por último, porque é o que mais estraga gradientes.

### Combinações

| Objetivo | Largura final | FPS | Cores | Suavização | Peso típico (5 s) |
|---|---|---|---|---|---|
| Sticker ou reação | 240 px | 12 | 128 | Leve | 300 KB – 1 MB |
| Rede social | 480 px | 12 | 256 | Equilibrado | 1,5 – 4 MB |
| Demonstração de tela | 640 px | 10 | 64 | Sem pontilhado | 1 – 3 MB |
| Qualidade máxima | 720 px | 20 | 256 | Alta | 10 – 30 MB |

### Casos especiais

- **Gravação de tela, desenho, texto:** "Sem pontilhado" e poucas cores.
- **Céu, fumaça, pele:** suavização "Alta", ou uma resolução menor.
- **Fundo parado com um objeto em movimento:** paleta "Focada no movimento".
- **Cena que muda por completo:** "Paleta por quadro", ou dois GIFs.

### A classificação do app

| Peso | Selo no editor |
|---|---|
| até 15 MB | Leve |
| de 15 a 25 MB | Moderado |
| 25 MB ou mais | Pesado |

Se o GIF passa de 2 MB por segundo, ajustar cores não resolve: corte a duração
ou a resolução.
