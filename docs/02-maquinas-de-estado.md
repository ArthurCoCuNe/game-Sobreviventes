# 2. Máquinas de Estado Construídas (FSMs)

> [← Anterior: Arquitetura e Módulos](01-arquitetura-e-modulos.md) | [Voltar ao Índice](README.md) | [Próximo: Testes e Simulações →](03-testes-e-simulacoes.md)

A coordenação global do jogo é feita pela máquina de estados principal (`modulo_fsm`), complementada por uma submáquina interna de vidas e invencibilidade e pelos blocos sequenciais de controle de entrada, varredura VGA e física.

---

## 2.1. FSM Principal do Jogo — `modulo_fsm` ([`src/modulo_fsm.vhd`](../src/modulo_fsm.vhd))

A FSM principal gerencia o fluxo global da partida em **4 estados** definidos pelo tipo enumerado `estado_jogo` em [`src/game_package.vhd`](../src/game_package.vhd). Para impedir acionamentos repetidos ou saltos de estado caso o jogador mantenha o botão `Reset` pressionado, a entrada `btn_reset` passa por um detector de borda de subida síncrono (`btn_pulso <= btn_reset and (not btn_reset_prev)`).

```mermaid
stateDiagram-v2
    [*] --> ST_INICIO : power-on / reset = '1'
    ST_INICIO --> ST_JOGANDO : btn_pulso = '1'<br/>(toque no Reset)
    ST_JOGANDO --> ST_INICIO : btn_pulso = '1'<br/>(reset manual)
    ST_JOGANDO --> ST_GAME_OVER : lives = 0 ou<br/>(player_hit = '1' e inv_timer = 0 e lives = 1)
    ST_JOGANDO --> ST_WIN : score_bcd >= SCORE_VITORIA<br/>(100 pontos)
    ST_GAME_OVER --> ST_INICIO : btn_pulso = '1'<br/>(recarrega vidas)
    ST_WIN --> ST_INICIO : btn_pulso = '1'<br/>(recarrega vidas)
```

### Tabela de Estados e Saídas

| Estado (`estado_atual`) | `jogo_ativo` | Efeito na Física (`game_tick`) | Transições de Saída |
| :--- | :---: | :--- | :--- |
| `ST_INICIO` | `'0'` | Congelada (`game_tick = '0'`). Vidas mantidas em `VIDAS_INICIAIS` e invencibilidade zerada. | `btn_pulso = '1'` → `ST_JOGANDO` |
| `ST_JOGANDO` | `'1'` | Ativa (`game_tick = frame_tick`). Movimento, moedas, inimigos e colisões em operação. | 1º `btn_pulso = '1'` → `ST_INICIO`<br/>2º `score_bcd >= SCORE_VITORIA` → `ST_WIN`<br/>3º zerou vidas → `ST_GAME_OVER` |
| `ST_GAME_OVER` | `'0'` | Congelada (`game_tick = '0'`), preservando o placar final na tela; `player_state = PLAYER_MORTO`. | `btn_pulso = '1'` → `ST_INICIO` |
| `ST_WIN` | `'0'` | Congelada (`game_tick = '0'`), preservando o placar final e as vidas restantes. | `btn_pulso = '1'` → `ST_INICIO` |

### Prioridade de Transições em `ST_JOGANDO`

No processo combinacional `proc_proximo_estado`, as condições de saída de `ST_JOGANDO` seguem ordem estrita de prioridade:
1. **Reset manual (`btn_pulso = '1'`):** sempre interrompe a partida e retorna para `ST_INICIO`.
2. **Vitória (`unsigned(score_bcd) >= unsigned(SCORE_VITORIA_BCD)`):** tem prioridade sobre derrota caso o jogador alcance a pontuação de vitória no mesmo ciclo em que sofre o golpe fatal, preservando a última vida e encerrando em `ST_WIN`.
3. **Derrota (`lives_reg = 0` ou golpe fatal com `lives_reg = 1`):** transita imediatamente para `ST_GAME_OVER` sem frame extra.

