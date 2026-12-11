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

> **[PENDENTE — Seção 2 da Checklist]:** atualizar esta seção com a descrição final dos *sprites* (nave/personagem, moedas e inimigos), exibição gráfica das vidas (corações no HUD), efeito visual de piscada durante a invencibilidade e layout das telas de Início, Game Over e Vitória assim que forem integrados ao `gerador_grafico.vhd`.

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
        GRAF["gerador_grafico<br/>(gerador_grafico.vhd)<br/>Prioridade de camadas + Blanking"]
        DAC["Extensao RGB<br/>3 bits -> 12 bits"]

        DIV -->|"tick_rate (25 MHz)"| VGA
        VGA -->|"frame_tick (60 Hz)"| FSM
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

        FSM -.->|"estado_atual, lives, player_state<br/>[integracao grafica pendente]"| GRAF

        VGA -->|"pixel_x, pixel_y"| PLAC
        VGA -->|"pixel_x, pixel_y, video_on"| GRAF
        PLAC -->|"score_on"| GRAF
        GRAF -->|"rgb[2:0]"| DAC
    end

    subgraph EXT_OUT ["Saida Fisica (Monitor VGA)"]
        MON["Monitor VGA 640x480 @ 60 Hz<br/>h_sync, v_sync, VGA_R/G/B[3:0]"]
    end

    CLK -.-> TOP
    RST -.-> TOP
    BTN --> DEB
    VGA -->|"h_sync (C11), v_sync (B11)"| MON
    DAC -->|"VGA_R/G/B[3:0]"| MON
```

> **[PENDENTE — Diagrama RTL Final]:** após a integração dos módulos da Seção 2 da checklist e síntese final no Xilinx ISE, exportar e anexar aqui o *RTL Schematic* atualizado em `docs/img/rtl_final.png` (para referência do marco parcial, o esquemático anterior está salvo em [`relatorio parcial/imagens/rtlschematic.png`](../relatorio%20parcial/imagens/rtlschematic.png)).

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
- **Cor (12 bits):** o `gerador_grafico` gera `rgb(2 downto 0)` (8 cores) e o `top_level.vhd` replica cada bit nos 4 pinos do respectivo canal (`VGA_R <= (others => rgb(2))`, etc.), entregando brilho máximo no DAC de 12 bits da placa e forçando preto (`"000"`) fora da área visível (`video_on = '0'`).

> **[PENDENTE — Seção 2 da Checklist]:** caso o `gerador_grafico` passe a usar mais de 8 cores (RGB completo de 12 bits para sprites/telas), atualizar o parágrafo acima e a conexão de `rgb` no diagrama.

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
Módulo estrutural topo da hierarquia. Interliga os 9 submódulos e gera o sinal de controle `game_tick <= frame_tick and jogo_ativo`, garantindo que a física (`modulo_movimento`, `modulo_moedas` e `modulo_inimigos`) avance apenas durante `ST_JOGANDO` sem interromper a varredura VGA.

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
Módulo combinacional que verifica a pertinência do pixel `(pixel_x, pixel_y)` a cada elemento e aplica multiplexação de cores por prioridade com *blanking* obrigatório (`video_on = '0'` → `"000"`):

| Prioridade | Elemento | Cor atual (`rgb`) |
| :---: | :--- | :--- |
| 1 | Placar (`score_on`) | Branco (`"111"`) |
| 2 | Inimigos (`enemy_on`) | Vermelho (`"100"`) |
| 3 | Jogador (`player_on`) | Ciano (`"011"`) |
| 4 | Moedas (`coin_on`) | Amarelo (`"110"`) |
| 5 | Linha separadora do HUD (`hud_on`, `y = 30..31`) | Azul (`"001"`) |
| 6 | Fundo | Preto (`"000"`) |

> **[PENDENTE — Seção 2 da Checklist]:** completar esta subseção após a implementação da Paola no `gerador_grafico.vhd`:
> - ROM/bitmaps de *sprites* para jogador, moedas e inimigos;
> - Exibição das vidas restantes (`lives`) no HUD (canto superior direito);
> - Efeito visual de invencibilidade/dano a partir de `player_state`;
> - Renderização das telas de `ST_INICIO`, `ST_GAME_OVER` e `ST_WIN` a partir de `estado_atual`.

---

> [← Voltar ao Índice](README.md) | [Próximo: Máquinas de Estado →](02-maquinas-de-estado.md)
