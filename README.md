<h1 align="center">Stemfy</h1>

<p align="center">O Spotify do iPhone em vidro, com um modo stem que mistura uma música na outra.</p>

<p align="center"><b>Em beta:</b> já dá para usar no dia a dia, mas pode ter falhas. Achou uma? <a href="https://github.com/joaopmd16/STEMFY/issues/new">Conte aqui</a>.</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-26%2B-000000?style=for-the-badge&logo=ios&logoColor=white" alt="iOS 26 ou mais novo">
  <img src="https://img.shields.io/badge/Spotify-9.2.10-1ED760?style=for-the-badge&logo=spotify&logoColor=white" alt="Spotify 9.2.10">
  <img src="https://img.shields.io/badge/Mac-n%C3%A3o_precisa-2671E5?style=for-the-badge&logo=githubactions&logoColor=white" alt="Não precisa de Mac">
  <img src="https://img.shields.io/badge/Licen%C3%A7a-GPL_v3-blue?style=for-the-badge" alt="GPL-3.0">
</p>

<p align="center">
  <a href="#o-que-é">O que é</a> ·
  <a href="https://github.com/joaopmd16/STEMFY/releases/latest"><b>Baixar</b></a> ·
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

> Dentro do app, os ajustes ainda aparecem com o nome Vitrine, e o app gerado pelo GitHub se chama `vitrine-<versão>.ipa`.

## Instalar, passo a passo

Não precisa ter Mac nem jailbreak. Escolha um dos dois jeitos:

