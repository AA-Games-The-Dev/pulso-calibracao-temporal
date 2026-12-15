# Execução dos ensaios

Os comandos partem da raiz do repositório e usam a pasta `saida` criada por `python reproduzir.py` na [geração dos gráficos](../README.md). Basta executar esse comando uma vez.

## Média, mediana e reutilização

```sh
python experimentos/sensibilidade.py --output saida/sensibilidade.json
python experimentos/mediana.py --output saida/mediana.json
node experimentos/reuso.cjs saida/reuso
```

O primeiro ensaio usa o mesmo conjunto de toques para calcular a média e a mediana em [11 cenários](../dados/sensibilidade/plano.json). O segundo refaz o pareamento pelos tempos registrados em [12 partidas](../dados/mediana/logs.zip). Em 11 delas foi possível calcular uma mediana retrospectiva. Dez chegaram à confirmação de Fine. Na partida sem transição, o valor em uso permaneceu em zero.

No ensaio de reutilização, o candidato já está definido quando começa a simulação. A pergunta é se vale a pena mantê-lo para outra partida. O programa usa as funções de validação do jogo com as operações de vetor adaptadas para o Node.js. A versão usada foi a 22.14.0. O programa compara os trechos extraídos, as decisões e os resultados com os [registros de novembro](../dados/reuso/resultados.json). Os arquivos GML completos têm versões diferentes. Os trechos usados nessa simulação coincidem.

## Comparação com o AutoSync Song

