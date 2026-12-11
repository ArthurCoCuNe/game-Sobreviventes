# Sobreviventes em FPGA (VHDL — Spartan-3AN)

**Trabalho de Sistemas Digitais — Relatório Final (Entregável 3)**

**Equipe:**
- **Arthur Neves** — VGA e Clock
- **Paola Perim** — Gráficos e Entrada
- **Rodrigo Namora** — FSM e Física

---

## Descrição do Projeto

Implementação em hardware (**VHDL**) de um jogo 2D interativo de sobrevivência e coleta para a placa **Xilinx Spartan-3A/3AN Starter Kit**, utilizando os **5 botões físicos (*push-buttons*)** da placa como entrada e um **monitor VGA 640×480 @ 60 Hz (12 bits de cor)** como saída de vídeo.

Inspirado nas mecânicas de esquiva de *Undertale* e no desvio de obstáculos de *Asteroids*, o jogador controla uma nave em 8 direções abaixo da barra do placar (`HUD_HEIGHT = 32` px), coletando moedas que surgem periodicamente enquanto foge de inimigos perseguidores que nascem nas bordas da tela.

### Controles na Placa

| Botão / Pino | Sinal | Função |
| :--- | :---: | :--- |
| **Rotary Center** (`R13`) | `Reset` | Inicia a partida (`ST_INICIO → ST_JOGANDO`) e reinicia (`ST_JOGANDO` / `ST_GAME_OVER` / `ST_WIN → ST_INICIO`) |
| **Direita** (`T16`) | `decb(3)` | Move o jogador para a direita |
| **Esquerda** (`U15`) | `decb(2)` | Move o jogador para a esquerda |
| **Cima** (`T14`) | `decb(1)` | Move o jogador para cima (limitado abaixo do HUD) |
| **Baixo** (`T15`) | `decb(0)` | Move o jogador para baixo |

*(Combinações de dois botões ortogonais permitem movimento diagonal em 8 direções; botões opostos simultâneos se anulam.)*

> **[PENDENTE — Seção 2 / Foto Final]:** inserir aqui uma foto da tela do monitor VGA com o jogo completo rodando na Spartan-3AN (`img/demo_placa.jpg`).

---

## Índice do Relatório Final

1. [**Arquitetura, Diagrama Completo e Módulos**](01-arquitetura-e-modulos.md) — descrição do projeto, diagrama completo de funcionamento, pinagem (`.ucf`), parâmetros globais (`game_package.vhd`) e comunicação entre os 9 módulos internos.
2. [**Máquinas de Estado (FSMs)**](02-maquinas-de-estado.md) — diagramas de estados, prioridades e funcionamento da `modulo_fsm`, sistema de vidas e invencibilidade (`player_state`), além dos controles sequenciais auxiliares.
3. [**Testes e Simulações**](03-testes-e-simulacoes.md) — detalhamento dos 12 testbenches unitários e de integração (incluindo `top_level_tb`) validados no GHDL e GTKWave.
4. [**Experimentos em Sala e Evolução do Projeto**](04-experimentos-e-evolucao.md) — evolução do Marco 1 até a versão final, expansão VGA para 12 bits, otimizações de síntese no Xilinx ISE, resultados em bancada e tabela de ocupação.

---

## Visão Geral da Arquitetura

```mermaid
flowchart LR
    BTN["Botoes (decb + Reset)"] --> DEB["debouncer<br/>20 ms"]
    CLK["Clock 50 MHz"] --> DIV["clock_div<br/>25 MHz"]
    DIV --> VGA["vga_sync<br/>640x480 @ 60 Hz"]

    VGA -->|"frame_tick"| FSM["modulo_fsm<br/>Estados + Vidas + Invencibilidade"]
    FSM -->|"jogo_ativo"| TICK(("game_tick"))
    VGA -->|"frame_tick"| TICK

    DEB -->|"decb_limpo"| MOV["modulo_movimento<br/>8 direcoes + HUD"]
    TICK --> MOV
    TICK --> MOED["modulo_moedas<br/>Spawn + Coleta + BCD"]
    TICK --> INIM["modulo_inimigos<br/>Perseguicao + Colisoes"]

    MOV -->|"player_x, player_y"| MOED
    MOV -->|"player_x, player_y"| INIM
    MOED <-->|"coins / coins_kill"| INIM
    MOED -->|"score_bcd"| FSM
    INIM -->|"player_hit"| FSM

    MOED -->|"score_bcd"| PLAC["modulo_placar<br/>7 segmentos"]
    MOV --> GRAF["gerador_grafico<br/>Sprites ROM + HUD + Telas 12b"]
    MOED --> GRAF
    INIM --> GRAF
    PLAC -->|"score_on"| GRAF
    FSM -->|"estado_atual, lives,<br/>player_state"| GRAF
    VGA -->|"pixel_x, pixel_y,<br/>video_on, frame_tick"| GRAF

    GRAF -->|"VGA_R/G/B (12b)"| MON["Monitor VGA"]
    VGA -->|"h_sync, v_sync"| MON
```

