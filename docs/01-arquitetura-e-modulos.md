# 1. Arquitetura, Diagrama Completo e Módulos

> [← Voltar ao Índice](README.md) | [Próximo: Máquinas de Estado →](02-maquinas-de-estado.md)

---

## 1.1. Descrição do Projeto

O projeto consiste na implementação em hardware (**VHDL**) de um jogo 2D interativo de sobrevivência e coleta para a placa **Xilinx Spartan-3A/3AN Starter Kit**, utilizando os **5 botões físicos (*push-buttons*)** da placa como entrada e um **monitor VGA (640×480 @ 60 Hz, 12 bits de cor)** como saída de vídeo.

O design combina movimentação livre em 8 direções (inspirada em fases de desvio de *Undertale*) com perseguição e desvio de obstáculos (inspirado em *Asteroids*). A arquitetura é totalmente síncrona em **50 MHz**, com divisor de clock para geração do *pixel clock* de **25 MHz** e pulso de atualização de física (`frame_tick`) a **60 Hz**.

### Regras e Mecânicas Implementadas

- **Movimentação (8 direções):** o jogador (`16 × 16` pixels) move-se a `4` pixels/frame na área jogável (`640 × 448` pixels, abaixo da faixa do HUD de `32` pixels). Teclas opostas simultâneas no mesmo eixo se anulam.
- **Moedas e Placar:** até `4` moedas simultâneas (`8 × 8` pixels) nascem a cada `120` frames (`2 s`), com espaçamento mínimo (`COIN_MIN_DIST = 40` px) e sem nascer sobre o jogador. Cada moeda coletada soma `1` ponto no placar BCD de 4 dígitos (`0000` a `9999`), exibido em 7 segmentos no canto superior esquerdo.
- **Inimigos Perseguidores:** até `4` inimigos simultâneos (`14 × 14` pixels) nascem nas bordas a cada `180` frames (`3 s`), respeitando distância mínima de `150` pixels do jogador, e o perseguem a `2/3` da velocidade dele (`8` pixels a cada `3` frames). As colisões podem ser de:
  - *Inimigo × Inimigo:* ambos são destruídos.
  - *Inimigo × Moeda:* ambos são destruídos (sem pontuar).
  - *Inimigo × Jogador:* o inimigo é destruído e um pulso `player_hit` é enviado à FSM.
