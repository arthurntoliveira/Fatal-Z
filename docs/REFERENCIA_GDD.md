# Fatal Z — Referência para o GDD

Este documento reúne, num lugar só, tudo o que a equipe precisa para escrever o
GDD (Game Design Document): a proposta, o loop de jogo, o mapa e **todos os números
do jogo como estão no código hoje**. Cada seção diz de qual arquivo os números
vêm, para conferir ou mudar depois.

O `README.md` na raiz descreve o jogo em inglês com mais detalhe técnico (rede,
testes, estrutura de pastas, como regenerar o mapa). Este arquivo é o resumo de
design.

> Os números aqui são os do jogo na dificuldade única (HARD), já com os
> multiplicadores aplicados, salvo quando dito o contrário.

---

## 1. Visão geral

| | |
|---|---|
| **Nome** | Fatal Z |
| **Slogan** | HOW LONG CAN YOU LAST? |
| **Gênero** | Sobrevivência contra hordas em rounds, top-down 2D, pixel art (no estilo de Call of Duty: Zombies) |
| **Engine** | Godot 4.7 |
| **Modos** | Solo e multiplayer cooperativo (até 4 jogadores em rede local ou VPN tipo Radmin) |
| **Plataforma** | PC (Windows), teclado e mouse ou controle |
| **Mapas** | 1: THE CITY |
| **Fim de jogo** | Não há vitória: o objetivo é chegar ao round mais alto possível |

### História

Um homem está saindo de férias quando sofre um acidente e entra em coma.
Enquanto ele está desacordado, um vírus zumbi se espalha e infecta a
humanidade. Ele acorda num hospital abandonado, numa cidade que caiu, com uma
pistola e sem ter para onde fugir. Para sobreviver ao apocalipse, precisa
resistir, um round de cada vez. O herói não tem nome: o jogador o escolhe na
pulseira do hospital, na primeira vez que abre o jogo.

### Pilares de design

1. **Um round de cada vez:** a tensão sobe a cada round (mais zumbis, mais
   vida, mais rápidos, tipos novos), e o intervalo de 10 s entre rounds é a
   hora de gastar os pontos.
2. **Pontos são dinheiro:** cada tiro que acerta paga. O jogador decide entre
   abrir o mapa, girar a caixa, comprar armas, seringas ou o Infestor.
3. **A cidade conta a história:** áreas fechadas por barricadas, energia a
   restaurar, máquinas que acendem quando a luz volta.
4. **Tudo na pixel art:** efeitos físicos, sem brilhos flutuantes; nenhum
   número de dano na tela; nenhum arquivo de áudio (todos os sons são
   sintetizados pelo próprio jogo).

---

## 2. Fluxo de telas

1. **Primeira vez:** a história é datilografada na tela, depois o jogador
   escreve o nome do herói na pulseira do hospital (é também o nome da conta).
2. **Menu principal:** SOLO, MULTIPLAYER, CONTROLS, SETTINGS, CREDITS, QUIT.
   SOLO e MULTIPLAYER mostram o melhor resultado (round e pontuação). O fundo é
   a própria cidade à noite, filmada como câmera de segurança.
   **SETTINGS** (também no menu de pausa): janela ou tela cheia, tamanho da
   janela, vsync, volume geral / do jogo / da interface (passos de 10%),
   sensibilidade do mouse (50% a 200%) e as teclas (duas páginas). Tudo é
   aplicado e salvo na hora, em `user://settings.cfg`.
3. **Solo:** escolhe o mapa e START.
4. **Multiplayer:** HOST A GAME abre um lobby; quem entra marca READY; o jogo
   começa após contagem de 3 s quando todos estão prontos.
5. **Partida.**
6. **Fim de jogo:** round alcançado, pontuação, estatísticas (abates, pontos
   ganhos, precisão, barricadas abertas, giros da caixa, chefes mortos, tempo),
   recorde e NEW BEST RUN. Opções: PLAY AGAIN ou MAIN MENU.

Telas de carregamento cobrem toda troca pesada de cena.

---

## 3. Loop de jogo

```
Round começa → zumbis saem das portas → matar ganha pontos
      ↑                                          ↓
Intervalo de 10 s ← round termina ← todos os zumbis do round mortos
      ↓
Gastar pontos: abrir barricadas, armas de parede, caixa misteriosa,
restaurar a energia, seringas, Infestor
```