| | [Jeito 1: com o `.deb`](#jeito-1-com-o-deb) | [Jeito 2: gerar o IPA no GitHub](#jeito-2-gerar-o-ipa-no-github) |
|---|---|---|
| Como funciona | Você baixa o mod pronto, e o Sideloadly junta com o seu IPA do Spotify | Um Mac do GitHub monta o app completo para você, pela aba **Actions** |
| Para quem | Quase todo mundo | Quem quer tudo |
| Tempo | Uns 10 minutos | Uns 30 minutos |
| Conta no GitHub | Não precisa | Precisa, gratuita |
| Modo stem, letra, player e visual | Sim | Sim |
| Live Activity, ícones extras e gestos do AirPods | Não | Sim |

### Antes de começar

Separe isto, nos dois jeitos:

- [ ] **iPhone com iOS 26** ou mais novo, e uns 500 MB livres.
- [ ] **Cabo** para ligar o iPhone no computador.
- [ ] **Computador com Windows ou Mac.**
- [ ] **[Sideloadly](https://sideloadly.io)** instalado. No Windows ele precisa do **iTunes e do iCloud baixados do site da Apple**, não os da Microsoft Store. Se
      você tem os da Store, desinstale antes. Os links certos estão na página do Sideloadly.
- [ ] **O seu IPA do Spotify**, descriptografado, de preferência da versão **9.2.10**. Este projeto não fornece nem indica onde baixar.
- [ ] **Um Apple ID.** O gratuito serve, mas o app vence em 7 dias e precisa ser instalado de novo. Se preferir, use um Apple ID só para isso.

---

## Jeito 1: com o `.deb`

### 1. Baixe o Stemfy

1. Abra a [versão mais nova, em Releases](https://github.com/joaopmd16/STEMFY/releases/latest).
2. Em **Assets**, clique em **Stemfy-1.0.deb**.
3. Não abra nem extraia: ele entra inteiro no Sideloadly.

### 2. Ligue o iPhone no computador

1. Conecte o cabo e desbloqueie o iPhone.
2. Toque em **Confiar** e digite o código do iPhone.

### 3. Monte e instale pelo Sideloadly

1. Abra o Sideloadly. O seu iPhone precisa aparecer na lista de aparelhos.
2. Arraste o **IPA do Spotify** para o ícone de arquivo, no alto à esquerda.
3. Escreva o seu **Apple ID**.
4. Abra **Advanced Options**.
5. Na parte de injeção, clique em **+dylib/deb** e escolha o **Stemfy-1.0.deb**. O nome dele aparece na lista.
6. Confira se **Cydia Substrate** está marcado. **Sem ele o app fecha ao abrir.**
7. Clique em **Start**. Digite a senha do Apple ID e o código de verificação, se ele pedir.
8. Espere a mensagem de que terminou, sem tirar o cabo.

Agora vá para [Primeira vez no iPhone](#primeira-vez-no-iphone).

---

## Jeito 2: gerar o IPA no GitHub

Quem monta o app é um Mac do próprio GitHub, de graça em repositório público. Você roda isso na **sua** cópia do projeto, porque o GitHub só deixa o dono usar o
Actions de um repositório, e o seu IPA do Spotify não passa por aqui.

### 1. Faça a sua cópia do projeto

1. Entre no GitHub e abra **[Criar a minha cópia](https://github.com/joaopmd16/STEMFY/fork)** (é o botão **Fork**, no alto desta página). Clique em **Create fork**.
2. Na sua cópia, abra a aba **Actions** e clique em **I understand my workflows, go ahead and enable them**.

### 2. Deixe o IPA do Spotify com um link direto

O link precisa baixar o arquivo na hora, sem página no meio. No Google Drive:

1. Suba o IPA e compartilhe como **qualquer pessoa com o link**.
2. Copie o código que fica entre `/d/` e `/view` no link.
3. Monte assim, trocando `CODIGO_DO_ARQUIVO`:

```text
https://drive.usercontent.google.com/download?id=CODIGO_DO_ARQUIVO&export=download&confirm=t
```

### 3. Gere o app

1. Na aba **Actions** da sua cópia, escolha **Build IPA from your own Spotify IPA**, na lista da esquerda.
2. Clique em **Run workflow**, à direita, cole o link em **Direct link to a decrypted Spotify IPA** e clique no botão verde **Run workflow**.
3. Espere de 10 a 20 minutos, até aparecer o sinal verde. O link fica escondido no log.

### 4. Baixe

1. Abra a execução que terminou e desça até **Artifacts**.
2. Clique em **vitrine.ipa**. O que baixa é um `.zip`.
3. **Extraia o zip.** O arquivo que interessa é o `.ipa` que está dentro.
4. **Apague o artifact.** Numa cópia pública, qualquer pessoa logada no GitHub consegue baixar o que você gerou, e ele tem o app do Spotify dentro. Apague também o
   compartilhamento no Drive.

### 5. Instale

1. Ligue o iPhone no computador pelo cabo e toque em **Confiar**.
2. Abra o Sideloadly e arraste o `.ipa` para dentro dele. Aqui **não** precisa do `.deb`: ele já está dentro.
3. Escreva o seu Apple ID e clique em **Start**.

---

## Primeira vez no iPhone

Vale para os dois jeitos.

### 1. Libere o app

1. Em **Ajustes → Privacidade e Segurança → Modo de Desenvolvedor**, ligue e reinicie o iPhone. A opção só aparece depois da instalação.
2. Em **Ajustes → Geral → VPN e Gerenciamento de Dispositivo**, toque no seu Apple ID e em **Confiar**.

### 2. Ligue o visual

1. Abra o Spotify e entre na sua conta.
2. Pelo `.deb`, aparece um aviso de que o app foi instalado sem as mudanças do Vitrine. **É normal:** toque em OK.
3. Nos ajustes do Spotify, abra **Ajustes do Vitrine**.
4. Ligue **Interface redesenhada** e reinicie o app.

### 3. Ligue o Modo stem

1. Toque uma música e abra o player.
2. Toque em **⋯** e ligue **Modo stem**.
3. Fique no **Wi-Fi**: na primeira vez, o app baixa os modelos que separam a música, uns 230 MB.
4. Toque no **botão dos dois círculos**, no alto do player.
5. Deixe a música tocar. A primeira transição leva cerca de 1 minuto para ficar pronta.

### Atualizar

- **Jeito 1:** baixe o `.deb` novo e repita a instalação, com o mesmo IPA do Spotify.
- **Jeito 2:** clique em **Sync fork** na sua cópia, gere de novo e instale.

Nos dois, instale **por cima**, sem apagar o app, e com o **mesmo Apple ID**. Os seus ajustes ficam. Com o Apple ID gratuito, faça isso também a cada 7 dias.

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
| O app fecha ao abrir (jeito 1) | Instale de novo com **Cydia Substrate** marcado e confira se o IPA é o original do Spotify, descriptografado, na versão 9.2.10. |
| O Spotify abre igual ao normal, sem **Ajustes do Vitrine** | O `.deb` não entrou. Escolha ele de novo em **+dylib/deb** antes do **Start**. |
| O iPhone não aparece no Sideloadly | Desbloqueie, toque em **Confiar** e troque o cabo ou a porta. No Windows, use o iTunes do site da Apple. |
| **Desenvolvedor não confiável** | Confie no seu Apple ID em **VPN e Gerenciamento de Dispositivo**. |
| O iPhone pede o Modo de Desenvolvedor | Ligue em **Ajustes → Privacidade e Segurança** e reinicie. |
| Bateria e baixo não acendem | O modelo ainda está baixando ou carregando. Fique no Wi-Fi e espere um pouco. |
| O build falha com **Not an IPA** | O link abre uma página em vez do arquivo. Monte o link direto, como no passo 2 do jeito 2. |
| O build falha com **The job was not acquired by Runner** | Faltou Mac livre no GitHub. Rode de novo. |
| O Sideloadly mostra **no_app_root** | Você colocou o zip. Extraia e use o `.ipa` de dentro. |
| O app parou de abrir depois de uns dias | O Apple ID gratuito vence em 7 dias. Instale por cima, com o mesmo Apple ID. |
| O Modo stem não aparece no ⋯ | Ele precisa do iOS 18 ou mais novo e da **Interface redesenhada** ligada. |
| A transição não começou | Veja o aviso embaixo do nome do artista: ele diz o que falta, como modelo baixando ou iPhone quente. |

O Spotify muda por dentro a cada versão. A usada aqui é a **9.2.10**; outras podem abrir e falhar em alguma parte.

Não resolveu? [Abra uma issue](https://github.com/joaopmd16/STEMFY/issues/new) com o modelo do iPhone, o iOS, a versão do Spotify, qual jeito você usou e um print.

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
