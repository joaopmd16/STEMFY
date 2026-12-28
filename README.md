<h1 align="center">Stemfy</h1>

<p align="center">O Spotify do iPhone em vidro, com um modo stem que mistura uma música na outra.</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-26%2B-000000?style=for-the-badge&logo=ios&logoColor=white" alt="iOS 26 ou mais novo">
  <img src="https://img.shields.io/badge/Spotify-9.2.10-1ED760?style=for-the-badge&logo=spotify&logoColor=white" alt="Spotify 9.2.10">
  <img src="https://img.shields.io/badge/Mac-n%C3%A3o_precisa-2671E5?style=for-the-badge&logo=githubactions&logoColor=white" alt="Não precisa de Mac">
  <img src="https://img.shields.io/badge/Licen%C3%A7a-GPL_v3-blue?style=for-the-badge" alt="GPL-3.0">
</p>

<p align="center">
  <a href="#o-que-é">O que é</a> ·
  <a href="#instalar-passo-a-passo">Instalar</a> ·
  <a href="#usar-o-modo-stem">Usar o Modo stem</a> ·
  <a href="#como-funciona-por-dentro">Por dentro</a> ·
  <a href="#deu-errado">Deu errado?</a> ·
  <a href="#créditos">Créditos</a>
</p>

<p align="center">
  <img src="docs/screenshots/stem-transition.webp" width="30%" alt="Modo stem passando de uma música para a outra: bateria, baixo, melodia e voz trocam uma de cada vez">
  <img src="docs/screenshots/stem-discs.webp" width="30%" alt="As 4 partes se juntando em dois discos e voltando">
  <img src="docs/screenshots/stem-options.webp" width="30%" alt="Opções do modo stem, com a roda de tons">
</p>

<p align="center"><sub>Transição (acelerada) · Discos e partes · Opções e tom</sub></p>

<p align="center">
  <img src="docs/screenshots/home.webp" width="18%" alt="Início">
  <img src="docs/screenshots/album.webp" width="18%" alt="Álbum">
  <img src="docs/screenshots/playlist.webp" width="18%" alt="Playlist">
  <img src="docs/screenshots/queue.webp" width="18%" alt="Fila">
</p>

## O que é