```vhdl
-- Trecho de src/modulo_fsm.vhd: logica de transicao em ST_JOGANDO
when ST_JOGANDO =>
    jogo_ativo <= '1';
    -- Prioridade: reset manual, depois vitoria, depois derrota
    if btn_pulso = '1' then
        estado_next <= ST_INICIO;
    elsif unsigned(score_bcd) >= unsigned(SCORE_VITORIA_BCD) then
        estado_next <= ST_WIN;
    elsif (lives_reg = 0) or (player_hit = '1' and inv_timer = 0 and lives_reg = 1) then
        estado_next <= ST_GAME_OVER;
    end if;
```

---

## 2.2. Controle de Vidas e Invencibilidade (`proc_vidas_inv` em `modulo_fsm`)

Integrada à `modulo_fsm`, uma segunda estrutura sequencial controla o contador de vidas (`lives_reg`, de `VIDAS_INICIAIS` até `0`), o temporizador de invencibilidade (`inv_timer`, de `0` até `INV_FRAMES = 120`) e a saída `player_state (1 downto 0)`:

```mermaid
stateDiagram-v2
    [*] --> PLAYER_NORMAL : ST_INICIO / reset<br/>(lives = VIDAS_INICIAIS, inv_timer = 0)
    PLAYER_NORMAL : PLAYER_NORMAL ("00")<br/>Vulneravel a player_hit
    PLAYER_INVENCIVEL : PLAYER_INVENCIVEL ("01")<br/>Ignora player_hit (inv_timer > 0)
    PLAYER_MORTO : PLAYER_MORTO ("10")<br/>ST_GAME_OVER (lives = 0)

    PLAYER_NORMAL --> PLAYER_INVENCIVEL : ST_JOGANDO, player_hit = '1'<br/>e lives > 1 (lives--, inv_timer = INV_FRAMES)
    PLAYER_INVENCIVEL --> PLAYER_INVENCIVEL : frame_tick = '1' e inv_timer > 1<br/>(inv_timer--)
    PLAYER_INVENCIVEL --> PLAYER_NORMAL : frame_tick = '1' e inv_timer = 1<br/>ou transicao para ST_WIN / ST_INICIO
    PLAYER_NORMAL --> PLAYER_MORTO : ST_JOGANDO, player_hit = '1'<br/>e lives = 1 (lives = 0 -> ST_GAME_OVER)
    PLAYER_MORTO --> PLAYER_NORMAL : btn_pulso = '1'<br/>(ST_GAME_OVER -> ST_INICIO)
```

### Detalhes de Operação
- **Proteção contra perda instantânea de vidas:** como a física opera a 60 Hz, a janela de `120` frames (`2 s`) impede que múltiplos inimigos encostando em sequência eliminem o jogador instantaneamente. Durante `inv_timer > 0`, o `modulo_inimigos` continua destruindo qualquer inimigo que encoste no jogador, mas `modulo_fsm` ignora `player_hit` sem descontar vida nem reiniciar o temporizador.
- **Limpeza em `ST_WIN` e recarga em `ST_INICIO`:** ao vencer durante uma janela de invencibilidade, `inv_timer` é zerado para que o jogador volte a `PLAYER_NORMAL` (sem piscar na tela de vitória), mantendo o número de vidas restantes. Ao retornar para `ST_INICIO`, `lives_reg` é recarregado para `VIDAS_INICIAIS` e `inv_timer` volta a `0`.

