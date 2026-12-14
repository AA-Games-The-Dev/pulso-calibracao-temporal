# Comparação no navegador

Na versão 13 do PULSO, a faixa *Swing Wave* no nível Fácil tem 99 notas. As 80 primeiras pertencem à aquisição e as 16 últimas à validação. As três notas entre os dois trechos contam para a pontuação.

Cada atraso programado deu origem a duas partidas. Na primeira, o modo Auto ajustou o alvo durante a música. Os horários dos toques registrados pelo jogo nessa partida também alimentaram o AutoSync Song. Na segunda, o modo Controle manteve o ajuste zerado. Os 99 toques dessa segunda partida serviram para testar os dois valores obtidos na primeira. Assim, os dois métodos foram avaliados com as mesmas entradas, sem aproveitar esses toques para alterar a estimativa.

A automação usou o Chrome sem janela, com área de 1366 × 768 pixels e um contexto novo para cada partida. Os atrasos solicitados foram de +40, +55 e +100 ms, nessa ordem. A escolha dos três valores ocorreu depois do primeiro ensaio de teclado com +55 ms. A reprodução usou uma cópia local do jogo. As declarações do roteiro foram simuladas e nenhum questionário foi enviado.

O instante programado para o pressionamento da tecla e o instante em que o jogo leu a entrada podem diferir. A conferência comparou os eventos do navegador, a leitura do GameMaker e o tempo de cada nota. Cada sessão precisava ter 99 pressionamentos e 99 julgamentos, sem duplicação e com a pista correspondente. Um intervalo de atualização, atraso de despacho ou diferença entre relógios acima de 200 ms em módulo invalidaria a execução.

Os [três pares](../../dados/tabelas/navegador.csv) permitem comparar os ajustes nessas condições. A mediana dos erros absolutos mede a distância ao alvo. O módulo da mediana assinada indica em que medida os toques ainda se concentram antes ou depois dele.