- O jogador começa no **HOSPITAL GROUNDS** com **500 pontos** e a **Service
  Pistol**.
- Leva **2 armas**; pegar uma terceira substitui a que está na mão.
- A vida se regenera depois de alguns segundos sem levar dano.
- No solo, o jogo acaba quando o jogador morre (a seringa RECOVERY dá até 3
  chances de levantar sozinho).

---

## 4. Controles

| Ação | Teclado e mouse | Controle |
|---|---|---|
| Mover | WASD / setas | Analógico esquerdo |
| Mirar | Mouse (botão direito segura o zoom) | — |
| Atirar | Botão esquerdo | — |
| Deslizar (recarga de 5 s) | Espaço | A |
| Coronhada | V | B |
| Recarregar | R | — |
| Trocar de arma | Roda do mouse / Q / E | — |
| Comprar / usar | F | X |
| Pausa | Esc | — |

As teclas e os botões do mouse podem ser trocados em SETTINGS > KEYS (as
setas, a roda do mouse e o controle continuam valendo). Uma tecla que já é de
outra ação troca de lugar com ela. Os avisos do HUD e a tela CONTROLS mostram
sempre a tecla escolhida.

---

## 5. O mapa: THE CITY

A cidade inteira, dividida em **8 áreas** por barricadas nas ruas. Abrir uma
barricada (F) faz ela desabar e libera a área de trás. Uma barricada entre duas
áreas já abertas por outro caminho cai sozinha. Zumbis só saem das portas de
áreas abertas.

| Área | Abre a partir de (preço) |
|---|---|
| HOSPITAL GROUNDS | início |
| OLD FACTORY | Hospital grounds (750) |
| SURVIVOR CAMP | Hospital grounds (1000), Central plaza (1000) |
| CENTRAL PLAZA | Hospital grounds (1000), Survivor camp (1000) |
| RESIDENTIAL BLOCK | Old factory (1000), Central plaza (1000) |
| THE SCHOOL | Central plaza (1250), Survivor camp (1250) |
| ARMY CHECKPOINT | Survivor camp (1250) |
| GAS STATION | The school (1500), Army checkpoint (1500) |

São 11 barricadas, somando 12.500 pontos. Para chegar às 8 áreas bastam 7
delas (entre 7.500 e 8.500 pontos, dependendo do caminho).

Fonte: `data/maps/01_city.tres`.

### Pontos de interesse

| O quê | Onde |
|---|---|
| Início do jogador | Hospital |
| Caixa misteriosa | 7 pontos possíveis: hospital, ferro-velho, acampamento, base militar, praça, parquinho, beco. **Começa num ponto sorteado** a cada partida |
| Peças do gerador | Beco dos apartamentos (fusível), escola (chicote elétrico), acampamento (correia), posto (filtro de combustível) |
| Gerador a diesel | Ferro-velho da fábrica |
| Máquinas de seringa | Uma por área (ver seção 10) |
| INFESTOR | Areia ao lado do bunker militar |

---

## 6. Rounds

| Round | Zumbis (solo) | Vivos ao mesmo tempo | Vida do zumbi comum | Velocidade | Corredores | Intervalo entre grupos (s) | Por grupo | Tipos |
|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 1 | 8 | 9 | 143 | ×0.81 | 0% | 2.20 | 1 | comum 100% |
| 2 | 10 | 10 | 193 | ×0.90 | 0% | 2.05 | 1 | comum 100% |
| 3 | 14 | 13 | 243 | ×0.99 | 0% | 1.90 | 1 | comum 93%, saltador 7% |
| 4 | 16 | 14 | 293 | ×1.06 | 9% | 1.77 | 1 | comum 86%, saltador 14% |
| 5 | 20 | 16 | 343 | ×1.12 | 18% | 1.65 | 1 | comum 77%, saltador 18%, cuspidor 5% |
| 6 | 24 | 18 | 393 | ×1.14 | 27% | 1.53 | 1.15 | comum 69%, saltador 22%, cuspidor 8% |
| 7 | 26 | 20 | 443 | ×1.16 | 36% | 1.42 | 1.3 | + tanque 1% |
| 8 | 30 | 21 | 493 | ×1.19 | 45% | 1.32 | 1.45 | + tanque 2% |
| 9 | 34 | 24 | 543 | ×1.21 | 54% | 1.23 | 1.6 | + tanque 4% |
| **10** | **23 + chefe** | 25 | 593 | ×1.23 | 55% | 1.14 | 1.75 | + tanque 5% |
| 12 | 46 | 29 | 679 | ×1.28 | 55% | 0.99 | 2.05 | |
| 15 | 61 | 30 | 832 | ×1.34 | 55% | 0.80 | 2.5 | |
| **20** | **53 + chefe** | 30 | 1167 | ×1.40 | 55% | 0.55 | 3 | |
| 25 | 116 | 30 | 1637 | ×1.40 | 55% | 0.50 | 3 | |
| **30** | **90 + chefe** | 30 | 2296 | ×1.40 | 55% | 0.50 | 3 | |