```vhdl
-- Trecho de src/modulo_fsm.vhd: controle sequencial de vidas e invencibilidade
proc_vidas_inv: process(clk, reset)
begin
    if reset = '1' then
        lives_reg <= VIDAS_INICIAIS;
        inv_timer <= 0;
    elsif rising_edge(clk) then
        if estado_next = ST_INICIO then
            lives_reg <= VIDAS_INICIAIS;
            inv_timer <= 0;
        elsif estado_next = ST_WIN then
            inv_timer <= 0;
        elsif estado_reg = ST_JOGANDO then
            if player_hit = '1' and inv_timer = 0 then
                if lives_reg > 0 then
                    lives_reg <= lives_reg - 1;
                end if;
                if lives_reg > 1 then
                    inv_timer <= INV_FRAMES;
                else
                    inv_timer <= 0;
                end if;
            elsif frame_tick = '1' and inv_timer > 0 then
                inv_timer <= inv_timer - 1;
            end if;
        end if;
    end if;
end process;
```

---

## 2.3. Controles Sequenciais Auxiliares nos Demais Módulos

Além da `modulo_fsm`, outros blocos operam com lógica sequencial síncrona bem definida:

- **`debouncer` ([`src/debouncer.vhd`](../src/debouncer.vhd)):** para cada botão, alterna entre estado *estável* (`sync1(i) = estavel(i)`, contador zerado) e *em validação* (`cnt(i)` incrementado de `0` até `LIMITE - 1`). Somente após `20 ms` contínuos sem oscilação o novo valor é confirmado em `decb_limpo(i)`.
- **`vga_sync` ([`src/vga_sync.vhd`](../src/vga_sync.vhd)):** percorre ciclicamente as 4 fases horizontais (*Display* `0..639`, *Front Porch* `640..655`, *Sync* `656..751`, *Back Porch* `752..799`) e verticais (*Display* `0..479`, *Front Porch* `480..489`, *Sync* `490..491`, *Back Porch* `492..524`), disparando `frame_tick` no encerramento de cada ciclo completo.
- **`modulo_moedas` e `modulo_inimigos`:** cada slot (`0..3`) alterna entre inativo (`active_reg(i) = '0'`) e ativo (`active_reg(i) = '1'`), controlado por temporizadores de nascimento (`SPAWN_FRAMES`) e eventos de colisão (coleta, `coins_kill`, colisão entre inimigos ou `player_hit`). No `modulo_inimigos`, o registrador `acc` (`0..2`) implementa um ciclo de 3 estados para a velocidade fracionária `2/3` (`passo` = `2, 3, 3` pixels).

- **`gerador_grafico` ([`src/gerador_grafico.vhd`](../src/gerador_grafico.vhd)) — Temporizador de piscar (`blink_cnt`):** mantém um contador sequencial de 3 bits (`unsigned(2 downto 0)`) sincronizado em `clk` com reset assíncrono `reset`. Fora do estado `PLAYER_INVENCIVEL` (`"01"`), `blink_cnt` é mantido em `"000"`, garantindo início determinístico com a nave visível ao sofrer dano. Durante `PLAYER_INVENCIVEL`, incrementa a cada pulso `frame_tick` (60 Hz) e o bit mais significativo `blink_cnt(2)` alterna a cada 4 quadros (`0..3` visível, `4..7` oculto → ~7,5 Hz), suprimindo o sprite do jogador (`player_on = '0'`) para revelar a camada inferior. Em `PLAYER_MORTO` (`"10"`), o sprite permanece visível pintado na cor de destaque de dano (`COR_JOGADOR_DANO = x"F51"`).

```vhdl
-- Trecho de src/gerador_grafico.vhd: temporizador de piscar na invencibilidade
proc_blink : process (clk, reset)
begin
    if reset = '1' then
        blink_cnt <= (others => '0');
    elsif rising_edge(clk) then
        if player_state /= PLAYER_INVENCIVEL then
            blink_cnt <= (others => '0');
        elsif frame_tick = '1' then
            blink_cnt <= blink_cnt + 1;
        end if;
    end if;
end process;
```

---

> [← Anterior: Arquitetura e Módulos](01-arquitetura-e-modulos.md) | [Voltar ao Índice](README.md) | [Próximo: Testes e Simulações →](03-testes-e-simulacoes.md)
