# Comparação no Windows

No ensaio de 4 de dezembro de 2026, o PULSO e o AutoSync Song receberam os mesmos instantes de entrada. Cada método escolheu quais toques aproveitaria e em que momento mudaria o alvo das próximas notas. A comparação usou o cálculo do AutoSync Song da revisão 5.1.0-b2 do StepMania e o mapa de 96 notas do PULSO.

## Partidas

Os dez cenários de dezembro foram definidos depois da análise da matriz de julho. Nas seis rodadas daquela matriz, 124 partidas atenderam aos critérios de tempo. Os oito casos invalidados e os seis pedidos recusados antes do início da partida permaneceram no [inventário](../../dados/autosync/resultados/inventario.csv).

Os [dez casos adicionais](../../dados/autosync/cenarios.json) começaram com ajuste zero a 60 FPS. Sete mantiveram o desvio em 0, ±40, ±80 ou ±100 ms. Nos outros três, o desvio inicial foi de +40 ms. No primeiro, o desvio recebeu uma variação periódica de −8, 0, +8 e 0 ms. No segundo, a cada quinto ataque da aquisição, o desvio recebeu um acréscimo alternado de +70 ou −70 ms. No terceiro, o atraso passou de +40 para +100 ms nas 16 notas finais.

## Ajuste reutilizado

Para o PULSO, a comparação usou o ajuste que ficou disponível ao fim da partida. Dependendo do caso, o jogo manteve o valor anterior, gravou o novo ou conservou o ajuste em memória. Para o AutoSync Song, a comparação partiu da hipótese de que o jogador confirmaria o último valor em uso.

Se o desvio mudou durante a partida, há duas possibilidades para a continuação. O jogador pode manter o desvio final ou voltar ao inicial. Por isso, as 134 partidas válidas deram origem a 158 continuações. As duas continuações de uma partida compartilham as mesmas 96 notas iniciais.

Cada continuação recebeu 32 sequências de 32 notas distribuídas entre as quatro pistas. A variação foi uniforme entre −12 e +12 ms, com as sementes de 20261204 a 20261235 do gerador Random do Python. Os dois ajustes foram comparados sobre os mesmos instantes.

O cálculo partiu da mediana dos erros absolutos de cada sequência. A média das 32 medianas deu o erro de cada método na continuação. A comparação também inclui o módulo da mediana dos erros assinados, a primeira nota afetada e as proporções de entradas até 80 ms e acima de 200 ms em módulo. A coluna `miss_pct` considera as omissões e os erros acima de 200 ms. No julgamento do PULSO, a categoria Miss também inclui erros acima de 140 ms e até 200 ms.