---

## Estrutura dos Arquivos do Projeto

```text
.
├── docs/                               # Relatorio Final (Entregavel 3)
│   ├── 01-arquitetura-e-modulos.md
│   ├── 02-maquinas-de-estado.md
│   ├── 03-testes-e-simulacoes.md
│   ├── 04-experimentos-e-evolucao.md
│   └── README.md
│
├── relatorio parcial/                  # Relatorio Parcial (Entregavel 2)
│
├── src/
│   ├── clock_div.vhd                   # Divisor de clock 50 MHz -> pulso de 25 MHz
│   ├── debouncer.vhd                   # Filtro anti-repique (20 ms) para os 4 botoes direcionais
│   ├── game_package.vhd                # Constantes globais, arrays, estado_jogo e player_state
│   ├── gerador_grafico.vhd             # Sprites em ROM, HUD de vidas, piscar, telas FSM e RGB 12b
│   ├── modulo_fsm.vhd                  # FSM principal (4 estados), vidas e invencibilidade
│   ├── modulo_inimigos.vhd             # LFSR 23-bit, perseguicao 2/3 e colisoes
│   ├── modulo_moedas.vhd               # LFSR 20-bit, spawn de moedas, coleta e placar BCD
│   ├── modulo_movimento.vhd            # Movimento em 8 direcoes e colisao com bordas/HUD
│   ├── modulo_placar.vhd               # Renderizador combinacional de placar 7 segmentos
│   ├── top_level.vhd                   # Modulo principal estrutural (entity main)
│   └── vga_sync.vhd                    # Sincronizador VGA 640x480 @ 60 Hz + frame_tick
│
├── tests/
│   ├── clock_div_tb.vhd                # Testbench do divisor de clock
│   ├── debounce_tb.vhd                 # Testbench do debouncer
│   ├── fsm_pausa_reset_fisica_tb.vhd   # Testbench integrado de pausa (game_tick) e reset
│   ├── fsm_vidas_invencibilidade_tb.vhd# Testbench de vidas, invencibilidade e player_state
│   ├── gerador_grafico_tb.vhd          # Testbench de sprites, HUD de vidas, piscar, telas e RGB 12b
│   ├── modulo_fsm_tb.vhd               # Testbench de transicoes e prioridades da FSM
│   ├── modulo_inimigos_tb.vhd          # Testbench de inimigos, velocidade 2/3 e player_hit
│   ├── modulo_moedas_tb.vhd            # Testbench de moedas, coins_kill e placar BCD
│   ├── modulo_movimento_tb.vhd         # Testbench de movimento e limite do HUD
│   ├── modulo_placar_tb.vhd            # Testbench do placar com visualizacao ASCII
│   ├── top_level_tb.vhd                # Testbench de integracao completa da entidade main (top_level)
│   └── vga_sync_tb.vhd                 # Testbench isolado do sincronizador VGA (2 quadros)
│
├── main.bit                            # Bitstream sintetizado no Xilinx ISE 14.7 (Marco 1)
├── pinagem.ucf                         # Pinagem e restricao de clock 50 MHz (Spartan-3A/3AN)
└── proposta_de_projeto.tex             # Entregavel 1 — Proposta inicial em LaTeX
```

---

## Como Simular e Sintetizar

### Simulação (GHDL + GTKWave)
1. Compile todos os módulos de `src/` começando por [`src/game_package.vhd`](../src/game_package.vhd):
   ```bash
   ghdl -a --std=93 -C src/game_package.vhd src/clock_div.vhd src/vga_sync.vhd \
       src/debouncer.vhd src/modulo_fsm.vhd src/modulo_movimento.vhd \
       src/modulo_moedas.vhd src/modulo_inimigos.vhd src/modulo_placar.vhd \
       src/gerador_grafico.vhd src/top_level.vhd
   ```
2. Compile, elabore e execute qualquer testbench em `tests/` (ex.: `modulo_fsm_tb`):
   ```bash
   ghdl -a --std=93 -C tests/modulo_fsm_tb.vhd
   ghdl -e --std=93 -C modulo_fsm_tb
   ghdl -r --std=93 -C modulo_fsm_tb --assert-level=error --wave=fsm.ghw
   gtkwave fsm.ghw
   ```

### Síntese no Xilinx ISE 14.7 (Spartan-3AN)
1. Adicione todos os arquivos `.vhd` da pasta `src/` ao projeto no ISE e defina `main` ([`src/top_level.vhd`](../src/top_level.vhd)) como *Top Module*.
2. Adicione [`pinagem.ucf`](../pinagem.ucf) como arquivo de restrições (pinagem física + `PERIOD = 20.0ns`).
3. Execute `Synthesize - XST`, `Implement Design` (`Translate`, `Map`, `Place & Route`) e `Generate Programming File` para gerar o bitstream `.bit` e gravar via iMPACT.