O comparador usa Python e um compilador C++17. No Windows, pode usar o compilador instalado no WSL. A comparação de dezembro usou GCC 13.3.0 no Ubuntu 24.04. O [trecho do StepMania](autosync/stepmania_upstream.inc) corresponde à revisão [f1ebe8d](https://github.com/stepmania/stepmania/tree/f1ebe8d9d82b8272ddc2c63967780db28430e370). O arquivo mantém os créditos do código original e o repositório inclui as [licenças](autosync/stepmania_licenses.txt).

### Windows

```sh
python experimentos/autosync/pulso.py
python experimentos/autosync/stepmania_verify.py dados/autosync/pulso_native.jsonl.gz dados/autosync/pulso_novo.jsonl.gz
python experimentos/autosync/comparar.py --saida saida/autosync
python experimentos/autosync/verificar_resultados.py saida/autosync --historico dados/autosync/pulso_native.jsonl.gz --novos dados/autosync/pulso_novo.jsonl.gz
```

O [procedimento no Windows](autosync/protocolo.md) explica por que 134 partidas válidas deram origem a 158 continuações. Em `pares.csv`, a coluna `delta_med_abs` traz a diferença entre o erro do PULSO e o erro do AutoSync Song, em milissegundos. Valores negativos indicam menor erro do PULSO. Uma célula vazia na coluna da primeira nota corrigida indica que o método não mudou o alvo.

### Navegador

```sh
python experimentos/autosync/web_validar.py dados/autosync/web_inputs.zip dados/autosync/web_runs --report saida/navegador.json
python experimentos/autosync/web_releitura.py dados/autosync/web_runs saida/navegador.json
```

Os comandos usam os [seis registros da versão 13](../dados/autosync/web_runs). O [procedimento do navegador](autosync/web_protocolo.md) descreve como as partidas foram pareadas. O script `web_ensaio.cjs` registra a automação utilizada. Uma nova sessão requer o pacote completo da versão 13, Chrome e Playwright. A distribuição inclui o mapa e a identificação da compilação, suficientes para reler os dados.

## Execução de um cenário no GameMaker

```sh
python experimentos/gerar_audio.py
python experimentos/executar_caso.py --listar
python experimentos/executar_caso.py --dezembro --listar
```

1. O primeiro comando gera os dois arquivos WAV que faltam no projeto. O metrônomo tem 70 segundos e segue as 96 notas do [mapa técnico](../gamemaker/datafiles/charts/tutorial_chart.json).
2. No GameMaker, abra [TCC auto calibration.yyp](../gamemaker/TCC%20auto%20calibration.yyp), selecione Windows, VM e a configuração Default. Gere o pacote ZIP e extraia o conteúdo em uma pasta chamada `bin` na raiz do repositório. A matriz de julho usou o runtime 2024.14.4.268. Os dez casos de dezembro usaram o 2026.0.0.23.
3. Para executar o exemplo abaixo, use um perfil de teste do Windows sem outra instância do jogo aberta. O programa recusa a execução se já existir a pasta `%LOCALAPPDATA%\TCC_auto_calibration` ou a pasta de saída. Os arquivos da partida permanecem no perfil depois do teste.

```powershell
python experimentos/executar_caso.py baseline_zero_fps60 --exe "bin\TCC auto calibration.exe" --saida partida-local --perfil-de-teste
```

O programa copia o pedido, o resultado e o registro da partida, quando ela chegou a começar. Para executar um dos [dez cenários de dezembro](../dados/autosync/cenarios.json), o parâmetro `--dezembro` seleciona essa série. A confirmação de um cenário depende da decisão prevista para ele. A recusa do ajuste pode ser o resultado esperado.

O identificador do áudio no código histórico é fixo. Uma execução com o metrônomo precisa ser distinguida das partidas de julho, ainda que o registro apresente o mesmo identificador. Os comandos de análise usam os dados arquivados.

O [executor original da matriz](../gamemaker/tools/run_auto_calibration_stress_matrix.ps1) depende de quatro programas auxiliares externos. Duas versões de julho não foram recuperadas. Por isso, o programa em Python executa um caso por vez a partir do jogo compilado. Ele confere a identidade e os julgamentos da partida, sem refazer a auditoria do compilador da matriz original.

## Coleta das partidas de 99 notas no Windows

Na comparação com a mediana simples (Seção 4.6.1), o jogo recebeu o mesmo mapa nas 12 partidas. Na primeira, a aquisição ia até a nota 83. Nas outras 11, o jogo encerrou a aquisição na nota 80 e continuou a julgar as três notas de transição. A [função que separa os trechos](coleta/mediana/transition_probe.gml) usa os tempos das notas para fazer essa divisão.

O comando abaixo confere, na ordem da coleta, os parâmetros dos 12 cenários com os [pedidos de novembro](../dados/mediana/logs.zip). Essa conferência usa PowerShell 7 e Python.

```powershell
pwsh -NoProfile -File experimentos/coleta/mediana/run_frozen_matrix.ps1 -Conferir
```

Para uma nova execução, [prepare.py](coleta/mediana/prepare.py) aplica as rotinas de coleta ao projeto da defesa. O programa confere o mapa de *Swing Wave* pelo SHA-256 e gera um metrônomo de 69,12 s. Os registros usados na Tabela 4.7 são os das partidas de novembro com a gravação original.

```powershell
python experimentos/coleta/mediana/prepare.py saida/projeto99
```

No GameMaker, abra `saida/projeto99/PulsoMediana.yyp` e gere o ZIP para Windows, VM, configuração Default. A série de novembro usou o runtime 2026.0.0.23. Extraia o pacote em `bin/mediana`. A execução requer um perfil de teste do Windows sem a pasta `%LOCALAPPDATA%\PulsoMediana` e sem outra instância do jogo aberta.

```powershell
pwsh -NoProfile -File experimentos/coleta/mediana/run_frozen_matrix.ps1 -Exe bin/mediana/PulsoMediana.exe -Saida saida/partidas99 -PerfilDeTeste
```

O [executor](coleta/mediana/run_frozen_matrix.ps1) abre [uma partida por vez](coleta/mediana/run_case.ps1). Cada partida começa sem o ajuste da anterior. O programa conserva a pasta de cada execução com o identificador da partida e [confere](coleta/mediana/audit_case.py) os julgamentos, os tempos, o ajuste e a decisão de gravá-lo.

## Coleta no navegador

Os [registros de HTML5](../dados/html5/ensaios.zip) reúnem três ensaios. O comando `python reproduzir.py` lê esses arquivos sem abrir o jogo.

| Seção | Ensaio | Arquivos de coleta |
| --- | --- | --- |
| 4.4.4 | Transição entre aquisição e validação, com 11 execuções em oito cenários | [Rotina do GameMaker](coleta/html5/web_probe_harness.gml) e [cenários](coleta/html5/cases.json) |
| 4.4.5 | Controle e Auto na versão 9, com 88 notas por partida | [Entrada pelo teclado](coleta/navegador/entrada.cjs), opção `teclado` |
| 4.4.6 | Cinco métodos no mapa Fácil de *Swing Wave* | [Roteiro e interrupções](coleta/navegador/entrada.cjs), opções `06`, `07` e `08` |

No primeiro ensaio, o próprio jogo programou os toques. A rotina em GML fazia parte da compilação HTML5 usada nessa série. Ao iniciar um caso, ela limpava os ajustes da sessão de teste e lia os parâmetros de `web_probe/cases.json`. Ao final, o arquivo exportado reunia o resultado, os eventos da partida e o conteúdo do arquivo de ajustes.

Nos outros dois ensaios, o navegador enviou as teclas com atraso programado de 55 ms. A rodada 06 parou antes da avaliação do Fix. Na 07, o programa provocou uma pausa de 275 ms. A 08 completou as seis partidas e gerou os 594 julgamentos usados na comparação dos cinco métodos.

Uma nova coleta pelo teclado requer Node.js, Playwright, Chrome e a cópia local da compilação correspondente. Os pacotes do jogo e as gravações ficam fora do repositório. Cada pasta em `bin` contém o `index.html` e o `research-build.json` da respectiva compilação. O programa confere a versão e o mapa antes de abrir o Chrome. No exemplo, a pasta `saida` já existe e cada execução cria uma subpasta nova.

```powershell
node experimentos/coleta/navegador/entrada.cjs teclado bin/v9 saida/teclado
node experimentos/coleta/navegador/entrada.cjs 06 bin/inicio saida/rodada06
node experimentos/coleta/navegador/entrada.cjs 07 bin/v10 saida/rodada07
node experimentos/coleta/navegador/entrada.cjs 08 bin/v10 saida/rodada08
```
