# PULSO

**Calibração automática de offset temporal efetivo em jogos de ritmo**

Adriano Henrique de Souza Andrade<br>
Sistemas de Informação · Universidade do Estado do Amazonas<br>
Orientação do Prof. Dr. Luis Cuevas Rodríguez

Se o jogador aperta a tecla 140 ms depois do instante marcado na música, o jogo pode deslocar o alvo das próximas notas em 140 ms. A partir daí, o erro em relação ao alvo pode chegar a zero. Mas o que acontece se o jogador passar a tocar de outra forma antes de a música acabar?

No PULSO, o ajuste que vale para as próximas notas ainda pode ser recusado no fim da partida. Na primeira partida da figura, os toques continuam próximos do alvo corrigido. Na segunda, o atraso passa de 140 para 200 ms nas últimas 16 notas. O jogo mantém o alvo fixo nesse trecho e recusa a gravação do ajuste.

![Duas partidas da terceira rodada no Windows. Os pontos representam o atraso programado e a linha mostra a correção de cada nota.](figuras/evolucao.png)

As duas partidas usaram toques programados. O estudo com jogadores é uma proposta de continuidade do trabalho.

## Como refazer os gráficos

Os comandos partem da pasta em que está este arquivo. O recálculo a partir dos registros foi testado com Python 3.13.3 e Matplotlib 3.10.8. Essa parte da análise funciona sem o GameMaker.

```sh
python -m pip install -r requirements.txt
python reproduzir.py
```

O programa confere os arquivos pelo [SHA-256](dados/SHA256SUMS), lê os registros das partidas e compara os oito arquivos CSV gerados com os da [versão da defesa](dados/tabelas). Os resultados ficam em `saida/tabelas` e `saida/figuras`. Para repetir a análise em outra pasta, o comando é `python reproduzir.py segunda-leitura`.

| Figura do capítulo 4 | Dados usados no gráfico |
| --- | --- |
| [4.1 · Ajuste ao longo da partida](figuras/evolucao.pdf) | [Tempos e correções das notas de R3](dados/tabelas/notas_R3.csv) |
| [4.2 · Atrasos adicionais na aquisição](figuras/sensibilidade_contaminacao.pdf) | [Erros da média e da mediana](dados/tabelas/estimadores.csv) |
| [4.3 · Primeira nota que recebeu a correção](figuras/pares.pdf) | [Partidas do PULSO e do AutoSync Song](dados/tabelas/comparacao.csv) |
| [4.4 · Erros por pista](figuras/pistas.pdf) | [Medianas das quatro pistas](dados/tabelas/pistas_R3.csv) |
| [4.5 · Reutilização do ajuste](figuras/reuso.pdf) | [Decisão com e sem validação](dados/tabelas/reuso.csv) |

## Onde o jogo calcula o ajuste

O [controlador da partida](gamemaker/objects/obj_gameplay_manager/Create_0.gml) associa a tecla à nota, verifica o ajuste que veio da partida anterior e decide se conserva o novo valor. O cálculo da mediana, a separação das amostras de Coarse e Fine e os critérios de confirmação estão em [scr_calibration_runtime](gamemaker/scripts/scr_calibration_runtime/scr_calibration_runtime.gml). A leitura e a gravação dos ajustes ficam em [scr_settings_store](gamemaker/scripts/scr_settings_store/scr_settings_store.gml).

A [matriz de julho](gamemaker/tools/auto_calibration_stress_cases.json) tem 23 cenários. Em cada rodada, uma solicitação foi recusada antes da partida. Das 132 partidas iniciadas nas seis rodadas, 124 atenderam aos critérios de tempo. As oito invalidadas continuam nos [registros originais](dados/matriz/rodadas.zip). A [tabela por rodada](dados/tabelas/rodadas.csv) separa a decisão do jogo da validade da execução.

A [descrição dos experimentos](experimentos/README.md) reúne os comandos para repetir as simulações, conferir os resultados do AutoSync Song e executar um cenário no Windows. O [registro do ambiente](dados/ambiente.json) distingue as configurações de julho e dezembro.

## Sobre esta versão

A versão `defesa-v1` acompanha a monografia. A pasta `gamemaker` contém a implementação da matriz de julho. A cópia para a defesa usa o nome `scr_matrix_debug_tools` para o módulo de testes e recebe o caminho do executor como parâmetro. As rotinas de estimação e os critérios de validação foram mantidos.

O projeto pode ser compilado com um metrônomo gerado a partir do mapa de notas. A gravação das partidas originais, os arquivos pessoais de configuração e os executáveis do GameMaker ficaram fora da distribuição. A análise dos registros preserva os tempos medidos em cada execução.
