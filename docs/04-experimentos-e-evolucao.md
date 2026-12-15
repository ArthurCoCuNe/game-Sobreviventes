# 4. Experimentos em Sala e Evolução do Projeto

> [← Anterior: Testes e Simulações](03-testes-e-simulacoes.md) | [Voltar ao Índice](README.md)

Esta seção registra a evolução do projeto desde o marco parcial até a versão final, os problemas encontrados durante síntese e testes na placa **Xilinx Spartan-3AN (ISE 14.7)** e as decisões tomadas em laboratório.

---

## 4.1. Marco 1 — Validação do MVP em Placa (10/11 a 13/11)

Na primeira etapa prática em laboratório, compilamos e gravamos o bitstream inicial ([`main.bit`](../main.bit)) na placa **Spartan-3AN Starter Kit** via **Xilinx ISE 14.7**, validando os blocos fundamentais em hardware real:
- Geração do clock de 25 MHz (`clock_div`) a partir do oscilador de 50 MHz (`E12`) e sincronismo VGA 640×480 @ 60 Hz (`vga_sync`) sem distorções no monitor físico.
- Filtragem dos 4 botões direcionais (`T16`, `U15`, `T14`, `T15`) via `debouncer` (20 ms) e movimentação responsiva do bloco do jogador em 8 direções com travamento nas bordas.
- **Ajuste encontrado na síntese do Marco 1:** correção do aviso `Xst:1610` de largura de bits no sinal de reset durante a síntese inicial no ISE.

---

## 4.2. Evolução da Saída VGA para Paleta Nativa de 12 Bits

A geração de cores evoluiu em três etapas ao longo do projeto:
1. **Marco 1 (3 pinos VGA):** o `gerador_grafico` enviava apenas 1 bit por canal ligado ao bit mais significativo de cada canal (`C8`, `D6`, `C9`). No monitor físico, isso acionava metade da tensão do DAC resistivo de 4 bits da placa, reduzindo o brilho.
2. **Etapa intermediária (expansão 3 → 12 bits):** os pinos em [`pinagem.ucf`](../pinagem.ucf) foram expandidos para os 12 bits completos (`VGA_R/G/B(3 downto 0)`), replicando cada bit de `rgb(2 downto 0)` nos 4 pinos do respectivo canal (brilho máximo com 8 cores).
3. **Versão final (paleta nativa de 12 bits):** o [`src/gerador_grafico.vhd`](../src/gerador_grafico.vhd) passou a gerar diretamente `rgb(11 downto 0)` (paleta de 12 cores distintas para fundo espacial, nave, dano, moeda, asteroide, corações, HUD e telas de texto), conectado diretamente aos pinos do DAC em [`src/top_level.vhd`](../src/top_level.vhd):

```vhdl
VGA_R <= rgb(11 downto 8);
VGA_G <= rgb(7 downto 4);
VGA_B <= rgb(3 downto 0);
```

---

## 4.3. Otimizações e Ajustes de Síntese no Xilinx ISE

Durante a evolução dos módulos de moedas, placar e inimigos, aplicamos ajustes práticos para reduzir uso de hardware, evitar divisores não-sintetizáveis e eliminar avisos de síntese no ISE 14.7:

1. **Velocidade fracionária sem divisor (`modulo_inimigos.vhd`):** para que os inimigos andem a `2/3` da velocidade do jogador (`8` pixels a cada `3` frames), a divisão por `ENEMY_VEL_DEN = 3` foi implementada com subtrações sucessivas em laço fixo (`PASSO_MAX`), evitando inferência de divisor em hardware.
2. **Eliminação de warnings de síntese:**
   - Em `modulo_placar.vhd`, o laço com variáveis temporárias foi substituído por `for ... generate` (4 decodificadores paralelos de 7 segmentos), eliminando warnings `Xst:646`.
   - Em `modulo_inimigos.vhd`, o laço de colisão inimigo × inimigo foi ajustado para `0 to NUM_INIMIGOS-2`, evitando iteração vazia (`Xst:821`).
   - Em `modulo_moedas.vhd` e `modulo_inimigos.vhd`, os vetores de posição foram separados em `0..639` (X) e `0..479` (Y) para evitar bits superiores constantemente em `'0'`.
3. **Escalonamento gráfico sem multiplicador/divisor (`gerador_grafico.vhd`):** os corações de vida (`10 × 10` em escala 2× → `20 × 20` px) e a fonte `5 × 7` das telas da FSM (escala 8× em células de `64` px) usam apenas fatiamento de bits (`rel(4 downto 1)`, `rel_x(9 downto 6)`, `rel_x(5 downto 3)`), reduzindo o uso de LUTs na FPGA.
4. **Restrição de clock de 50 MHz (`pinagem.ucf`):** adicionada `NET "Clock" PERIOD = 20.0ns HIGH 50% ;` para validação de timing pelo *Place & Route*.

---

## 4.4. Evolução de Regras e Correções de Jogabilidade

