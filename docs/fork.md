# Este fork (Stemfy)

Leia antes de mexer. O dono é o João Pedro (`joaopmd16`). Responda em português do Brasil, direto e sem enrolação: ele
testa tudo no próprio iPhone e manda prints. Ele não tem Mac: o PC é Windows 10.

Ele pediu o nome **Stemfy** em 27/12/2026, no lugar de `vitrine-off`. O nome do repositório só ele troca, em Settings > General (a sessão do Claude não
tem essa permissão); os links daqui usam `vitrine-off`, que o GitHub leva ao novo depois da troca. Dentro do app o mod continua se chamando Vitrine.
O `README.md` é nosso, em português: num merge com o Vitrine, fica o nosso.

## O que é

O [Vitrine](https://github.com/My-Name-Is-Jeff/vitrine), só com o tema. Ficam **de fora**, e não voltam num merge:

- Premium falso (Spoof Premium) e o bloqueio de anúncios (`Shared/AdBlock/`, menos `Protobuf.{h,m}`, que outras partes usam)
- SponsorBlock e Pixie (o `vendor/` dele também)

Ele já paga o Premium. Também não se distribui o IPA do Spotify, nem o link dele: o repositório é público, então
nada de link do Drive, chave, senha ou Apple ID em arquivo, commit ou log.

## O que é nosso, por cima do Vitrine

| O quê | Onde (`tweak/Sources/`) |
|---|---|
| Segurar numa linha da letra abre a seleção, com aquela já marcada (no lugar do menu do Vitrine) | `Redesigned/Lyrics/SGRKaraokeView.m` (`held:`), `ShareLyrics.m` |
| O card da letra: tamanho, espessura, alinhamento, tradução, fundo do card e fundo do story, Stories, Copiar, Spotify, Mais | `Redesigned/Lyrics/ShareCard.m` |
| Fotos para os fundos (capa, artista, quadro do Canvas) | `Redesigned/Lyrics/ShareBackgrounds.m`, `Shared/SpotifyMetadata/SGArtistPhotos.m` |
| O Canvas em vídeo, atrás do card e dentro dele (com vídeo no card, o story sai pronto, sem figurinha solta) | `Redesigned/Lyrics/ShareCanvas.m` |
| O botão Spotify do card, que abre a central original | `SGRSystemMenuShare` em `Redesigned/ContextMenu/`, `SGRPlayerShare` em `Player/PlayerMenu.m` |
| O seletor de linhas do próprio Spotify ligado (`ios-feature-lyrics.lyrics_edit_enabled`) | `Redesigned/Player/PlayerField.x` |
| O microfone na barra do player, com o slider da voz e o card de mixagem em 2 partes (vocal e melodia), pelo Melhor qualidade | `Redesigned/Player/PlayerMix*`, `Shared/Sing/SGSingMix.*` |
| Segurar um slider do card: só aquela parte toca enquanto o dedo está nele, e depois volta tudo (os 2 toques continuam, e ficam) | `part:held:` em `PlayerMixSheet.m` |
| O slider horizontal: só voz, tudo, só melodia. Ao lado do microfone da letra, e entre o título e o check sem a letra | `PlayerMixSlider.m`, `placeMix` em `SGRKaraokeView.m` e em `PlayerLyrics.x` |
| "Tela limpa" no ⋯ do player: some tudo menos a capa, os nomes e a letra, para tirar print; um toque traz de volta | `playerItems` em `PlayerMenu.m`, `SGRPlayerSetClean` em `PlayerLyrics.x` |
| Pular para um trecho que já tocou, sem esperar o modelo: o que foi separado da música atual fica na memória (até 64 MB) e é achado pelo próprio som | `SGSingMemory.{h,m}`, `followMemory` em `SGSingEngine.m` |
| Mover e aumentar o card na prévia, sincronizar os vídeos, mandar o card solto, link da música no story | `ShareCard.m`, `ShareCanvas.m` |
| Modo stem, o botão dos dois círculos no alto do player: um player próprio, só com o disco, os nomes, 5 ícones, a barra e os botões de tocar. O fundo vira o de cores em movimento. A barra é de um trecho da música, com a capa da próxima na marca em que ela entra e um aviso nos 5 s antes; no fim da barra a nova fica sozinha. Tipos: curta, equilibrada, inteira e sem transição. Botão do disco: o mashup manual (abaixo). Segurar um disco: só aquela música | `PlayerStems.m`, `PlayerStemBar.m`, `PlayerMashup.m`, `SGRPlayerStemsFade` em `PlayerLyrics.x`, `SGSingMashup.m`, `playTail` e `mashGains` em `SGSingEngine.m` |
| Regras do João no Modo stem (25/12/2026): um toque em passar vai direto; segurar força a transição, com um anel no botão; voltar ou passar com o dedo fecha as 4 partes; a marca da próxima não muda de lugar na tela; sem letra; Feature Beta liga e desliga junto com o modo; fundo com as cores da capa, pulsando na batida; a voz da antiga não muda de tom na transição sozinha | `PlayerStems.m` (`skip:`, `nextHeld:`, `openParts:`, `pulse`), `sg_shown` e `onBar` em `SGSingMashup.m`, `SGRPlayerStemsTurn` |
| Com uma música só tocando inteira o som nunca espera a separação (`SGSingMashupHolds`). O Spotify entrega o som em blocos de 1,6 s e depois só zeros, sem aviso, até uns 1,2 s: os zeros são tirados de onde estiverem, então só junta uns 0,3 s à frente por segundo. Por isso a primeira transição leva cerca de 1 min, e segurar passar ou tocar no botão do disco antes disso espera, com o anel mostrando quanto falta (`SGSingMashupNear`) | `applyHold` em `Sing.x`, `takeAhead` em `SGSingEngine.m` |
| Ritmo compartilhado: a próxima entra no ritmo da atual e as duas vão juntas até o dela, sem mudar o tom (como no vídeo do StemFM que ele mandou: 133 a 148 BPM em 18 s) | `SGSingGlide.{h,m}`, `SGSingEngineSetGlide`, `meet` em `SGSingMashup.m` |
| Mashup manual (`SGSingStemOver`), pelas regras do João e os vídeos do StemFM de 25/12/2026: a voz da principal com a base de uma da fila, em duas bolinhas na diagonal; passar o dedo ou tocar na da direita troca de música; outro toque volta para a principal inteira. (No fim ela vai para a do mashup: abaixo.) A base vem do trecho de 30 s que o Spotify publica (ou o do Deezer, pelo ISRC), separado nos intervalos do motor, 4 ou 8 compassos em loop | `SGSingClip*.m`, `under` e `loopOf` em `SGSingMashup.m`, `SGSingEngineSetAside`, `overWith:` em `PlayerStems.m` |
| **Regras da transição (documento do João de 26/12/2026, 19:11, no lugar das de 13:15):** a ordem é sempre **bateria, baixo, melodia, voz**, um a cada 1/4 da janela, e nunca duas partes iguais juntas. A bateria nova abre dos agudos para o bumbo enquanto a antiga fecha no mesmo ponto, e o bumbo troca no compasso; o baixo troca seco; a melodia antiga abafa até sumir enquanto a nova abre; a voz sai por último, um compasso antes do fim, entre dois versos, com eco. A bateria leva até um compasso, e a melodia fica centrada na metade da janela (28/12/2026, medido no app deles). Cada uma leva metade do seu quarto, em compassos inteiros, até 4 (a velocidade de fade muda isso). Os 2 últimos tempos têm **menos** grave (a metade, e não zero, que soava como queda de som), para **o beat da próxima cair no fim da barra** | `SGSingPass.h`, `SGSingBedTurns` e `SGSingBedMake` em `SGSingBed.m`, `closeParts` e `mashGains` em `SGSingEngine.m`, `goOver`, `makeRide`, `restOfBoth` e `meet` em `SGSingMashup.m` |
| **Cada parte faz uma coisa (documento do Muse, 27/12/2026):** trocar, camada (fininha por cima, uns 14 dB abaixo, sem grave), ficar (a da atual toca até o fim da transição) ou sair. A escolha é por nota: tom, 808 com afinação, quantas batidas por compasso, espaço livre, e **um dono por faixa de grave**. A voz é sempre a última. "Estratégia de stems" nas opções: automática (padrão), completa, só groove, textura. O que a atual guarda só dura até onde já foi separado; dali em diante entra a parte da próxima (`spare`) | `SGSingRecipe.{h,m}`, `planParts`, `keptBy`, `makeRide` e `restOfBoth` em `SGSingMashup.m`, `SGSingBedMake` |
| **Nunca sem grave (João e Muse, 27/12/2026, 12:09):** no vídeo de Eu vs Me para US! o grave sumia por 7 s, porque o trecho da US! tem 14 s sem 808. O trecho é escolhido pelo **pior compasso** de grave, não pela média (8 compassos, ou 4 se só 4 tiverem grave em todos). O baixo da atual só sai no ataque real do baixo da próxima, a partir do compasso em que ele não falha mais até o fim, com 70 ms dos dois juntos; se não houver, fica até o fim. Sem grave no fim, não há respiro. Desde 27/12/2026, 16:13 (vídeo de Passado para Vida Nova): se o trecho da próxima tem compassos sem grave, o baixo deles vem dos compassos que têm, os que menos descansam, com o grave que o modelo põe na bateria (o 808 da US! está lá), e um descanso de mais de 0,95 s ganha uma batida no meio; o baixo da atual só fica se ele mesmo segura todos os compassos que faltam (`songHolds`); e na virada o baixo da próxima sobe junto com a voz, sem pancada. Se o BPM é corrigido, a mistura pronta é refeita e a janela continua com os mesmos segundos | `SGSingLowsOf`, `SGSingLowsFill`, `SGSingLowsWorst` e `SGSingBedHolds` em `SGSingBed.m`, `kBassComes` em `SGSingEngine.m`, `makingOf`, `makeBed`, `windowNow` e `under` em `SGSingMashup.m` |
| **Volume no Modo stem:** toda música toca perto do mesmo volume, uns 13,5 LUFS abaixo do máximo, sozinha ou na mistura (`evenTrim`, 28/12/2026: sozinha ela batia no limitador o tempo todo, com 6 dB a mais que a mistura e som amassado); além disso tudo fica 1,5 dB abaixo; cada parte da próxima entra no volume da que ela substitui, medido só enquanto soa; e um limitador segura o pico em 0,80, porque a gravação de tela passa uns 10% disso (no vídeo de 27/12/2026, 15:43, 0,89 virou 1,00) | `finish` e `limit` em `SGSingGlide.m`, `evens` em `planParts`, `strong` em `SGSingRecipe.m` |
| **A próxima não entra mais no talo (João e Muse, 27/12/2026):** ela entra no volume em que o trecho dela já estava (medido em LUFS contra o da principal, de 0,3 a 1,3) e vai até o dela em uns 8 compassos. A voz dela é ouvida baixinho um compasso antes do drop e sobe em 2 a 4 compassos; por isso a próxima é buscada um compasso mais cedo. O volume que duas músicas perdem juntas volta em uns 7 s, e não em 1 | `singAhead`, `comeUp` e `leadNext` em `SGSingMashup.m`, `SGSingEngineSetTrim`, `enters`/`sings` em `SGSingBase`, `SGSingLoudness` |
| **A janela é em compassos** (mesmo documento): curta 8, equilibrada 16, inteira 32. Tons vizinhos (0 a 1 hora no Camelot) e BPM até 3%: metade. Só o tom (3 horas ou mais) ou só o BPM (mais de 6%) distante: 1,5; os dois: 2. Teto de 49,5 s (16 compassos a 78 BPM, o exemplo dele) e piso de 11,4 s, que é o que o Spotify precisa. Acima de 150 BPM conta a metade, a não ser que a caixa caia no 2 e no 4. Termina numa frase de 8 compassos, contada de onde o beat cai, de preferência onde uma seção acaba. Antes dela a música toca sozinha uns 16 compassos na equilibrada (até 68 s) e 8 na curta, no mínimo 2 a menos que isso. Na curta as duas ficam juntas no máximo 8 compassos ou 18 s, mesmo que combinem pouco. **Trocar o tipo vale na hora** (João, 27/12/2026, no lugar da regra do documento): a bolinha anda, some ou volta, e o fim muda junto; só uma transição que já começou termina como está | `SGSingWindow.{h,m}`, `windowNow`, `phraseNear`, `planNow` e `feltAtHalf` em `SGSingMashup.m`, `sections` em `SGSingStart.m` |
| O visual do Modo stem (Muse e João, 27/12/2026, 16:13): **nada de anel de espinhos nem espectro em volta do disco** (foi erro de especificação). A borda é a própria capa esticada para fora em cada raio, como um zoom, por cima do disco, que não tem linha onde acaba; ela cresce com o volume (sobe rápido, desce devagar), também nas 4 partes. Sem círculo verde nem branco nas bolinhas (João, 28/12/2026). O fundo é escuro, na cor da capa, e cada parte solta ondas de luz que saem dela até a borda da tela, no ritmo do que ela toca: bateria para baixo, baixo para a esquerda, melodia para a direita, voz para cima; a parte que acabou de entrar vibra mais por uns 3 s, já na cor da música dela. As 4 partes saem de dentro do disco e voltam para ele; tamanho de cada disco pelo quanto se ouve de cada música; os nomes ficam fora dos discos e nunca um sobre o outro; arrastar o botão do meio mostra o trilho com 9 pontos. Com o iPhone quente só tem menos quadros. | `raysOf` e `colorsOf` em `PlayerStems.m`, `SGRStemRing` e `SGRStemField` em `PlayerStemRing.m`, `openParts:`, `drawSplit`, `beat:` e `showSlot:` em `PlayerStems.m` |
| A pílula embaixo da barra: um toque começa a transição na hora, segurar faz a música ficar (a bolinha vai mais para a frente, ou some). Durante a transição ela mostra as 4 partes acendendo na ordem. A zona da transição é sempre azul | `PlayerStemBar.m`, `SGSingMashupStay` |
| A hora na tela bloqueada, na Central e no carro é a do trecho, igual à da barra do player. Este gancho entra antes de todos os outros no mesmo método, para as letras da tela bloqueada continuarem com a hora do Spotify | `Shared/Sing/StemClock.x` |
| No Modo stem: segurar uma das 4 bolinhas e arrastar para cima ou para baixo muda o volume dela; arrastar o botão do meio de um disco para o outro é o crossfader (só no mashup feito à mão; fora do meio ele segura a transição). Tudo volta ao normal quando o modo é desligado | `turnTo:` e `faded:` em `PlayerStems.m`, `SGSingEngineSetMashVolume`, `SGSingEngineSetFader` |
| Nas opções: velocidade de 0,8x a 1,2x sem mudar o tom, a roda de Camelot com as duas músicas ("Estratégia de tom", apagada com uma música só) e "Próxima sugerida", a fila pela nota nossa (60% tom, 40% BPM; a do StemFM não é pública) | `PlayerStemOptions.m`, `PlayerStemStrategy.m`, `SGSingMatch` em `SGSingWindow.m`, `SGSingEngineSetSpeed` |
| Um toque no meio do Canvas deixa só o vídeo, inteiro e sem escurecer, com o nome e o artista no pé da tela; outro toque traz o player de volta (João, 26/12/2026, 19:32). Não vale no Modo stem nem com a letra aberta | `SGRPlayerClipTap`, `clipAlone` e `clipDrop` em `PlayerLyrics.x`, `SGRPlayerMotionSetBare` em `PlayerMotion.x` |
| Encaixe de tom: as notas das duas são ouvidas sem a bateria, com a afinação de cada uma em centésimos, e a outra música vai para o tom mais perto que combina no relógio Camelot e com a voz da principal (até 4 semitons). A principal nunca muda | `SGSingTones.{h,m}`, `shiftOf` em `SGSingMashup.m` |
| A próxima entra onde o beat dela cai: o compasso em que ela fica bem mais alta, pela análise do próprio Spotify (`audio-attributes/v1/audio-analysis`, nunca testado no iPhone), perto do refrão da letra; sem análise, 2 tempos antes do refrão; sem nada, no 0:00. O tipo "inteira" começa no 0:00 | `SGSingDrop.{h,m}`, `SGSingStart.{h,m}`, `sg_startAt` em `cross`, `SGSingEngineKeepTail` |
| A voz vai no ritmo do beat (João, 26/12/2026, 16:39): no mashup e na transição tudo o que toca acelera ou freia junto, sem mudar o tom, até o ritmo da outra música (de 0,8 a 1,25 vez), em 6 s no mashup e da bolinha em diante na transição. Perto do fim a base vai sozinha para o ritmo da próxima e isso volta a 1, para ela entrar como é | `SGSingEngineSetPaceTo`, `pacedBy` e `countTurns` em `SGSingMashup.m` |
| O fim da transição é suave (João, 26/12/2026, 16:39: "não pode existir a diferença do tom evidente"): a próxima entra no tom em que a base dela já estava e volta ao dela aos poucos, em 8 a 22 s; a voz da principal sai entre dois versos, e a da próxima sobe aos poucos | `SetKey` em `meet`, `barsToBreath`, `comes` em `SGSingEngine.m` |
| Música tocada na mão, ou passada, no Modo stem começa uns 4 compassos antes de onde o beat dela cai (João, 26/12/2026, 16:40), e não no 0:00. Só se o Spotify responder nos primeiros 4 s, e só nos tipos curta e equilibrada, com "Começo da próxima" no automático | `openSong` em `SGSingMashup.m`, `opens` em `SGSingStart.m` |
| Mashup manual (João, 26/12/2026): na bolinha, ou 8 s depois de começar, ele vira a transição para a música do mashup, que passa a ser a principal. O som segue do mesmo ponto do loop. Segurar passar força isso antes, e um toque vai direto para ela. Tocar no botão do meio perto da bolinha cancela, e a principal ganha outro trecho | `mashed`, `sg_aim` e `sg_goesTo` em `SGSingMashup.m`, `carries` em `addBase`, `SGSingMashupGoTo` |
| Opções do Modo stem, no botão dos controles, em 4 abas (Virada, Tom, Batida, Mashup), com o tom das duas músicas e o que cada parte faz na transição: duração, onde a próxima começa, tom (Camelot, mesmo, original, com a velocidade), encaixar na batida e a grade, volta na hora, de qual música vem cada parte do mashup, e como a outra troca | `PlayerStemOptions.m`, as chaves `SGKeyStem…` em `Sing.h`, `SGSingMashupSettingsChanged`, `onGrid` e `over` em `SGSingEngine.m` |
| Com o painel das 4 partes aberto, a transição não o fecha mais: a capa de cada bolinha troca quando aquela parte troca, e os nomes somem até o fim | `showSong:in:` em `PlayerStems.m`, `SGSingMashupIsNext` |
| A transição nunca pode falhar calada: se o trecho da próxima ainda está vindo na marca, ela começa assim que ele chega; sem trecho nenhum, vale a receita antiga, com a própria música; e se nada disso der, no fim da barra a próxima começa assim mesmo. Segurar passar tem no máximo 14 s | `until` e `why` em `keepTime`, `kForceMost` em `PlayerStems.m` |
| O que está impedindo aparece embaixo do artista (preparando os stems, bateria e baixo a caminho, quente demais), e o menu do tipo de mix mostra números e onde cada modelo roda, para um print contar a causa | `SGSingMashupNote` e `SGSingMashupReport` em `Sing.x` |
| Bateria e baixo no Modo stem: não param mais no calor "Serious" (só no "Critical"), voltam 45 s depois de um corte, e com pouca memória saem primeiro os trechos das outras músicas da fila | `readHeat`, `partsOut` em `Sing.x`, `SGSingMashupShed` |
| Esticar sem estragar: voz, melodia e baixo por um vocoder de fase, e cada batida da bateria copiada inteira para o lugar novo. Veio do Passable (MIT, Nikolaus Marek), com o crédito em Licenças. O plugin/skill pronto que ele pediu não existe para isso | `SGSingStretch.m` |
| Medido no vídeo do StemFM de 26/12/2026: na marca troca a bolinha de baixo (bateria), a 1/4 a da esquerda (baixo), entre a metade e 70% a da direita (melodia, uns 4 s), e a de cima (voz) no fim do compasso; de 13 a 29 s juntas, com o BPM deslizando. É a ordem daqui também (acima) | `SGSingBedTurns`, `kWay` em `SGSingMashup.m` |
| O modelo de batida roda fora da fila do modo stem, e o trecho do mashup é ouvido sem ele: na fila, travava a barra e as transições por mais de 20 s. O relógio da barra é ancorado uma vez por música, para ela não voltar | `hearByModel`, `SGSingMashupClock` em `SGSingMashup.m` |
| As 4 partes: o modelo da bateria e do baixo carrega junto com o da voz e fica carregado com o Modo stem disponível, mesmo com o Feature Beta desligado. O painel só acende bateria e baixo quando estão mesmo separados (antes, um toque neles diz onde cada modelo está), e o que foi separado à frente sem eles é refeito. Se o iPhone não aguentar, tentam de novo a cada música | `partsURL` em `Sing.x`, `SGSingEngineTellsParts`, `SGSingMashupHasPart` |
| No painel das 4 partes: segurar 1, 2 ou 3 bolinhas toca só elas juntas, e ao soltar volta tudo; um toque desliga a parte e outro liga de novo | `solo:down:` e `turn:` em `PlayerStems.m`, `SGSingMashupSolo` |
| O trecho da próxima: separado nas 4 partes, o 1 do compasso pelo modelo de batida (fora da fila), e girado até bumbo e caixa caírem onde os da principal caem. O volume é o da música inteira contra a música inteira, 20% acima; bateria nunca muda de tom; com duas músicas tudo baixa 22% (o StemFM deixa folga e nunca estoura) e a soma é arredondada acima de 0,8, sem cortar | `SGSingClip.m`, `turnOf` e `loopOf` em `SGSingMashup.m`, `rounded` e `curve` em `SGSingEngine.m` |
| Segurar passar não espera a marca nem a música à frente: a mistura começa no compasso seguinte, assim que a música da próxima está na mão, e ela é preparada antes de qualquer coisa | `SGSingMashupHurry`, `pushOn` em `PlayerStems.m` |
| Capa sempre na de 640 | `SGRTrackArtwork` |
| Sem trecho da próxima, a transição usa os últimos compassos da própria música, na mesma ordem: bateria, baixo, melodia, voz | `kWay` em `SGSingMashup.m`, `SGSingEngineSetMashFade` |
| "Modo stem" no ⋯ liga e desliga tudo isso de uma vez: botão, microfones, sliders e o Karaokê | `SGRPlayerSetStemMode` em `PlayerMixButton.m`, `SGKeyStemMode` |
| BPM contado como se sente: trap com a caixa no 3 é 72, não 145 (`feltAtHalf`), e um passo de 3 não é a batida: compassos inteiros decidem (`byBars`, 28/12/2026: SWAGMUSIC era lida como 97). O BPM guardado diz quem mediu, e o modelo vale mais que o cálculo rápido | `SGSingBeat.m`, `keepFactsOf` e `knownPeriod` em `SGSingMashup.m` |
| Batida e compasso por um modelo aberto (Beat This!, MIT, 21 MB dentro do app), acertados nos ataques do som. O build baixa e converte; não fica no repositório. BPM e tom ficam guardados por música, e a mistura feita à mão, por par | `scripts/beat-model.py`, `SGSingBeatModel.m`, `SGSingBeat.m`, `harness/sing/stems/` |
| Modelo da voz sempre o principal, no Neural Engine primeiro; o Instrumentos só acrescenta bateria e baixo, e é o que sai quando pesa. "Roda em" no card, com onde cada modelo está | `SGSingLoader.m`, `partsURL` em `Sing.x`, `showRuns` em `PlayerMixSheet.m` |
| Menos chimbal na voz: o agudo que é da base sai da voz | `cleanHighs` em `SGSingSeparator.m` |
| Sobre > Armazenamento, com o botão "Otimizar armazenamento" | `App/About/Storage.m` |
| "Feature Beta", no fim do card: as 4 partes. Ligado é o mesmo que ter o modelo Instrumentos escolhido | `SGSingMixBeta` em `SGSingMix.m`, `PlayerMixSheet.m` |
| Só voz, Só melodia e Os dois na Live Activity, na Central de Controle, na Siri e nos Atalhos | `Shared/LiveActivity/`, `extension/LiveActivity/` (`VoiceModes`, `Controls.swift`), `SGSingMixSetMode` |
| Trocar de música ou pular com a mixagem ligada espera em silêncio (cerca de 1 s) em vez de tocar a original | `SGSingEngineSetHold` e `SGSingEngineLanded` em `SGSingEngine.m`, `applyHold` em `Sing.x` |

A estrela da tela bloqueada fica como no Vitrine (troca vídeo e letra): não usar para outra coisa.

Decisões do João no card da letra: capa, música, artista e logo ficam sempre à esquerda; o alinhamento mexe só na letra.
As linhas marcadas não passam para a central original do Spotify: ela escolhe as dela, e as classes são Swift sem porta de
entrada em Objective-C.

## Build

Não há Mac: o IPA só sai pelo GitHub Actions, em `.github/workflows/build-ipa.yml` ("Build IPA from your own Spotify IPA"), que
recebe o link direto do IPA em `ipa_url` (escondido no log). Peça o link ao João. Roda em Mac Intel, com o `ldid` que
vem no cyan, sem compilar nada no brew. O código compila só no fim.

- Antes de subir: `python3 scripts/check-languages.py tweak/Sources`, `sh scripts/check-layers.sh tweak/Sources` e
  `sh scripts/check-traps.sh tweak/Sources`. O código compila com `-Wall -Werror`, sem SDK para testar antes, então releia como
  um compilador.
- A tela do Modo stem pode ser vista sem iPhone: `harness/stem-deck/` abre o player num simulador, com músicas inventadas, passa por tudo e salva fotos (`build.sh`, depois
  `shots.sh <udid> <pasta>`). Rode num Mac do GitHub antes de gerar o IPA, quando mexer no visual.
- Mudou `show(...)` em `LiveActivityBridge.swift`? A declaração dela em Objective-C fica no topo de `LiveActivity.x` e muda junto.
- "The job was not acquired by Runner" é falta de Mac livre no GitHub, não erro do código: rode de novo.
- Baixado o `vitrine.ipa` de Artifacts, apague o artifact.

Instalar: extrair o zip, abrir o `vitrine.ipa` de dentro no Sideloadly e instalar por cima, com o mesmo Apple ID. O zip em si
dá `no_app_root`. Com Apple ID grátis o app vence em 7 dias.

## Atualizar com o Vitrine

**Antes de cada IPA, olhe se saiu beta nova** (passo 1) e, se saiu, junte antes de mexer em qualquer coisa: o João pediu isso em
25/12/2026.

A base é a versão em `version.txt` (1.0.0-beta.30, junto em 27/12/2026). O histórico daqui não tem o deles, então o merge é
feito à parte:

1. `git fetch https://github.com/My-Name-Is-Jeff/vitrine 'refs/tags/*:refs/up/tags/*'`
2. Num worktree separado, um commit com a árvore atual e a tag antiga como pai (`git commit-tree HEAD^{tree} -p <tag antiga>`),
   e nele `git merge --no-commit <tag nova>`.
3. Resolver, tirar de novo o que fica de fora (acima; e `HomePreviews.m`, que só vale com o bloqueio de anúncios), procurar imports e símbolos que só existiam no que saiu, rodar os três
   scripts e gravar a árvore como um commit só em `main`.

Do Karaokê deles ficaram de fora, de propósito, o cache em disco das músicas já cantadas (`SGSingCache`, `SGSingMasks`) e o modelo
"Combined": o motor daqui é outro (memória, modo stem) e já junta os dois modelos quando o Instrumentos está escolhido. O polonês
tem as linhas só nossas em inglês. "Privacidade" e "Podcasts" nos ajustes são páginas nossas, em `App/Pages.m`.

## A fazer

- **Conferir com ele o IPA de 28/12/2026 (base: a beta 30, `216bf165`):** feito a partir dos dois vídeos dele (Stem Player no Balanced contra o nosso) e das medições do Muse. Testado num Mac e num simulador, nunca num iPhone. Conferir: o BPM
  das músicas de trap (SWAGMUSIC e King Kong são 72), o baixo a 1/4 e a melodia na metade, uns 16 compassos de cada música sozinha, o volume igual entre música sozinha e mistura, se o som ainda pipoca, o solo na hora, o fundo com as ondas. O buraco de 1,5 s
  sem grave de King Kong para Top Off (transição forçada) não teve causa provada. No log: "it is played at ... dB, as loud as the others" e "there for ... bars or more from the mark on".
- **Medições do Muse no site do StemFM (28/12/2026):** lá a ordem muda de par para par e a mistura vai de 5 a 26 s; no **app** deles (vídeo do João) é bateria, baixo, melodia, voz, com 25 a 40 s. Vale o app. O modo muda o trecho, não a mistura: Balanced perto de 1:33, Short de 52 a 69 s.
- **Conferir com ele o IPA de 27/12/2026, à noite (os dois vídeos das 16:14):** testado num Mac com os trechos públicos de Eu vs Me e US!, e de Passado e Vida Nova (`stems pair`, que não ficam no repositório), e a tela num simulador; nunca num iPhone. Em 8 rodadas dos dois pares: até 1,0 s sem grave (no IPA das 13h, de 1,8 a 3,7 s em Passado para Vida Nova) e pico de 0,80. Se o modelo de batida conta metade ou o dobro depois, a janela fica com os mesmos segundos (`held` em `windowNow`): sem isso a mistura durava até 35 s. A estratégia "textura" ainda cai uns 11 dB no fim com músicas inventadas (limite 9). No log: "low end is", "filled from its other bars" e "this song's low end in the". Depois que a próxima fica sozinha, o grave é o da própria música: a US! começa com compassos sem 808.
- **Conferir com ele o IPA de 27/12/2026 (documento do Muse, tudo feito):** receita por stem, volume e voz em degradê, tipo valendo na hora, espectro em volta dos discos, uma bolinha virando quatro, pílula tocável, hora da tela bloqueada igual à da barra. O som só foi testado num Mac, com músicas inventadas, e a tela num simulador, nunca num iPhone. Se piorar, a versão boa é a de `bd88cd7d`. Detalhes em `docs/proximas-atualizacoes.md`. No log: "of the next song the drums" (a receita), "with its voice heard coming", "what this song keeps is there to".
- **Conferir com ele no iPhone** (feito em 25/12/2026, só compilado e simulado aqui): o Neural Engine, os cortes na troca, o chimbal
  e o Modo stem inteiro. A virada foi testada num Mac com músicas inventadas (`harness/sing/stems/`), nunca com o Spotify de verdade.
  Olhar no log quanto o modelo de batida leva no iPhone ("beat: the model took").
  O link do story usa `com.instagram.sharedSticker.contentURL`, que não está na página pública da Meta.
- **Dois modelos para escolher:** o de hoje (uns 230 MB com o Instrumentos) e o BS-RoFormer SW (uns 350 MB em meia precisão), que
  faz as 4 partes sozinho. Ele topa se não esquentar demais. Em 50 músicas, sozinho contra o de hoje (dB): voz 11,19 e 11,33;
  bateria 10,21 e 9,27; baixo 7,58 e 7,46; melodia 7,19 e 6,00. Testar no branch `inspect-share`. A licença é desconhecida: os
  pesos não entram neste repositório.
- **Mashup manual e transições novas (26/12/2026):** só testados num Mac, com músicas inventadas, um modelo lento, sem trecho e com o modelo chegando tarde; ele testa no iPhone. Conferir se o Spotify dá o trecho ("stems: ... s of the next song in hand") e quanto demora.
- **Transição no estilo do StemFM (26/12/2026):** ordem das partes, tom, refrão e painel aberto só testados num Mac. No log: "the next song is come into at", "semitones" e "Spotify did not go to".
- **Pipocadas no áudio (João, 26/12/2026, 16:34):** no IPA de cf711a3d, que ele chamou de o mais estável até aqui (voltar para ele se o próximo piorar). Achadas no Mac com `stems clean`: a bateria antiga sumia de uma vez uns 10 s antes de a próxima entrar, zeros soltos no fim de cada bloco do Spotify ficavam no som, e o esticador passava do volume máximo com música alta, o que a saída corta (agora um limitador depois dele, `limit` em `SGSingGlide.m`). Conferir com ele no iPhone.
- **Transição pelo documento de 26/12/2026:** só testada num Mac, com músicas inventadas. No log: "bars of this song and" (a janela e por quê), "the way to the next song is made", "parts are known". Do documento não dá para fazer: separar num servidor (é no iPhone) e ter a próxima inteira antes de o Spotify entregá-la (só o trecho de 30 s, então janela longa repete 4 ou 8 compassos). A continuação sem fim é o Autoplay do Spotify.
- **COCOLA** (MIT, 5 s a 16 kHz, EfficientNet-B0), prometida para depois: dá uma nota de quanto duas partes combinam, para escolher tom e trecho. A licença dos pesos não está dita.
- **DJ do Spotify:** no log, "Spotify has of the next song:" diz se ele manda pontos de mixagem prontos nos metadados.
- **Modo stem:** o ícone é nosso: ele pediu a cruz de pontos do stem.fm, que é o logo deles. As 4 partes precisam do Feature Beta.
  Nada de copiar código, ícone ou modelo do StemFM. O Spotify só entrega o som de uma música por vez, então a música atual é lida e
  separada até uns 28 s à frente e segue dali enquanto a próxima carrega. É por isso que a tela bloqueada mostra a próxima alguns segundos antes.
- **Cache das músicas já separadas** (o do Vitrine): juntar com o nosso motor, para o modo stem não separar de novo.