- **Vidas, Invencibilidade e Condições de Fim de Jogo:** o jogador começa com `VIDAS_INICIAIS = 5` vidas. Ao sofrer dano, perde `1` vida e ganha `120` frames (`2 s`) de invencibilidade. Ao zerar as vidas, entra em `ST_GAME_OVER`; ao atingir `SCORE_VITORIA = 100` pontos, entra em `ST_WIN`.
- **Constantes Globais:** todas as constantes foram definidas no arquivo `game_package.vhd`, de forma a facilitar a mudança de características do jogo (velocidades, tamanhos, quantidade de vidas e de pontos para vitória), conforme detalhado na [Seção 1.4](#14-pacote-central-srcgame_packagevhd).
- **Gráficos em 12 bits, HUD e Telas da FSM:** os elementos são desenhados por *sprites* bitmap com transparência (nave espacial `16 × 16`, moeda arredondada `8 × 8` e asteroide irregular `14 × 14`) sobre fundo azul-escuro espacial (`x"002"`). A faixa superior exibe o placar de 7 segmentos à esquerda e até `5` corações de vida à direita (`10 × 10` escalados em 2×). Durante a invencibilidade (`PLAYER_INVENCIVEL`), a nave pisca a ~`7,5 Hz`; em `PLAYER_MORTO`, recebe cor de destaque laranja-vermelho (`x"F51"`). Fora da partida, o vídeo exibe as telas centralizadas `"START"`, `"GAME OVER"` (mantendo placar final) e `"WIN"` (mantendo placar final e vidas restantes).

---

## 1.2. Diagrama Completo de Funcionamento

O diagrama abaixo representa a arquitetura completa instanciada em [`src/top_level.vhd`](../src/top_level.vhd) (`entity main`), detalhando os blocos internos, sinais de controle e interfaces externas:

```mermaid
flowchart TB
    subgraph EXT_IN ["Entradas Fisicas (Placa FPGA)"]
        CLK["Clock (E12, 50 MHz)"]
        RST["Reset / Start (R13)"]
        BTN["decb[3:0]<br/>Dir(T16), Esq(U15), Cima(T14), Baixo(T15)"]
    end

    subgraph TOP ["main (src/top_level.vhd)"]
        DIV["clock_div<br/>(clock_div.vhd)<br/>50 MHz -> tick_rate 25 MHz"]
        VGA["vga_sync<br/>(vga_sync.vhd)<br/>640x480 @ 60 Hz"]
        DEB["debouncer<br/>(debouncer.vhd)<br/>4 canais, 20 ms"]

        FSM["modulo_fsm<br/>(modulo_fsm.vhd)<br/>Estados, Vidas e Invencibilidade"]
        GATE(("AND<br/>game_tick"))

        MOV["modulo_movimento<br/>(modulo_movimento.vhd)<br/>Posicao 8 direcoes + Limites/HUD"]
        MOED["modulo_moedas<br/>(modulo_moedas.vhd)<br/>LFSR 20b + Spawn + Coleta + Placar BCD"]
        INIM["modulo_inimigos<br/>(modulo_inimigos.vhd)<br/>LFSR 23b + Perseguicao 2/3 + Colisoes"]

        PLAC["modulo_placar<br/>(modulo_placar.vhd)<br/>Decodificador 7-seg (4 digitos)"]
        GRAF["gerador_grafico<br/>(gerador_grafico.vhd)<br/>Sprites 12b + HUD Vidas + Piscada + Telas FSM"]

        DIV -->|"tick_rate (25 MHz)"| VGA
        VGA -->|"frame_tick (60 Hz)"| FSM
        VGA -->|"frame_tick (60 Hz)"| GRAF
        VGA -->|"frame_tick (60 Hz)"| GATE
        FSM -->|"jogo_ativo"| GATE

        GATE -->|"game_tick"| MOV
        GATE -->|"game_tick"| MOED
        GATE -->|"game_tick"| INIM

        DEB -->|"decb_limpo[3:0]"| MOV

        MOV -->|"player_x, player_y (10b)"| MOED
        MOV -->|"player_x, player_y (10b)"| INIM
        MOV -->|"player_x, player_y (10b)"| GRAF

        MOED -->|"coins_active, coins_x, coins_y"| INIM
        MOED -->|"coins_active, coins_x, coins_y"| GRAF
        MOED -->|"score_bcd (16b)"| FSM
        MOED -->|"score_bcd (16b)"| PLAC

        INIM -->|"coins_kill[3:0]"| MOED
        INIM -->|"player_hit (1 ciclo)"| FSM
        INIM -->|"enemies_active, enemies_x, enemies_y"| GRAF

        FSM -->|"estado_atual, lives, player_state"| GRAF

        VGA -->|"pixel_x, pixel_y"| PLAC
        VGA -->|"pixel_x, pixel_y, video_on"| GRAF
        PLAC -->|"score_on"| GRAF
    end

    subgraph EXT_OUT ["Saida Fisica (Monitor VGA)"]
        MON["Monitor VGA 640x480 @ 60 Hz<br/>h_sync, v_sync, VGA_R/G/B[3:0]"]
    end

    CLK -.-> TOP
    RST -.-> TOP
    BTN --> DEB
    VGA -->|"h_sync (C11), v_sync (B11)"| MON
    GRAF -->|"rgb[11:0] -> VGA_R/G/B[3:0]"| MON
```

---

## 1.3. Interfaces de Entrada/Saída e Pinagem (`pinagem.ucf`)

Todas as conexões físicas com a placa estão definidas em [`pinagem.ucf`](../pinagem.ucf) no padrão `LVCMOS33`:

| Sinal no `main` | Direção | Pino(s) da Placa | Restrições / Características | Função |
| :--- | :---: | :--- | :--- | :--- |
| `Clock` | `in` | `E12` | `LVCMOS33`, `PERIOD = 20.0ns HIGH 50%` | Clock principal de 50 MHz |
| `Reset` | `in` | `R13` | `LVCMOS33`, `PULLDOWN` | Botão central do Rotary Encoder (Reset global e Start/Restart da FSM) |
| `decb(3)` | `in` | `T16` | `LVCMOS33`, `PULLDOWN` | Botão direcional Direita |
| `decb(2)` | `in` | `U15` | `LVCMOS33`, `PULLDOWN` | Botão direcional Esquerda |
| `decb(1)` | `in` | `T14` | `LVCMOS33`, `PULLDOWN` | Botão direcional Cima |
| `decb(0)` | `in` | `T15` | `LVCMOS33`, `PULLDOWN` | Botão direcional Baixo |
| `h_sync` | `out` | `C11` | `LVCMOS33`, `DRIVE=8`, `SLEW=FAST` | Sincronismo horizontal VGA (ativo em `'0'`) |
| `v_sync` | `out` | `B11` | `LVCMOS33`, `DRIVE=8`, `SLEW=FAST` | Sincronismo vertical VGA (ativo em `'0'`) |
| `VGA_R(3:0)` | `out` | `C8, B8, B3, A3` | `LVCMOS33`, `DRIVE=8`, `SLEW=FAST` | Canal vermelho VGA (4 bits) |
| `VGA_G(3:0)` | `out` | `D6, C6, D5, C5` | `LVCMOS33`, `DRIVE=8`, `SLEW=FAST` | Canal verde VGA (4 bits) |
| `VGA_B(3:0)` | `out` | `C9, B9, D7, C7` | `LVCMOS33`, `DRIVE=8`, `SLEW=FAST` | Canal azul VGA (4 bits) |

### Interface de Entrada (Botões)
- Os 4 botões direcionais (`decb`) passam pelo `debouncer` (`20 ms` = `1.000.000` ciclos a 50 MHz) com sincronizador de 2 flip-flops para eliminar metaestabilidade e repique mecânico.
- O botão `Reset` (`R13`), por ser mecanicamente mais firme na placa, foi adotado como único botão de início/reinício de partida, evitando trocas acidentais de estado ao esbarrar nos direcionais.

### Interface de Saída (Padrão VGA 640×480 @ 60 Hz)
- **Pixel Clock:** `25 MHz` (pulso `tick_rate` gerado a cada 2 ciclos de 50 MHz pelo `clock_div`).
- **Varredura horizontal:** `800` ciclos de 25 MHz por linha (`0..639` área visível; `h_sync = '0'` entre `656` e `751`).
- **Varredura vertical:** `525` linhas por quadro (`0..479` área visível; `v_sync = '0'` entre `490` e `491`).
- **Cor (12 bits nativos):** o `gerador_grafico` produz diretamente `rgb(11 downto 0)` (4 bits por canal, paleta customizada de 12 cores dentro das 4.096 possíveis no DAC da placa), ligado sem conversão em `VGA_R <= rgb(11 downto 8)`, `VGA_G <= rgb(7 downto 4)` e `VGA_B <= rgb(3 downto 0)`. Fora da área visível (`video_on = '0'`), a saída é forçada em `x"000"` (blanking obrigatório).

---

## 1.4. Pacote Central (`src/game_package.vhd`)

O arquivo [`src/game_package.vhd`](../src/game_package.vhd) centraliza os parâmetros e tipos compartilhados entre os módulos, permitindo ajustar balanceamento (velocidades, intervalos, vidas e meta de pontuação) em um único ponto:

| Constante / Tipo | Valor / Definição | Finalidade |
| :--- | :--- | :--- |
| `PLAYER_SIZE` | `16` px | Dimensão (lado) da caixa do jogador |
| `VELOCIDADE` | `4` px/frame | Deslocamento do jogador por `frame_tick` |
| `NUM_INIMIGOS` / `NUM_ITEMS` | `4` / `4` | Máximo de inimigos e moedas simultâneos |
| `COIN_SIZE` / `COIN_MIN_DIST` | `8` px / `40` px | Tamanho da moeda e distância mínima entre moedas |
| `COIN_SPAWN_FRAMES` | `120` frames (`2 s`) | Intervalo entre nascimentos de moedas |
| `HUD_HEIGHT` | `32` px | Faixa superior reservada ao placar/HUD |
| `SCORE_DIGITS` | `4` | Dígitos BCD do placar (`0000` a `9999`) |
| `ENEMY_SIZE` / `ENEMY_SPAWN_FRAMES` | `14` px / `180` frames (`3 s`) | Tamanho e intervalo de nascimento dos inimigos |
| `ENEMY_MIN_DIST_PLAYER` | `150` px | Distância mínima do jogador ao nascer |
| `ENEMY_VEL_NUM` / `ENEMY_VEL_DEN` | `2` / `3` | Fração de velocidade do inimigo (`2/3` da do jogador) |
| `VIDAS_INICIAIS` | `5` | Vidas iniciais (ajustável) |
| `INVINCIBLE_FRAMES` | `120` frames (`2 s`) | Tempo de invencibilidade após levar dano |
| `SCORE_VITORIA` | `100` | Pontuação necessária para vencer (ajustável) |
| `array_coord_itens`, `array_coord_inim` | `array (0 to 3) of slv(9:0)` | Vetores de coordenadas X/Y de moedas e inimigos |
| `estado_jogo` | `(ST_INICIO, ST_JOGANDO, ST_GAME_OVER, ST_WIN)` | Tipo enumerado dos estados globais da FSM |
| `PLAYER_NORMAL`, `PLAYER_INVENCIVEL`, `PLAYER_MORTO` | `"00"`, `"01"`, `"10"` | Codificação de 2 bits de `player_state` |

---

## 1.5. Comunicação e Funcionamento dos Módulos Internos

### 1.5.1. `main` ([`src/top_level.vhd`](../src/top_level.vhd))
Módulo estrutural topo da hierarquia. Interliga os 9 submódulos, conecta `estado_atual`, `lives`, `player_state` e `frame_tick` da FSM/VGA ao `gerador_grafico`, repassa `rgb(11 downto 0)` diretamente aos canais `VGA_R/G/B(3 downto 0)` e gera `game_tick <= frame_tick and jogo_ativo`, garantindo que a física avance apenas durante `ST_JOGANDO` sem interromper a varredura VGA.

### 1.5.2. `clock_div` ([`src/clock_div.vhd`](../src/clock_div.vhd)) e `vga_sync` ([`src/vga_sync.vhd`](../src/vga_sync.vhd))
- **`clock_div`:** inverte `clk_25mhz_reg` a cada borda de subida de 50 MHz, gerando o pulso de habilitação `tick_rate` a 25 MHz (mantendo todo o projeto no domínio único de clock de 50 MHz).
- **`vga_sync`:** mantém os contadores `h_count` (`0..799`) e `v_count` (`0..524`), registra `h_sync_reg` e `v_sync_reg` (evitando glitches nos pinos VGA), gera `video_on` combinacionalmente e emite `frame_tick` por 1 ciclo de 50 MHz no último pixel de cada quadro (`h_count = 799`, `v_count = 524`, `tick_rate = '1'`).

### 1.5.3. `debouncer` ([`src/debouncer.vhd`](../src/debouncer.vhd))
Genérico para `N` canais (`N = 4` no top-level). Sincroniza cada entrada com 2 flip-flops (`sync0`, `sync1`) e exige `LIMITE = (CLK_FREQ_HZ / 1000) * DEBOUNCE_MS` ciclos estáveis (`1.000.000` ciclos para 20 ms a 50 MHz) antes de atualizar `decb_limpo`.

### 1.5.4. `modulo_fsm` ([`src/modulo_fsm.vhd`](../src/modulo_fsm.vhd))
Controla os estados do jogo (`estado_atual`), libera ou congela a física (`jogo_ativo`), contabiliza `lives` (`3 bits`) a partir do pulso `player_hit`, gerencia o temporizador de invencibilidade (`INV_FRAMES` decrementado em `frame_tick`) e expõe `player_state` (`2 bits`). Detalhada completamente na [Seção 2](02-maquinas-de-estado.md).

### 1.5.5. `modulo_movimento` ([`src/modulo_movimento.vhd`](../src/modulo_movimento.vhd))
Dividido em processo sequencial (`proc_memoria`, atualizado em `game_tick`) e lógica combinacional (`proc_fisica`):
- Inicia o jogador centralizado em `(312, 232)`.
- Avalia independentemente os eixos X (`decb_limpo(3)` Direita / `decb_limpo(2)` Esquerda) e Y (`decb_limpo(1)` Cima / `decb_limpo(0)` Baixo), permitindo 8 direções e anulando pares opostos.
- Restringe a posição aos limites `X_MIN = 0`, `X_MAX = 623`, `Y_MIN = HUD_HEIGHT (32)` e `Y_MAX = 463`, impedindo invasão do placar.

### 1.5.6. `modulo_moedas` ([`src/modulo_moedas.vhd`](../src/modulo_moedas.vhd))
Estruturado em três processos independentes:
1. **`proc_lfsr`:** LFSR de 20 bits (`x²⁰ + x¹⁷ + 1`, semente `x"ACE11"`) rodando continuamente a 50 MHz.
2. **`proc_geracao_moedas`:** em cada `game_tick`, remove moedas destruídas por inimigos (`coins_kill`), testa colisão AABB com o jogador (emitindo pulso `moeda_coletada` de 1 ciclo) e, havendo slot livre e `timer = SPAWN_FRAMES - 1`, sorteia uma posição válida abaixo do HUD respeitando `COIN_MIN_DIST` e afastamento do jogador. Fora do `game_tick`, aplica `coins_kill` imediatamente (pois o pulso chega registrado 1 ciclo após o tick).
3. **`proc_placar`:** contador BCD de `SCORE_DIGITS` dígitos que incrementa a cada pulso `moeda_coletada` e satura em `9999`.

### 1.5.7. `modulo_inimigos` ([`src/modulo_inimigos.vhd`](../src/modulo_inimigos.vhd))
Estruturado em quatro processos:
1. **`proc_lfsr`:** LFSR de 23 bits (`x²³ + x¹⁸ + 1`), independente do LFSR das moedas.
2. **`proc_passo_calc` e `proc_passo_reg`:** acumulador de velocidade fracionária (`ENEMY_VEL_NUM / ENEMY_VEL_DEN = 2/3`). Com `VELOCIDADE = 4`, produz a sequência de passos `2, 3, 3` pixels (`8` pixels a cada `3` frames) usando subtrações sucessivas em laço fixo, sem divisor em hardware.
3. **`proc_inimigos`:** a cada `game_tick`, aproxima cada inimigo ativo do centro do jogador nos dois eixos, testa colisões AABB na ordem (a) inimigo × inimigo, (b) inimigo × moeda (`coins_kill`), (c) inimigo sobrevivente × jogador (destruindo o inimigo e emitindo `player_hit` por 1 ciclo) e tenta gerar um novo inimigo numa das 4 bordas da área jogável longe do jogador, de outros inimigos e de moedas.

### 1.5.8. `modulo_placar` ([`src/modulo_placar.vhd`](../src/modulo_placar.vhd))
Módulo puramente combinacional que renderiza os 4 dígitos BCD no canto superior esquerdo (dentro de `HUD_HEIGHT = 32`), usando 4 decodificadores paralelos de 7 segmentos (`for ... generate`). Cada dígito ocupa `16 × 24` pixels com traço de `3` pixels e espaçamento (`PITCH`) de `20` pixels.

### 1.5.9. `gerador_grafico` ([`src/gerador_grafico.vhd`](../src/gerador_grafico.vhd))
Módulo misto (um processo sequencial `proc_blink` para o piscar da invencibilidade e seis blocos combinacionais de renderização e multiplexação) que gera a saída nativa **RGB de 12 bits (`rgb(11 downto 0)`)** com *blanking* obrigatório (`video_on = '0'` → `x"000"`):

- **ROMs de *Sprites* com transparência (`'1'` = pixel desenhado, `'0'` = transparente):**
  - `SPRITE_JOGADOR` (`16 × 16`): nave espacial com cabine vazada, asas e propulsores (`x"2EF"` ciano espacial).
  - `SPRITE_MOEDA` (`8 × 8`): moeda arredondada com detalhe interno vazado (`x"FD0"` amarelo-ouro).
  - `SPRITE_INIMIGO` (`14 × 14`): asteroide com contorno irregular e crateras transparentes (`x"E22"` vermelho intenso).
  - Como os bits `'0'` dos bitmaps mantêm o sinal `*_on` em `'0'`, elementos em camadas inferiores aparecem através das regiões transparentes de camadas superiores.
- **HUD de Vidas (`proc_lives`):** desenha até `VIDAS_INICIAIS` (`5`) corações em vermelho-rubi (`x"F14"`) no canto superior direito (`X = 512..627`, `Y = 5..24`, `HEART_PITCH = 24`). O bitmap base `SPRITE_CORACAO` (`10 × 10`) é escalado para `20 × 20` pixels por deslocamento de 1 bit (`rel_x(4 downto 1)` e `rel_y(4 downto 1)`), sem multiplicador ou divisor.
- **Feedback de Invencibilidade e Dano (`proc_blink` e `proc_player`):** durante `PLAYER_INVENCIVEL`, `blink_cnt` (3 bits) incrementa a cada `frame_tick`, e `blink_cnt(2)` oculta a nave em ciclos de 4 quadros visível / 4 quadros oculto (~`7,5 Hz` a 60 Hz). Em `PLAYER_MORTO`, o sprite da nave é pintado em laranja-vermelho (`COR_JOGADOR_DANO = x"F51"`).
- **Telas da FSM (`proc_text` + `FONT_ROM`):** fonte bitmap `5 × 7` de 13 glifos (`espaço, A, E, G, I, M, N, O, R, S, T, V, W`) escalada em `8 × 8` pixels por bit (caractere `40 × 56` px em célula de `64` px via fatiamento `rel_x(9:6)` e `rel_x(5:3)`):
  - `ST_INICIO`: exibe `"START"` centralizado em `X0 = 172, Y0 = 228` (`x"3EF"` ciano vibrante), ocultando HUD e sprites.
  - `ST_GAME_OVER`: exibe `"GAME OVER"` em `X0 = 44, Y0 = 228` (`x"F22"` vermelho vivo), mantendo placar final e linha do HUD visíveis.
  - `ST_WIN`: exibe `"WIN"` em `X0 = 236, Y0 = 228` (`x"3F5"` verde-esmeralda), mantendo placar final, corações de vidas restantes e linha do HUD visíveis.

#### Prioridade de Camadas em `ST_JOGANDO` e Paleta de 12 Bits

| Prioridade | Elemento | Constante / Cor 12 bits (`rgb`) |
| :---: | :--- | :--- |
| 0 | Blanking (`video_on = '0'`) | `COR_PRETO` (`x"000"`) |
| 1 | Placar (`score_on`) | `COR_PLACAR` (`x"FFF"` — branco) |
| 2 | HUD de vidas (`life_on`) | `COR_VIDA` (`x"F14"` — vermelho-rubi) |
| 3 | Inimigos (`enemy_on`) | `COR_INIMIGO` (`x"E22"` — vermelho intenso) |
| 4 | Jogador (`player_on`) | `COR_JOGADOR` (`x"2EF"` — ciano) ou `COR_JOGADOR_DANO` (`x"F51"` — laranja-vermelho) |
| 5 | Moedas (`coin_on`) | `COR_MOEDA` (`x"FD0"` — amarelo-ouro) |
| 6 | Linha separadora do HUD (`hud_on`, `y = 30..31`) | `COR_HUD_LINHA` (`x"26F"` — azul brilhante) |
| 7 | Fundo | `COR_FUNDO` (`x"002"` — azul-escuro espacial) |

*(Cores das mensagens de tela: `COR_TITULO_INICIO = x"3EF"`, `COR_TEXTO_GO = x"F22"` e `COR_TEXTO_WIN = x"3F5"`.)*

---

> [← Voltar ao Índice](README.md) | [Próximo: Máquinas de Estado →](02-maquinas-de-estado.md)
