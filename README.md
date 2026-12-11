# Sobreviventes em FPGA — Jogo 2D Interativo em VHDL

Repositório do projeto de Sistemas Digitais: jogo digital 2D interativo implementado em **VHDL** para a placa **Xilinx Spartan-3A/3AN Starter Kit**, com saída de vídeo **VGA 640×480 @ 60 Hz (12 bits de cor)** e controle pelos **5 botões físicos** da placa.

Inspirado nas mecânicas de esquiva de *Undertale* e no desvio de obstáculos de *Asteroids*, o jogador controla uma nave em 8 direções abaixo do HUD, coletando moedas para pontuar no placar BCD de 7 segmentos enquanto foge de inimigos perseguidores.

## Equipe
- **Arthur Neves:** VGA e Clock
- **Paola Perim:** Gráficos e Entradas
- **Rodrigo Namora:** FSM e Física

## Controles na Placa (`pinagem.ucf`)

| Botão / Pino | Sinal | Função |
| :--- | :---: | :--- |
| **Rotary Center** (`R13`) | `Reset` | Inicia (`ST_INICIO → ST_JOGANDO`) e reinicia (`ST_JOGANDO` / `ST_GAME_OVER` / `ST_WIN → ST_INICIO`) |
| **Direita** (`T16`) | `decb(3)` | Move o jogador para a direita |
| **Esquerda** (`U15`) | `decb(2)` | Move o jogador para a esquerda |
| **Cima** (`T14`) | `decb(1)` | Move o jogador para cima (limitado abaixo do HUD) |
| **Baixo** (`T15`) | `decb(0)` | Move o jogador para baixo |

## Estrutura do Projeto

- `src/`: Código-fonte VHDL sintetizável:
  - `top_level.vhd`: Módulo principal estrutural (`entity main`), interligando todos os blocos e o DAC VGA de 12 bits
  - `game_package.vhd`: Constantes globais, arrays de coordenadas, estados da FSM (`estado_jogo`) e estados do jogador
  - `clock_div.vhd` e `vga_sync.vhd`: Divisor de clock (50 MHz → pulso de 25 MHz) e sincronismo VGA 640×480 @ 60 Hz (`frame_tick`)
  - `debouncer.vhd`: Filtro anti-repique (20 ms) para os 4 botões direcionais (`decb`)
  - `modulo_fsm.vhd`: Máquina de estados principal (`ST_INICIO`, `ST_JOGANDO`, `ST_GAME_OVER`, `ST_WIN`), vidas e invencibilidade
  - `modulo_movimento.vhd`: Movimentação em 8 direções com limites de tela e proteção da faixa do HUD
  - `modulo_moedas.vhd`: Geração pseudoaleatória (LFSR 20 bits), anti-sobreposição, coleta, `coins_kill` e placar BCD
  - `modulo_inimigos.vhd`: Geração nas bordas (LFSR 23 bits), perseguição a 2/3 da velocidade do jogador e colisões (`coins_kill`, `player_hit`)
  - `modulo_placar.vhd`: Renderização combinacional do placar em 7 segmentos
  - `gerador_grafico.vhd`: Renderização em 12 bits com sprites (nave, moedas, inimigos), corações de vidas, feedback visual de dano/invencibilidade e telas da FSM (`START`, `GAME OVER`, `WIN`)
- `tests/`: Testbenches unitários e de integração validados no GHDL/GTKWave:
  - `clock_div_tb.vhd`, `vga_sync_tb.vhd`, `debounce_tb.vhd`
  - `modulo_movimento_tb.vhd`, `modulo_moedas_tb.vhd`, `modulo_placar_tb.vhd`, `modulo_inimigos_tb.vhd`
  - `modulo_fsm_tb.vhd`, `fsm_vidas_invencibilidade_tb.vhd`, `fsm_pausa_reset_fisica_tb.vhd`
  - `gerador_grafico_tb.vhd` e `top_level_tb.vhd`
- `pinagem.ucf`: Mapeamento de pinos da Spartan-3A/3AN e restrição de clock de 50 MHz (`PERIOD = 20.0ns`)
- `docs/`: Documentação completa do Relatório Final ([docs/README.md](docs/README.md))
- `relatorio parcial/`: Documentação da entrega parcial (Marco 1)
- `proposta_de_projeto.tex`: Proposta inicial do projeto em LaTeX
- `main.bit`: Bitstream gerado no Xilinx ISE 14.7

## Simulação e Validação

- **Simulador:** GHDL
- **Visualizador de Formas de Onda:** GTKWave
- **Síntese FPGA:** Xilinx ISE 14.7

### Como simular no GHDL
```bash
# 1. Compilar todos os módulos de src/ (começando pelo game_package)
ghdl -a --std=93c src/game_package.vhd src/clock_div.vhd src/vga_sync.vhd \
    src/debouncer.vhd src/modulo_fsm.vhd src/modulo_movimento.vhd \
    src/modulo_moedas.vhd src/modulo_inimigos.vhd src/modulo_placar.vhd \
    src/gerador_grafico.vhd src/top_level.vhd

# 2. Compilar, elaborar e executar qualquer testbench em tests/ (ex.: top_level_tb)
ghdl -a --std=93c tests/top_level_tb.vhd
ghdl -e --std=93c top_level_tb
ghdl -r --std=93c top_level_tb --assert-level=error --wave=top_level.ghw
```
