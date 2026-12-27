# Próximas atualizações do Stemfy

Pedidos do João, por voz, em 27/12/2026 às 00:39, depois de usar o app (ele ouviu no carro também).

**Situação: feitos em 27/12/2026, com o aval dele (02:16), junto com o documento do Muse. Falta ele testar no iPhone.** O que ficou diferente de cada
"proposta" abaixo:

| Pedido | Como ficou |
|---|---|
| 1. Volume estourando | A próxima entra no volume em que o trecho dela já estava e sobe até o normal em uns 8 compassos; a voz começa baixinha um compasso antes e sobe em 2 a 4 |
| 2. Bolinha | Troca, some e volta na hora, e o fim da barra muda junto. Se já passou do lugar novo, a marca vai para uns 9 s à frente |
| 3. Curta | As duas juntas no máximo 8 compassos ou 18 s, mesmo que combinem pouco. A principal toca 8 compassos sozinha (16 s a 120 BPM) |

Cada pedido tem o que ele falou, o que ele quer, o que o app faz hoje, por onde começar e como saber que ficou pronto. O que é palpite está
escrito como palpite.

## Versão boa, para voltar se precisar

| | |
|---|---|
| Commit | `bd88cd7d` |
| Build | <https://github.com/joaopmd16/vitrine-off/actions/runs/52023973676> (o IPA fica lá até 26/03/2027) |
| O que ele disse | É a mais estável até aqui, e as transições melhoraram muito. |

O que já está bom e **não pode piorar**: a ordem das partes (bateria, baixo, melodia, voz), as transições em geral e a estabilidade.

## 1. A música do mashup entra com o volume estourando

**O que ele falou:** o mashup está tocando, a principal acaba e vira para a música que está entrando. Quando ela entra de verdade, já entra com o
volume estourando. "Tem que ser meio que degradê." Acontece só em algumas músicas.

**O que ele quer:** o volume subir aos poucos até o normal da música nova, sem degrau.

**O que o app faz hoje:**

- Com duas músicas juntas, tudo toca 22% mais baixo (`kHeadroom` em `SGSingMashup.m`). Quando a nova fica sozinha, isso volta em menos de 1 s
  (`giveRoom` em `SGSingEngine.m`, 0,3 por segundo).
- Durante o mashup, o trecho da próxima toca num volume acertado pelo da principal (`making.gain`, entre 0,85 e 1,6). Quando a música de verdade
  entra, ela vem no volume dela, sem esse acerto: o caminho com trecho pronto (`sg_blend` em `meet`) não compara as duas.
- Os 2 últimos tempos antes da entrada ficam sem grave, de propósito, para o beat cair ali. Isso aumenta a sensação de pulo.

**Causa provável (palpite, pelo código):** o segundo ponto. Uma música gravada bem mais alta que a principal pula para o volume dela de uma vez, o que
explica ser só em algumas. Os outros dois somam.

**Por onde começar:** a música nova entra no volume em que o trecho dela já estava e sobe até o normal ao longo de alguns compassos (começar
testando 4 a 8). Serve para o mashup e para a transição automática. O beat continua caindo no fim da barra: o que some é o degrau, não a entrada.

**Pronto quando:** no teste do Mac, com uma segunda música bem mais alta que a primeira, o volume não der salto na entrada, e ele não ouvir mais o
estouro nas músicas em que ouviu.

**Falta saber:** em quais músicas acontece.

## 2. A bolinha da barra não acompanha a troca do tipo de mix

**O que ele falou:** com a música tocando, ele muda o tipo e a bolinha não muda. Em "sem transição" ela tinha que sumir e fica lá. Em "curta" ela
demora a aparecer. Ele acha que é só visual, porque a ação parece acontecer normal.

**O que ele quer:** a tela responder na hora.

| Ele escolhe | A bolinha |
|---|---|
| Sem transição | some na hora |
| Curta | vai logo para o lugar novo, mais cedo |
| Equilibrada | vai para o lugar dela, na metade ou perto do fim |
| Música inteira | vai para perto do fim da música |