- **Curva suave:** a quantidade de zumbis, quantos ficam vivos ao mesmo tempo, o
  ritmo e o tamanho dos grupos sobem um pouco a cada round, sem saltos (antes o
  round 3 já trazia o dobro do round 2 e o round 8 subia de 20 para 28 vivos de
  uma vez). "Por grupo" é a média: 1.45 quer dizer 1 ou 2, com 45% de chance de 2.
- **Corredores** são zumbis comuns 75% mais rápidos (a partir do round 4).
- **A cada 10 rounds** vem o chefe PATIENT ZERO, e a horda é 40% menor. O round
  só acaba quando ele morre; ele deixa um Max Ammo.
- A vida cresce 35% por round até o round 10, depois 7% por round.
- **Intervalo entre rounds:** 10 s.
- A horda cerca o jogador: cerca de metade dos zumbis comuns e saltadores vai
  pelos lados, novos zumbis preferem portas do lado oposto, e às vezes um sai
  do chão atrás do jogador.

Fonte: `scripts/rounds/rounds.gd`, com a dificuldade de `scripts/game/difficulty.gd`.

---

## 7. Zumbis

Valores base (round 1, antes da dificuldade; a vida e o dano são multiplicados
por 1,3 no HARD).

| Tipo | Vida | Velocidade (px/s) | Dano | Pontos por abate | Desde o round | Comportamento |
|---|---:|---:|---:|---:|---:|---|
| Comum (Walker) | 110 | 78 | 20 | 60 | 1 | Arrasta-se e arranha. Do round 4 em diante, alguns correm |
| Saltador (Leaper) | 80 | 104 | 16 | 80 | 3 | Rápido e frágil; se agacha e salta. Um tiro no ar o derruba |
| Cuspidor (Spitter) | 130 | 56 | 20 | 80 | 5 | Mantém distância e cospe ácido que queima e deixa lento |
| Tanque (Tank) | 650 | 46 | 28 | 250 | 7 | Grande e resistente; investe. Bater numa parede o atordoa |
| PATIENT ZERO (chefe) | 3500 | 56 | 30 | 1500 | 10, 20, 30... | Investe, pula no jogador e bate no chão (um anel vermelho marca onde vai cair). Abaixo de metade da vida fica enfurecido: mais rápido e ataca mais (no solo, um pouco menos que em grupo) |

- Vida do chefe no HARD: 6.143 no round 10, 10.749 no round 20, 15.356 no round 30
  (e +100% por jogador a mais no multiplayer: 12.285 com 2 jogadores e 24.570
  com 4 no round 10).
- Enfurecido, o chefe continua difícil mas deixa uma janela para atirar: depois
  de cada pancada fica 0,6 s parado. Sozinho, ele bate a cada 2,3 s e emenda uma
  investida em 35% das vezes; em grupo, a cada 1,7 s e 75% das vezes.
- O cuspidor mira onde o jogador vai estar quando a gosma cair. A poça fica 9 s
  no chão e deixa quem pisa nela 45% mais lento; um acerto direto cobre a tela
  de gosma verde: por 1,5 s mal dá para ver através dela, depois ela escorre e some até os 5 s
  (vida, munição e avisos continuam visíveis).
- Os zumbis bloqueiam a passagem do jogador (sem prender: dá para se espremer
  devagar); o slide atravessa e empurra os zumbis para o lado.

Fonte: `scripts/zombies/zombie_catalog.gd`.

---

## 8. Armas

São **50 armas** em **10 tipos**. Todas as armas de um tipo atiram igual; o que
muda é a arte e o som de cada uma.

