# Sobreviventes — Jogo 2D Interativo em FPGA (VHDL)

Este repositório contém a implementação em **VHDL-93** de um jogo digital 2D interativo de sobrevivência e coleta para a placa **Xilinx Spartan-3A/3AN Starter Kit** (XC3S700A/AN), utilizando saída **VGA 640×480 @ 60 Hz em 12 bits de cor (4 bits por canal)** e os 5 *push-buttons* da placa.

O jogo combina movimentação livre em 8 direções (inspirada em *Undertale*) com perseguição e desvio de obstáculos (inspirado em *Asteroids*). A documentação completa do relatório final encontra-se em [`docs/README.md`](docs/README.md).

## Equipe
- **Arthur Neves:** VGA e Clock
- **Paola Perim:** Gráficos e Entrada
- **Rodrigo Namora:** FSM e Física

## Estrutura do Projeto
- `src/`: Arquivos-fonte VHDL-93 sintetizáveis:
  - `game_package.vhd`: Constantes globais, tipos de coordenadas, `estado_jogo` e `player_state`
  - `top_level.vhd`: Módulo principal estrutural (`entity main`)
  - `clock_div.vhd` e `vga_sync.vhd`: Divisor de clock (50 MHz → pulso 25 MHz) e sincronizador VGA (640×480 @ 60 Hz)
  - `debouncer.vhd`: Filtro anti-repique genérico (`N` canais, 20 ms)
  - `modulo_fsm.vhd`: Máquina de estados principal (`ST_INICIO`, `ST_JOGANDO`, `ST_GAME_OVER`, `ST_WIN`), vidas e invencibilidade
  - `modulo_movimento.vhd`: Movimentação do jogador em 8 direções abaixo do HUD
  - `modulo_moedas.vhd`: Geração pseudoaleatória (LFSR), coleta e placar BCD de 4 dígitos
  - `modulo_inimigos.vhd`: Perseguição fracionária (2/3 da velocidade) e colisões
  - `modulo_placar.vhd`: Decodificador combinacional de 7 segmentos para o placar no HUD
  - `gerador_grafico.vhd`: Renderização VGA em 12 bits com sprites em ROM, HUD de vidas (corações), piscar de invencibilidade (`blink_cnt`), cor de dano e telas da FSM
- `tests/`: 12 testbenches automatizados (unitários e de integração, incluindo `top_level_tb.vhd`) validados no GHDL
- `docs/`: Relatório final do projeto (arquitetura, FSMs, testes e evolução em bancada)
- `pinagem.ucf`: Mapeamento físico dos 20 pinos (clock 50 MHz com restrição `PERIOD = 20.0ns`, botões e VGA 12 bits)

## Ferramentas Recomendadas e Validação
- **Simulador:** GHDL (`--std=93 -C --assert-level=error`)
- **Visualizador de Formas de Onda:** GTKWave
- **Síntese / Gravação:** Xilinx ISE 14.7 (Spartan-3A/3AN)