**O que o app faz hoje:** a troca só vale da próxima música em diante. Foi uma regra do documento do StemFM que ele mandou em 26/12 (item 3.5).
**O pedido de agora vale no lugar dela.** A exceção que já existe: de "sem transição" para outro tipo, vale na hora.

**Não é só visual:** pelo código, a música que toca guarda o tipo com que começou (`sg_howKept`, em `kindOfMix`, `SGSingMashup.m`), então a
transição dela também segue o tipo antigo. Conferir as duas coisas, a bolinha e a ação.

**Por que pode demorar a aparecer:** além disso, a marca espera ter uns 7 s de música adiantados (`kFullAhead` e `sg_shown.more`), e a primeira
transição depois de abrir leva cerca de 1 minuto. Essa parte é limite de como o Spotify entrega o som.

**Por onde começar:**

- `kindOfMix` passa a usar sempre a escolha do momento, e `sg_howKept` sai.
- Na troca, refazer a janela e a marca (`windowNow`, `planNow`, `sg_shown`) e jogar fora a transição já montada para o tipo antigo (`sg_bed`).
- Se o lugar novo já passou, começar na próxima frase da música em vez de esperar outra volta.
- Se a transição já começou, ela termina como está.
- Trocar a frase das opções que diz que outra duração só conta da próxima música em diante, nos 12 idiomas, e a regra em `docs/fork.md`.

**Cuidado:** ele também pediu antes que a marca não mude de lugar sozinha. Ela só pode andar quando ele troca o tipo, ou uma vez no começo da música,
quando o BPM e o tom são descobertos.

**Pronto quando:** a bolinha mudar ou sumir logo depois do toque, e a transição acontecer onde ela mostra.

## 3. O que "curta" quer dizer

**O que ele falou:** "Quando eu escolho curta, não é que eu quero que tenha transição e fique tendo a transição até finalizar a música. É que eu quero
ir pra próxima música mais rápido." E: "É pra diminuir o tempo da música principal e já partir pra próxima utilizando transições."

**O que ele quer:** o tipo escolhe **quanto tempo a principal toca** antes de ir para a próxima.

- **Curta:** a principal toca pouco e já parte para a próxima, com transição. Não é uma transição mais comprida, nem uma que ocupa o resto da música.
- **Equilibrada:** a transição vem na metade ou perto do fim.

**O que o app faz hoje** (`SGSingWindowOf` em `SGSingWindow.m`), a 120 BPM:

| Tipo | Principal sozinha | As duas juntas | As duas juntas, se combinam pouco |
|---|---|---|---|
| Curta | 8 compassos, 16 s | 8 compassos, 16 s | 16 compassos, 32 s |
| Equilibrada | 16 compassos, 32 s | 16 compassos, 32 s | 24 compassos, 48 s |

É aqui que incomoda: na curta, com músicas que não combinam muito, a transição dura o dobro do tempo em que a principal toca sozinha.

**Por onde começar (proposta, confirmar com ele):** na curta, a transição não estica quando as músicas combinam pouco, e fica nuns 8 compassos no
máximo. O tempo da principal é que diminui. A equilibrada fica como está, porque ele gostou.

**Limites:** a transição não pode ter menos de uns 11 s, que é o tempo que o Spotify leva para entregar a próxima. E a primeira transição depois de
abrir o app continua demorando mais.

**Pronto quando:** na curta, a principal tocar claramente menos que na equilibrada, e a próxima assumir logo.

**Falta saber:** quanto tempo, mais ou menos, a principal deve tocar na curta.

## Ordem sugerida, depois do aval

1. Ver se saiu beta nova do Vitrine e juntar antes de tudo (`docs/fork.md`).
2. Pedidos 2 e 3 juntos, porque mexem no mesmo lugar.
3. Pedido 1.
4. Testes novos no Mac (`harness/sing/stems/main.m`): trocar o tipo no meio da música, a curta com músicas distantes, e uma segunda música bem mais alta.
5. Gerar o IPA, mandar o link direto e a página do build, e deixar a versão boa de cima como volta.

## O que perguntar a ele quando der o aval

- Em quais músicas o volume estoura?
- Na curta, quanto tempo a principal deve tocar?
- Apareceu mais alguma coisa no fim de semana?