| Tipo | Dano | Atravessa | Tiros/s | Pente | Recarga (s) | Pentes extras | Qtd. de armas |
|---|---:|---:|---:|---:|---:|---:|---:|
| Pistola | 40 | 1 | 5 | 12 | 1.0 | 6 | 8 |
| Revólver | 95 | 2 | 2.4 | 6 | 1.6 | 6 | 3 |
| SMG | 24 | 1 | 13 (auto) | 30 | 1.4 | 5 | 17 |
| Fuzil | 38 | 1 | 9 (auto) | 30 | 1.8 | 5 | 6 |
| Escopeta | 24 × 8 bagos | 1 | 1.4 | 6 | 2.0 | 6 | 6 |
| Cano serrado | 22 × 10 bagos | 1 | 3 | 2 | 1.5 | 12 | 2 |
| Metralhadora (LMG) | 40 | 2 | 11 (auto) | 100 | 3.2 | 3 | 2 |
| Sniper | 260 | 4 | 1 | 5 | 2.4 | 6 | 4 |
| Lança-foguetes | 320 (explosão) | — | 0.8 | 1 | 2.2 | 10 | 1 |
| Lança-granadas | 150 (explosão) | — | 1.2 | 4 | 2.6 | 6 | 1 |

- "Atravessa": quantos zumbis uma bala atravessa (perde 30% do dano em cada um).
- A **coronhada** (V) acerta até 3 zumbis à frente, empurra e atordoa. O dano
  cresce com a vida do zumbi, então poucos golpes sempre matam um zumbi comum.
- A munição só se repõe na parede (para armas de parede) ou com o Max Ammo.

Fontes: `scripts/weapons/weapon_catalog.gd` (tipos e lista) e
`scripts/game/arsenal.gd` (munição de reserva).

### Armas de parede

Desenhadas a giz nas paredes dos prédios. Comprar uma arma que já se tem
repõe a munição pela metade do preço.

| Arma | Tipo | Área | Preço |
|---|---|---|---:|
| Sawed-Off | Cano serrado | Hospital grounds | 500 |
| Classic SMG | SMG | Hospital grounds | 1000 |
| Frontier Revolver | Revólver | Old factory | 900 |
| Pump Shotgun | Escopeta | Survivor camp | 1200 |
| Service Rifle | Fuzil | Army checkpoint | 1400 |
| Coach Gun | Cano serrado | Central plaza | 500 |
| Hand Cannon | Revólver | Central plaza | 900 |
| Street SMG | SMG | The school | 1000 |
| Tactical Shotgun | Escopeta | Gas station | 1200 |
| Carbine | Fuzil | Residential block | 1400 |

Fonte: `data/maps/01_city.tres` (`wall_buys`).

### Caixa misteriosa

- **950 pontos** por giro. Começa num dos 7 pontos, sorteado a cada partida.
- Gira pelas armas e oferece uma ao acaso por 11 s; só quem girou pode pegar.
- Chance de cada tipo sair na caixa:

| Tipo | Chance |
|---|---:|
| SMG | 40.8% |
| Escopeta | 14.4% |
| Fuzil | 14.4% |
| Pistola | 8.4% |
| Revólver | 7.2% |
| Sniper | 5.8% |
| Metralhadora | 3.8% |
| Cano serrado | 3.4% |
| Lança-granadas | 1.1% |
| Lança-foguetes | 0.8% |

- **O urso:** os 4 primeiros giros num lugar são seguros; do quinto em diante,
  se houver outro ponto aberto para onde ir, cada giro tem 20% de chance de sair
  o urso. Os pontos voltam, a caixa ri, voa e reaparece em outro ponto
  aberto depois de 7 s.

Fontes: `scripts/game/arsenal.gd` e `scripts/rounds/mystery_box.gd`.

### INFESTOR (melhoria de arma)

- **15.000 pontos:** dobra o dano da arma na mão. As balas viram laser; as
  explosões viram plasma roxo.
- A arma melhorada volta com a munição cheia (pente e reserva).
- Cada arma carregada pode ser melhorada uma vez. Trocar a arma perde a
  melhoria.
- Precisa da energia restaurada.

Fonte: `scripts/weapons/alien_upgrade.gd`.

---

## 9. Economia

### De onde vêm os pontos

| Ação | Pontos |
|---|---:|
| Cada acerto (cada bago de escopeta conta como um acerto; zumbis atravessados também) | 10 |
| Abate de zumbi comum | 60 |
| Abate de saltador ou cuspidor | 80 |
| Abate de tanque | 250 |
| Abate do PATIENT ZERO | 1500 |
| Power-up NUKE (para todos) | 400 |
| Power-up DOUBLE POINTS (30 s) | tudo em dobro |