- **Proteção da faixa do HUD (`modulo_movimento.vhd`):** inicialmente o jogador podia subir até `y = 0`, sobrepondo-se ao placar. O limite superior foi corrigido para `Y_MIN = HUD_HEIGHT (32)`, alinhando o jogador com moedas e inimigos.
- **Escolha do botão `Reset` (`R13`) para Start/Restart:** nos testes físicos com a placa, observou-se que os botões direcionais são fáceis de esbarrar, enquanto o botão central do *Rotary Encoder* (`R13`) exige acionamento intencional. Por isso, `ST_INICIO → ST_JOGANDO` e `ST_GAME_OVER/ST_WIN → ST_INICIO` foram centralizados em `R13` com detecção de borda de subida na `modulo_fsm`.
- **Evolução da pontuação e vidas:** em relação à proposta inicial (4 objetivos fixos e 3 vidas), o jogo evoluiu para moedas contínuas com placar BCD (`0000`–`9999`), inimigos perseguidores com destruição mútua e de moedas, `VIDAS_INICIAIS = 5`, `INVINCIBLE_FRAMES = 120` (`2 s`) e `SCORE_VITORIA = 100` — todos parametrizáveis em `src/game_package.vhd`.

---

## 4.5. Síntese Final, Análise de Caminho Crítico e Apresentação em Sala

Na etapa final em laboratório, o projeto completo integrado (FSM, física completa, moedas, inimigos, placar, sprites em 12 bits, HUD de vidas e telas de estado) foi sintetizado no **Xilinx ISE 14.7**, gravado na **Spartan-3AN** e apresentado em funcionamento no monitor VGA.

### Aviso de Caminho Crítico no `gerador_grafico` e Análise Temporal

Durante a síntese/implementação final no ISE, surgiu um *warning* de tempo relacionado ao **caminho crítico do [`src/gerador_grafico.vhd`](../src/gerador_grafico.vhd)**. Esse comportamento é esperado pela arquitetura puramente combinacional do bloco: todas as entradas de estado (`pixel_x`, `pixel_y`, `player_x/y`, `coins_*`, `enemies_*`, `lives`, `estado_atual`, `player_state` e `score_on`) atravessam comparadores de caixa, leituras de ROMs de *sprites*/fonte e o multiplexador final de 7 camadas até chegar diretamente aos pinos `VGA_R/G/B`, sem registrador de saída.

Mesmo com esse aviso, o circuito pôde ser executado na placa sem falhas funcionais devido à relação entre o período do clock mestre e a taxa real de atualização dos pixels:

| Sinal / Domínio | Frequência | Período Real | Papel no Caminho do `gerador_grafico` |
| :--- | :---: | :---: | :--- |
| Clock principal (`Clock`) | `50 MHz` | `20 ns` | Referência de 1 ciclo usada na análise estática padrão do ISE (`PERIOD = 20.0ns`) |
| *Pixel clock* (`tick_rate`) | `25 MHz` | `40 ns` | Intervalo real em que `pixel_x` e `pixel_y` permanecem estáveis (**2 ciclos de 50 MHz**) |
| Taxa de quadros (`frame_tick`) | `~60 Hz` | `16,8 ms` | Intervalo em que posições de jogador, moedas, inimigos, placar e vidas mudam |

Como a árvore combinacional do `gerador_grafico` termina nos pinos analógicos do DAC VGA (`VGA_R/G/B`) — sem alimentar registradores internos a 50 MHz — e as coordenadas `(pixel_x, pixel_y)` permanecem constantes por **40 ns** a cada pixel (o dobro do período de `20 ns` do clock mestre), um atraso combinacional próximo ou ligeiramente acima de `20 ns` ainda se estabiliza antes do encerramento da janela de `40 ns` do pixel.

### Observações da Apresentação em Sala

- **Funcionamento geral:** todas as mecânicas integradas rodaram corretamente na placa física e foram demonstradas na apresentação final:
  - [x] Síntese, roteamento e gravação do bitstream final na Spartan-3AN via Xilinx ISE 14.7.
  - [x] Tela inicial (`"START"`) com física pausada e início limpo ao acionar `Reset` (`R13`).
  - [x] Movimentação responsiva em 8 direções abaixo do HUD (`y >= 32`), coleta de moedas e placar BCD de 7 segmentos.
  - [x] Inimigos perseguidores, colisões (inimigo × inimigo, inimigo × moeda, inimigo × jogador), desconto dos corações de vida no HUD e piscada de invencibilidade (~`7,5 Hz` por `2 s`).
  - [x] Telas finais (`"GAME OVER"` e `"WIN"`) preservando o placar final e reinício limpo via `Reset` (`R13`).
- **Pequenos defeitos visuais observados:** durante o teste no monitor físico, notaram-se leves artefatos visuais pontuais que não comprometeram a jogabilidade nem a apresentação. Eles são compatíveis com dois fatores: (1) a saída `rgb` ser puramente combinacional (sem registrador na saída, atrasos ligeiramente diferentes entre bits do DAC durante a acomodação do caminho crítico podem gerar *glitches* curtos no início de cada pixel de 40 ns) e/ou (2) características de sincronização/amostragem analógica do próprio monitor VGA do laboratório. Como melhoria natural em uma revisão futura, registrar `rgb` em flip-flops na saída do `gerador_grafico` (1 estágio de *pipeline* em 50 MHz, atrasando `h_sync`/`v_sync` em 1 ciclo) eliminaria esses transitórios combinacionais nos pinos VGA.

---

> [← Anterior: Testes e Simulações](03-testes-e-simulacoes.md) | [Voltar ao Índice](README.md)
