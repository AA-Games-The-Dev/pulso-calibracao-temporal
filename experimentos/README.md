# Execução dos ensaios

Os comandos abaixo partem da raiz do repositório. O primeiro gera as tabelas e os gráficos em uma pasta nova. Os demais usam essa pasta para gravar os resultados de cada comparação.

```sh
python reproduzir.py
```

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

Os [ensaios complementares em HTML5](../dados/html5/ensaios.zip) pertencem a outras etapas do desenvolvimento. A pasta `transicao` reúne a variante de aquisição sem pausa, `teclado_v9` conserva as duas partidas com entrada pelo navegador e `swing_wave` registra os percursos do roteiro, inclusive as interrupções.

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