O Stemfy é uma modificação do app do Spotify para iPhone, sem jailbreak. Ele nasceu do
[Vitrine](https://github.com/My-Name-Is-Jeff/vitrine), que refaz o visual do Spotify em Liquid Glass, e acrescenta um **Modo stem**: o app
separa cada música em voz, bateria, baixo e melodia, no próprio iPhone, e passa de uma música para a outra trocando essas partes no ritmo.

**O que tem aqui**

- **Modo stem:** transições automáticas entre as músicas da fila, mashup de duas músicas, volume de cada parte, crossfader, tom e velocidade.
- **Karaokê na barra do player:** um slider que vai de só voz a só melodia.
- **Card da letra:** segure uma linha da letra para montar um card, com foto ou Canvas em vídeo no fundo, e mandar para os Stories.
- **Canvas em tela cheia:** um toque no meio do vídeo deixa só ele, com o nome da música e o artista.
- **Tela limpa:** some com os botões do player, para tirar print.
- **O visual do Vitrine:** player, letra, playlists, álbuns, artistas e Live Activity.

**O que não tem:** nada de Premium liberado e nada de bloqueio de anúncios. O Stemfy muda o visual e a mistura; a sua conta continua como é.

> Dentro do app, os ajustes ainda aparecem com o nome Vitrine, e o arquivo gerado se chama `vitrine-<versão>.ipa`.

## Instalar, passo a passo

Você gera o seu próprio app pelo GitHub e instala pelo computador. Não precisa de Mac.

### O que você precisa

| | |
|---|---|
| iPhone | iOS 26 ou mais novo. O visual novo foi feito para ele, e o Modo stem precisa do iOS 18. |
| IPA do Spotify | O arquivo do app, descriptografado, de preferência da versão **9.2.10**. Este projeto não fornece nem indica onde baixar. |
| Conta no GitHub | Gratuita. |
| Computador | Windows ou Mac, com o [Sideloadly](https://sideloadly.io). |
| Apple ID | O gratuito serve, mas o app vence em 7 dias e precisa ser instalado de novo. |

### 1. Faça a sua cópia do projeto

1. Entre no GitHub e clique em **Fork**, no alto desta página.
2. Na sua cópia, abra a aba **Actions** e confirme que quer ativar os workflows.

### 2. Deixe o IPA com um link direto

O link precisa baixar o arquivo na hora, sem página no meio. No Google Drive, compartilhe como "qualquer pessoa com o link", copie o código que
fica entre `/d/` e `/view` e monte assim:

```text
https://drive.usercontent.google.com/download?id=CODIGO_DO_ARQUIVO&export=download&confirm=t
```

### 3. Gere o app

1. Na aba **Actions**, escolha **Build IPA from your own Spotify IPA**.
2. Clique em **Run workflow**, cole o link em **Direct link to a decrypted Spotify IPA** e confirme.
3. Espere de 10 a 20 minutos, até aparecer o sinal verde.

O link fica escondido no log.

### 4. Baixe

1. Abra a execução que terminou e desça até **Artifacts**.
2. Clique em **vitrine.ipa**. O que baixa é um `.zip`.
3. **Extraia o zip.** O arquivo que interessa é o `.ipa` que está dentro.

> Em um repositório público, qualquer pessoa logada no GitHub consegue baixar o que você gerou. Depois de baixar, apague o artifact.

### 5. Instale no iPhone

1. Ligue o iPhone no computador pelo cabo e toque em **Confiar**.
2. Abra o Sideloadly e arraste o `.ipa` para dentro dele.
3. Escreva o seu Apple ID e clique em **Start**.
4. No iPhone, ligue o **Modo de Desenvolvedor** em Ajustes → Privacidade e Segurança. A opção só aparece depois da instalação.
5. Em Ajustes → Geral → VPN e Gerenciamento de Dispositivo, toque no seu Apple ID e em **Confiar**.

### 6. Ligue o visual e o Modo stem

1. Abra o app e entre na sua conta.
2. Nos ajustes do Spotify, abra **Ajustes do Vitrine**, ligue **Interface redesenhada** e reinicie o app.
3. Toque uma música, abra o player, toque em **⋯** e ligue **Modo stem**.
4. Na primeira vez, o app baixa os modelos que separam a música, uns 230 MB. Use o Wi-Fi.

### Atualizar

Clique em **Sync fork** na sua cópia, gere de novo e instale por cima, com o **mesmo Apple ID**. Os seus ajustes ficam.

## Usar o Modo stem

Com o Modo stem ligado, toque no botão dos dois círculos, no alto do player. O player vira um disco, e a barra mostra o trecho da música que vai tocar,
com a capa da próxima no ponto em que ela entra. A primeira transição leva cerca de 1 minuto para ficar pronta.

| Faça isto | Acontece isto |
|---|---|
| Nada | A próxima da fila entra sozinha, misturada, no ponto marcado na barra |
| Toque em passar | Vai direto para a próxima |
| Segure passar | Força a transição agora |
| Toque no botão do disco | Mashup: a voz desta música com a base de outra da fila. Outro toque desfaz |
| Passe o dedo no disco, no mashup | Troca a outra música |
| Arraste o botão do meio de um disco para o outro | Crossfader entre as duas |
| Abra as 4 partes e toque numa bolinha | Liga ou desliga voz, bateria, baixo ou melodia |
| Segure uma ou mais bolinhas | Só elas tocam, até você soltar |
| Segure uma bolinha e arraste para cima ou para baixo | Muda o volume dela |
| Toque na pílula que aparece 5 s antes da transição | Começa a transição na hora |
| Segure essa pílula | A música fica: a marca vai mais para a frente |
| Toque no botão dos controles | Abre as **Opções de mixagem** |

**Nas Opções de mixagem**

- **Duração:** Curto, Equilibrada, Música inteira ou Desativado. A marca na barra muda na hora.
- **Estratégia de stems:** Automático escolhe o que cada parte faz: trocar, entrar como uma camada fina, ficar ou sair. Ou escolha você: Completa, Só groove ou Textura.
- **A próxima começa:** no drop ou do início.
- **Próxima sugerida:** as músicas da fila, da que mais combina para a que menos combina, por BPM e tom.
- **Ajustar a outra música:** como o tom dela se encaixa no desta. Camelot é o padrão.
- **Velocidade:** de 0,8x a 1,2x, sem mudar o tom.
- **Encaixar na batida:** o que você liga, desliga ou segura espera a batida.
- **Mashup:** de qual música vem cada parte, e com que rapidez uma toma o lugar da outra.

## Como funciona por dentro

```mermaid
flowchart LR
    A[Música que toca] --> B[Separação no iPhone]
    C[Trecho de 30 s da próxima] --> B
    B --> D[Voz, bateria, baixo e melodia]
    D --> E[BPM, compasso e tom]
    E --> F[Transição montada antes da hora]
    F --> G[A próxima entra no drop]
```

1. **Separação.** Modelos em Core ML separam a música no iPhone, no Neural Engine quando ele dá conta. Nada do som sai do aparelho.
2. **Batida e tom.** Um modelo aberto, o Beat This!, acha o compasso. O tom sai das notas da própria música.
3. **Duração.** A transição é contada em compassos: mais curta quando o BPM e o tom das duas combinam, mais longa quando não. No tipo curta, no máximo 8 compassos.
4. **Troca das partes.** Sempre na mesma ordem. Só troca o que combina: uma parte que brigaria com a outra música fica de fora, ou entra como uma camada fina,
   sem grave. Assim há sempre um baixo só e uma bateria só mandando. A voz é a última:

```text
              começo da transição                         fim da barra
Bateria       ■ entra dos agudos para o bumbo
Baixo                     ■ troca de uma vez, no compasso
Melodia                               ■ uma abafa, a outra abre
Voz                                               ■ sai por último
                                                          ▲ o beat da próxima cai aqui
```

**O limite:** o Spotify entrega o som de uma música por vez. Até ele entregar a próxima, o app só tem um trecho de 30 segundos dela. Por isso, em
transições longas, esse trecho se repete.

### Quer mexer no código?

É um tweak em Theos, escrito em Objective-C e Logos.

- [`docs/tweaks.md`](docs/tweaks.md): o guia completo do código (em inglês).
- [`AGENTS.md`](AGENTS.md): as regras do projeto e o que confere cada uma (em inglês).
- [`docs/fork.md`](docs/fork.md): tudo o que é do Stemfy, e onde está.
- [`docs/proximas-atualizacoes.md`](docs/proximas-atualizacoes.md): o que vem por aí.
- `make check` roda as conferências em qualquer computador. `make release` gera o IPA em um Mac com Theos e Xcode; o passo a passo está no
  [README do Vitrine](https://github.com/My-Name-Is-Jeff/vitrine#build-on-a-mac).

## Deu errado?

| O que aparece | O que fazer |
|---|---|
| O build falha com **Not an IPA** | O link abre uma página em vez do arquivo. Monte o link direto, como no passo 2. |
| O build falha com **The job was not acquired by Runner** | Faltou Mac livre no GitHub. Rode de novo. |
| O Sideloadly mostra **no_app_root** | Você colocou o zip. Extraia e use o `.ipa` de dentro. |
| O app parou de abrir depois de uns dias | O Apple ID gratuito vence em 7 dias. Instale por cima, com o mesmo Apple ID. |
| O Modo stem não aparece no ⋯ | Ele precisa do iOS 18 ou mais novo e da **Interface redesenhada** ligada. |
| A transição não começou | Veja o aviso embaixo do nome do artista: ele diz o que falta, como modelo baixando ou iPhone quente. |

O Spotify muda por dentro a cada versão. A usada aqui é a **9.2.10**; outras podem gerar o app e falhar em alguma parte.

## Créditos

- [Vitrine](https://github.com/My-Name-Is-Jeff/vitrine), de onde o Stemfy saiu: o visual e a maior parte do código.
- [spoti.pw](https://github.com/skopevoj/spoti.pw), de Vojtěch Škopek, de onde o Vitrine saiu (0.21.1, commit `c790445`, de 23/09/2026, a última
  versão em GPL-3.0). Os dois foram modificados desde então.
- [Beat This!](https://github.com/CPJKU/beat_this) (MIT), o modelo que acha a batida.
- Passable (MIT), de Nikolaus Marek, a base do jeito de esticar o som sem mudar o tom.
- [cyan](https://github.com/asdfzxcvbn/pyzule-rw), [Theos](https://theos.dev) e [FLEX](https://github.com/FLEXTool/FLEX), as ferramentas do build e
  de inspeção.
- [EeveeSpotify Reincarnated](https://github.com/SideloadLabs/EeveeSpotifyReincarnated), [Clover](https://github.com/SpyGdev/Clover), de SpyGdev, e
  [AMLL TTML DB](https://github.com/amll-dev/amll-ttml-db) (CC0), usados pelo Vitrine.

Licença [GPL-3.0](LICENSE). O modo stem se inspira no jeito de misturar do STEM.FM, sem usar código, ícones ou modelos dele. Projeto sem ligação
com o Spotify, com a Apple ou com o STEM.FM.