Como a vida dos zumbis cresce a cada round, **cada zumbi rende mais pontos com o
tempo**. Armas de dano baixo por acerto (SMG, escopeta) rendem mais pontos do
que armas de dano alto (sniper, revólver, lança-foguetes), como no CoD.

Fonte: `scripts/rounds/rounds.gd` e `scripts/rounds/round_director.gd`.

### Em que se gasta

| Item | Preço |
|---|---:|
| Barricadas | 750 a 1.500 (12.500 todas) |
| Armas de parede | 500 a 1.400 (munição: metade) |
| Caixa misteriosa | 950 por giro |
| Restaurar a energia | grátis (precisa achar as 4 peças) |
| Seringas | 5.000 a 10.000 (45.000 as seis) |
| INFESTOR | 15.000 por arma |

### Curva de renda (solo)

Pontos acumulados, já com os 500 iniciais, supondo que todos os zumbis do round
morrem com aquela arma (no solo é preciso matar todos para passar de round, então
a renda é bem previsível):

| Fim do round | Pistola ou fuzil | SMG ou escopeta |
|---:|---:|---:|
| 2 | ~2.400 | ~3.000 |
| 5 | ~12.000 | ~16.000 |
| 8 | ~32.000 | ~44.000 |
| 10 | ~48.000 | ~67.000 |
| 12 | ~80.000 | ~108.000 |

Marcos típicos:

- **Rounds 1 a 4:** uma barricada **ou** um giro da caixa por round. Apertado,
  mas justo.
- **Rounds 4 e 5:** a primeira seringa.
- **Rounds 7 e 8:** o INFESTOR.
- **Rounds 11 a 14:** tudo comprado (mapa aberto, 6 seringas, 2 armas
  melhoradas, cerca de 90 mil pontos).
- **Multiplayer:** cada jogador ganha cerca de 72% do solo com 2 jogadores e
  59% com 4. Os preços são os mesmos, então as compras chegam uns 2 rounds
  depois.

### Pontuação e recordes

- **Pontuação** = todos os pontos ganhos × 1,5 (multiplicador do HARD).
- O **recorde** é por modo (solo e multiplayer) e por mapa: vence o round mais
  alto e, no mesmo round, a maior pontuação.

---

## 10. Seringas (perks)

Só funcionam com a energia restaurada. Cada uma pode ser comprada uma vez e
todas se perdem ao cair ou morrer. Aplicar leva 1,6 s, e durante a aplicação o
jogador não atira nem recarrega.

| Seringa | Máquina | Preço | Efeito |
|---|---|---:|---|
| RECOVERY | Hospital (branca) | 5.000 | Regenera mais rápido. Solo: ao cair, levanta sozinho depois de 8 s (até 3 vezes por partida, depois a máquina apaga). Multiplayer: reanima colegas na metade do tempo |
| ENDURANCE | Residencial (verde) | 6.000 | 25% mais rápido |
| REFLEX | Base militar (roxa) | 7.000 | Deslizar a cada 2 s em vez de 5 |
| QUICK HANDS | Fábrica (azul) | 8.000 | Recarrega na metade do tempo |
| VITALITY | Posto (vermelha) | 9.000 | Vida máxima 250 (em vez de 100) |
| DOUBLE DOSE | Pátio da escola (amarela) | 10.000 | Dano em dobro e 33% mais tiros por segundo |

Fonte: `scripts/game/perks.gd`.

---

## 11. Jogador

| Atributo | Valor |
|---|---|
| Vida | 100 (250 com VITALITY) |
| Regeneração | começa 3,5 s depois do último dano, 35 de vida por segundo |
| Velocidade | 240 px/s (1 bloco = 48 px) |
| Deslizar | sai rápido e vai perdendo velocidade; recarga de 5 s |
| Coronhada | até 3 zumbis, recarga de 0,5 s |
| Caído (multiplayer) | rasteja e ainda atira; um colega segura F por 3 s para reanimar (volta com metade da vida); depois de 30 s sangra até morrer e volta no próximo round com a pistola inicial |

Fonte: `scripts/player/player.gd`.

---

## 12. Power-ups

Caem dos zumbis mortos: 3% de chance por abate, no máximo 4 por round, e
somem do chão depois de 26 s. Valem para o time todo.

