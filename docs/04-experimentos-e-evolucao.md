# 4. Experimentos em Sala e Evolução do Projeto

> [← Anterior: Testes e Simulações](03-testes-e-simulacoes.md) | [Voltar ao Índice](README.md)

Esta seção registra a evolução do projeto desde o marco parcial até a versão final, os problemas encontrados durante síntese e testes na placa **Xilinx Spartan-3AN (ISE 14.7)** e as decisões tomadas em laboratório.

---

## 4.1. Marco 1 — Validação do MVP em Placa (10/11 a 13/11)

Na primeira etapa prática em laboratório, compilamos e gravamos o bitstream inicial ([`main.bit`](../main.bit)) na placa **Spartan-3AN Starter Kit** via **Xilinx ISE 14.7**, validando os blocos fundamentais em hardware real:
- Geração do clock de 25 MHz (`clock_div`) a partir do oscilador de 50 MHz (`E12`) e sincronismo VGA 640×480 @ 60 Hz (`vga_sync`) sem distorções no monitor físico.
- Filtragem dos 4 botões direcionais (`T16`, `U15`, `T14`, `T15`) via `debouncer` (20 ms) e movimentação responsiva do bloco do jogador em 8 direções com travamento nas bordas.
- **Ajuste encontrado na síntese do Marco 1:** correção do aviso `Xst:1610` de largura de bits no sinal de reset durante a síntese inicial no ISE.

> **[PENDENTE — Registro das aulas de laboratório]:** complementar com observações específicas das aulas em sala (ex.: datas dos testes, comportamento observado no monitor do laboratório, eventuais ajustes de cabo/pinos ou velocidade percebida ao jogar na placa).

---

## 4.2. Expansão da Saída VGA para DAC de 12 Bits

No marco parcial, o `gerador_grafico` enviava apenas 1 bit por canal ligado diretamente ao bit mais significativo de cada canal no conector VGA (`C8`, `D6`, `C9`). No monitor físico, isso acionava somente metade da tensão do DAC resistivo de 4 bits da placa, deixando as cores com cerca de metade do brilho.

**Solução adotada:** expandimos os pinos em [`pinagem.ucf`](../pinagem.ucf) e [`src/top_level.vhd`](../src/top_level.vhd) para acionar todos os 4 pinos de cada canal (`VGA_R`, `VGA_G` e `VGA_B`). Inicialmente foi usada replicação de 3 bits para 12 bits e, na versão final integrada, o [`gerador_grafico.vhd`](../src/gerador_grafico.vhd) passou a gerar diretamente uma paleta completa de **12 bits** (`rgb(11 downto 0)`, 4 bits por canal) ligada diretamente aos pinos do DAC:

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
3. **Restrição de clock de 50 MHz (`pinagem.ucf`):** adicionada `NET "Clock" PERIOD = 20.0ns HIGH 50% ;` para validação de timing pelo *Place & Route*.
4. **Sprites em ROM e escalamento por potências de 2 (`gerador_grafico.vhd`):** os bitmaps da nave (`16×16`), moedas (`8×8`), inimigos (`14×14`), corações de vida (`10×10` em escala 2×) e fonte `5×7` (`START`, `GAME OVER`, `WIN` em escala 8×8 e células de `64` px) foram estruturados com deslocamento/fatiamento de bits (`rel_x(9 downto 6)`, `rel_x(5 downto 3)`, `rel_y(4 downto 1)`), sem divisores nem operadores de módulo.

---

## 4.4. Evolução de Regras e Correções de Jogabilidade

- **Proteção da faixa do HUD (`modulo_movimento.vhd`):** inicialmente o jogador podia subir até `y = 0`, sobrepondo-se ao placar. O limite superior foi corrigido para `Y_MIN = HUD_HEIGHT (32)`, alinhando o jogador com moedas e inimigos.
- **Escolha do botão `Reset` (`R13`) para Start/Restart:** nos testes físicos com a placa, observou-se que os botões direcionais são fáceis de esbarrar, enquanto o botão central do *Rotary Encoder* (`R13`) exige acionamento intencional. Por isso, `ST_INICIO → ST_JOGANDO` e `ST_GAME_OVER/ST_WIN → ST_INICIO` foram centralizados em `R13` com detecção de borda de subida na `modulo_fsm`.
- **Evolução da pontuação e vidas:** em relação à proposta inicial (4 objetivos fixos e 3 vidas), o jogo evoluiu para moedas contínuas com placar BCD (`0000`–`9999`), inimigos perseguidores com destruição mútua e de moedas, `VIDAS_INICIAIS = 5`, `INVINCIBLE_FRAMES = 120` (`2 s`) e `SCORE_VITORIA = 100` — todos parametrizáveis em `src/game_package.vhd`.

---

## 4.5. Síntese Final e Validação em Bancada (Spartan-3AN)

> **[PENDENTE — Após síntese final no ISE e teste em laboratório]:** preencher a tabela e o checklist abaixo após sintetizar o projeto integrado no Xilinx ISE 14.7 e gravar na placa física.

### Utilização de Recursos na FPGA (Relatório XST / Map / PAR)

| Recurso (Spartan-3AN) | Utilizado | Disponível | Ocupação (%) |
| :--- | :---: | :---: | :---: |
| Slices | *[pendente]* | *[pendente]* | *[pendente]* |
| Slice Flip-Flops | *[pendente]* | *[pendente]* | *[pendente]* |
| 4-input LUTs | *[pendente]* | *[pendente]* | *[pendente]* |
| IOBs (pinos) | `20` *(previsto)* | *[pendente]* | *[pendente]* |
| Frequência máxima estimada (MHz) | *[pendente]* | Meta: ≥ 50 MHz | *[pendente]* |

### Checklist de Validação Final em Placa
- [ ] Síntese completa no Xilinx ISE 14.7 sem erros (`Synthesize`, `Translate`, `Map`, `Place & Route`, `Generate Programming File`) respeitando `PERIOD = 20.0ns`.
- [ ] Tela inicial (`ST_INICIO`) exibida corretamente com física pausada; início da partida ao pressionar `Reset` (`R13`).
- [ ] Movimentação fluida em 8 direções abaixo do HUD (`y >= 32`), coleta de moedas e incremento correto do placar em 7 segmentos.
- [ ] Perseguição dos inimigos, colisões (inimigo × inimigo, inimigo × moeda, inimigo × jogador), desconto de vidas e efeito visual de invencibilidade (2 s).
- [ ] Telas de `ST_GAME_OVER` e `ST_WIN` com congelamento do placar final e reinício limpo via `Reset` (`R13`).

> **[PENDENTE — Registro Visual em Sala]:** adicionar fotos da placa Spartan-3AN conectada ao monitor VGA exibindo o jogo em execução em `docs/img/placa_funcionando.jpg`.

---

> [← Anterior: Testes e Simulações](03-testes-e-simulacoes.md) | [Voltar ao Índice](README.md)