| Power-up | Efeito |
|---|---|
| MAX AMMO | Enche a munição de todas as armas de todos |
| INSTA-KILL | 30 s: qualquer acerto mata (menos o chefe) |
| DOUBLE POINTS | 30 s: pontos em dobro |
| NUKE | Mata todos os zumbis do mapa (menos o chefe) e dá 400 pontos a cada jogador |

Fonte: `scripts/rounds/rounds.gd` e `scripts/rounds/round_director.gd`.

---

## 13. Dificuldade

Uma única dificuldade, **HARD**, no solo e no multiplayer:

| Vida dos zumbis | Dano recebido | Tamanho da horda | Velocidade | Ataques | Pontuação |
|---|---|---|---|---|---|
| ×1,3 | ×1,3 | ×1,25 | ×1,12 | 25% mais frequentes | ×1,5 |

No multiplayer, a horda cresce **45% por jogador a mais** e a vida do chefe
**100% por jogador a mais**.

Fonte: `scripts/game/difficulty.gd`.

---

## 14. Multiplayer

- Até 4 jogadores em rede local ou numa rede virtual (Radmin VPN).
- O host roda o jogo (zumbis, rounds, pontos, caixa, barricadas, power-ups) e
  os outros acompanham. Cada jogador controla seu personagem sem atraso.
- **Pontos são de cada jogador.** Power-ups valem para todos.
- **Fogo amigo:** tiros e explosões ferem os colegas com 10% do dano.
- **Morrer custa caro:** quem sangra até morrer perde metade dos pontos.
- **Pedir uma compra:** sem pontos para algo (arma, caixa, barricada, seringa),
  o jogador aperta T e o pedido aparece para o squad; quem apertar Y paga com
  os próprios pontos e o item vai para quem pediu.
- Morto, o jogador assiste a um colega e troca de colega com clique, Q / E ou
  a roda do mouse.
- O jogo acaba quando ninguém está de pé.
- Rede: ENet na porta UDP 24680; jogos são encontrados na UDP 24681.

---

## 15. Arte e som

- **Pixel art:** 1 pixel de arte ≈ 2 px do mundo. Efeitos com tons chapados,
  bordas duras e pontilhado, sem gradientes suaves. Fonte Jersey 10.
- **Efeitos físicos:** explosão é clarão, fogo que vira fumaça preta, chão
  levantado e destroços; nada de anéis brilhantes. Zumbis piscam ao levar tiro
  e a mira mostra um marcador de acerto (sem números de dano).
- **Interface limpa:** round, área, vida, pontos, seringas e, até a energia
  voltar, as peças do gerador; arma e munição no canto. Os menus parecem uma
  prancheta de hospital sobre a cidade filmada por câmera de segurança.
- **Som:** nenhum arquivo de áudio; tudo é sintetizado na hora em que o jogo
  abre (`scripts/fx/sound_lab.gd`). Cada arma tem um tiro próprio; recargas
  tocam passo a passo no tempo real da animação; zumbis gemem, rosnam e gritam
  antes de atacar; a cidade tem vento, fogo e sons distantes.
- **Sem música**, de propósito: o clima vem dos sons da cidade.

---

## 16. Onde mudar cada número

| O quê | Arquivo |
|---|---|
| Rounds (quantidade, vida, velocidade, tipos, ritmo, chefe, pontos, power-ups) | `scripts/rounds/rounds.gd` |
| Dificuldade | `scripts/game/difficulty.gd` |
| Fogo amigo, bloqueio dos zumbis, empurrão do slide, penalidade de morte, gosma do cuspidor, chefe enfurecido, pedidos de compra | `scripts/game/tuning.gd` |
| Opções de SETTINGS (tamanhos de janela, faixa da sensibilidade, passo do volume, ações com tecla trocável) | `scripts/game/settings.gd` |
| Zumbis (vida, velocidade, dano, pontos) | `scripts/zombies/zombie_catalog.gd` |
| Armas (dano, cadência, pente, recarga) | `scripts/weapons/weapon_catalog.gd` |
| Caixa, munição de reserva, arma inicial | `scripts/game/arsenal.gd` |
| Seringas | `scripts/game/perks.gd` |
| INFESTOR | `scripts/weapons/alien_upgrade.gd` |
| Mapa (áreas, barricadas, armas de parede, pontos da caixa) | `data/maps/01_city.tres` |
| Jogador (vida, regeneração, velocidade, deslize) | `scripts/player/player.gd` |
| Volume de cada som | `scripts/fx/sfx.gd` |
