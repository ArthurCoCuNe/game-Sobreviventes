# 3. Testes e Simulações Realizados

> [← Anterior: Máquinas de Estado](02-maquinas-de-estado.md) | [Voltar ao Índice](README.md) | [Próximo: Experimentos em Sala →](04-experimentos-e-evolucao.md)

Todos os módulos de `src/` possuem cobertura de simulação em `tests/`, validada com **GHDL** (usando `--std=93` e `--assert-level=error`, interrompendo automaticamente a simulação em caso de qualquer falha) e inspeção de formas de onda no **GTKWave**.

---

## 3.1. Resumo dos Testbenches Implementados

| Arquivo em `tests/` | Módulo(s) Validado(s) | Escopo Principal | Status no GHDL |
| :--- | :--- | :--- | :---: |
| [`clock_div_tb.vhd`](../tests/clock_div_tb.vhd) | `clock_div` | Reset inicial e divisão de 50 MHz para 25 MHz | Aprovado |
| [`vga_sync_tb.vhd`](../tests/vga_sync_tb.vhd) | `vga_sync` | 2 quadros completos (1.680.000 ciclos): `h_sync`, `v_sync`, `video_on`, `frame_tick` e reset | Aprovado |
| [`debounce_tb.vhd`](../tests/debounce_tb.vhd) | `debouncer` | Rejeição de repique na subida/soltura (`10 ms`) e acionamento simultâneo de múltiplos botões | Aprovado |
| [`modulo_movimento_tb.vhd`](../tests/modulo_movimento_tb.vhd) | `modulo_movimento` | Posição inicial `(312, 232)`, 8 direções, anulação de opostos, 4 bordas e limite `HUD_HEIGHT` | Aprovado |
| [`modulo_moedas_tb.vhd`](../tests/modulo_moedas_tb.vhd) | `modulo_moedas` | Spawn periódico, limites, `COIN_MIN_DIST`, persistência, coleta fora de ordem, `coins_kill` e BCD | Aprovado |
| [`modulo_inimigos_tb.vhd`](../tests/modulo_inimigos_tb.vhd) | `modulo_inimigos` | Spawn nas bordas, `ENEMY_MIN_DIST_PLAYER`, velocidade 2/3 (`8 px / 3 frames`), colisões (`coins_kill`, `player_hit`) | Aprovado |
| [`modulo_placar_tb.vhd`](../tests/modulo_placar_tb.vhd) | `modulo_placar` | Decodificação de segmentos e conferência visual ASCII dos dígitos `0..9` (`1080`, `2345`, `6789`) | Aprovado |
| [`gerador_grafico_tb.vhd`](../tests/gerador_grafico_tb.vhd) | `gerador_grafico` | RGB 12 bits, sprites/transparência (nave, moeda, inimigo), prioridade das 7 camadas, HUD de vidas (`0..5`), piscar (`blink_cnt`), dano (`PLAYER_MORTO`), telas FSM e blanking | Aprovado |
| [`modulo_fsm_tb.vhd`](../tests/modulo_fsm_tb.vhd) | `modulo_fsm` | Todas as transições de estado, borda em `btn_reset`, limiar 99 vs 100 pontos, prioridades e reset assíncrono | Aprovado |
| [`fsm_vidas_invencibilidade_tb.vhd`](../tests/fsm_vidas_invencibilidade_tb.vhd) | `modulo_fsm` | Carga de `VIDAS_INICIAIS`, janela exata de `INV_FRAMES`, hits ignorados, `PLAYER_MORTO` e recarga | Aprovado |
| [`fsm_pausa_reset_fisica_tb.vhd`](../tests/fsm_pausa_reset_fisica_tb.vhd) | `modulo_fsm` + física completa | Integração de `game_tick` e `Reset` com movimento, moedas e inimigos até Game Over real | Aprovado |
| [`top_level_tb.vhd`](../tests/top_level_tb.vhd) | `main` (`top_level.vhd` completo) | Integração ponta a ponta de todos os 9 submódulos: `h_sync`/`v_sync`, blanking `x"000"`, tela `ST_INICIO` (`START`) e transição via `Reset` para `ST_JOGANDO` (HUD, placar, corações e nave) | Aprovado |

---

## 3.2. Testes de Clock, Vídeo e Entrada

### 3.2.1. Divisor de Clock — [`tests/clock_div_tb.vhd`](../tests/clock_div_tb.vhd)
Aplica clock de 50 MHz (`20 ns`), mantém `reset = '1'` por `40 ns` e verifica a geração da onda quadrada `tick_rate` em 25 MHz (período de `40 ns`).

### 3.2.2. Sincronizador VGA — [`tests/vga_sync_tb.vhd`](../tests/vga_sync_tb.vhd)
Simula **2 quadros completos** (`1.680.000` ciclos de 50 MHz = `33,6 ms` de tempo simulado), checando em todos os ciclos:
- `pixel_x` varia de `0` a `799` e `pixel_y` de `0` a `524`;
- `h_sync = '0'` exatamente para `h_count` em `656..751` (total de `201.600` ciclos em nível baixo nos 2 quadros);
- `v_sync = '0'` exatamente para `v_count` em `490..491` (total de `6.400` ciclos em nível baixo nos 2 quadros);
- `video_on = '1'` estritamente em `x < 640` e `y < 480` (`1.228.800` ciclos ativos nos 2 quadros);
- `frame_tick` dispara exatamente `2` vezes, com duração de `1` ciclo de 50 MHz (`20 ns`) e período exato de `840.000` ciclos (`16,8 ms` ≈ `59,52 Hz`);
- Reset assíncrono no meio da varredura zera as coordenadas e restaura `h_sync = '1'` e `v_sync = '1'`.

### 3.2.3. Debouncer — [`tests/debounce_tb.vhd`](../tests/debounce_tb.vhd)
Configurado com janela de `10 ms` a 50 MHz, valida quatro etapas: reset inicial, pressionamento do botão 0 com 6 oscilações de repique (`100–300 µs`, todas filtradas), soltura com 4 oscilações de repique e acionamento simultâneo dos botões 1 e 2.

> **[PENDENTE — Imagens GTKWave]:** anexar capturas de forma de onda do GTKWave em `docs/img/` para `vga_sync_tb` e `debounce_tb`.

---

## 3.3. Testes de Física, Placar e Gráficos

### 3.3.1. Movimento do Jogador — [`tests/modulo_movimento_tb.vhd`](../tests/modulo_movimento_tb.vhd)
Verifica com `assert` automático: posição inicial `(312, 232)`, passos individuais nos 4 sentidos cardinais e em diagonal, travamento ao pressionar Cima+Baixo (`"0011"`) ou Direita+Esquerda (`"1100"`), e colisão exata com as 4 bordas — garantindo em especial que `player_y >= HUD_HEIGHT (32)`.

### 3.3.2. Moedas e Placar BCD — [`tests/modulo_moedas_tb.vhd`](../tests/modulo_moedas_tb.vhd)
Com `SPAWN_FRAMES => 3`, valida nascimento progressivo dos 4 slots dentro da área jogável, distância mínima `COIN_MIN_DIST`, imutabilidade das posições das moedas ativas por `10 * SPAWN` frames, coleta fora de ordem (slot 2), destruição por inimigo (`coins_kill`) **sem somar ponto**, contagem BCD até `0012` (testando *carry* de unidade para dezena) e limpeza total no `reset`.

### 3.3.3. Inimigos e Colisões — [`tests/modulo_inimigos_tb.vhd`](../tests/modulo_inimigos_tb.vhd)
Valida em 2 fases completas (com 40 nascimentos, 36 mortes e 19 colisões com o jogador na simulação):
- Nascimento sempre em uma das 4 bordas da área jogável e a pelo menos `ENEMY_MIN_DIST_PLAYER` (`150` px) do jogador;
- Velocidade fracionária exata de `8` pixels a cada `3` frames (`2, 3, 3`);
- Colisões inimigo × inimigo (ambos somem), inimigo × moeda (ambos somem via `coins_kill`), e inimigo × jogador (inimigo some e `player_hit` dura exatamente 1 ciclo de clock);
- Inimigos respeitam `HUD_HEIGHT` mesmo se o jogador estiver posicionado na faixa superior.

### 3.3.4. Placar 7 Segmentos e Gerador Gráfico — [`tests/modulo_placar_tb.vhd`](../tests/modulo_placar_tb.vhd) e [`tests/gerador_grafico_tb.vhd`](../tests/gerador_grafico_tb.vhd)
- `modulo_placar_tb` valida segmentos acesos/apagados com `assert` e imprime no console o desenho ASCII dos placares `1080`, `2345` e `6789` para conferência visual.
- `gerador_grafico_tb` executa 7 blocos automatizados com `assert` validando:
  1. Sprite `16×16` do jogador, transparência interna/externa, linha do HUD e *blanking* (`video_on = '0'` → `x"000"`);
  2. Sprite `8×8` da moeda, transparência e supressão quando inativa;
  3. Sprite `14×14` do inimigo, transparência (crateras/bordas) e supressão quando inativo;
  4. Prioridade estrita das 7 camadas (`placar > HUD de vidas > inimigos > jogador > moedas > linha do HUD > fundo`) e transparência entre camadas sobrepostas;
  5. HUD de vidas de `0` até `VIDAS_INICIAIS` (`5`) corações;
  6. Piscar da invencibilidade ao longo de pulsos de `frame_tick` (`blink_cnt`: frames 0..3 visível, 4..7 oculto, 8 visível) e cor de dano `x"F51"` em `PLAYER_MORTO`;
  7. Renderização das telas `ST_INICIO` (`"START"`), `ST_GAME_OVER` (`"GAME OVER"` + placar final visível) e `ST_WIN` (`"WIN"` + placar e vidas restantes visíveis).

> **[PENDENTE — Imagens GTKWave]:** gerar e anexar capturas de forma de onda de `gerador_grafico_tb` em `docs/img/`.

---

## 3.4. Testes da FSM, Vidas, Invencibilidade e Integração com a Física

### 3.4.1. Transições de Estado — [`tests/modulo_fsm_tb.vhd`](../tests/modulo_fsm_tb.vhd)
Valida todas as 10 situações de transição: estado inicial `ST_INICIO`, borda de subida em `btn_reset` (segurar por 6 ciclos não causa duplo disparo), reset manual em `ST_JOGANDO`, limiar de vitória (`0099` mantém `ST_JOGANDO`, `0100` vai para `ST_WIN`), derrota ao zerar vidas (`ST_GAME_OVER`), saída de `ST_WIN` e `ST_GAME_OVER` apenas com novo toque em `btn_reset`, prioridades (`btn_reset > vitória > derrota`) e reset assíncrono.

### 3.4.2. Vidas e Invencibilidade — [`tests/fsm_vidas_invencibilidade_tb.vhd`](../tests/fsm_vidas_invencibilidade_tb.vhd)
Com `INV_FRAMES => 6`, comprova: carga inicial de `VIDAS_INICIAIS`, descarte de `player_hit` em `ST_INICIO`/`ST_GAME_OVER`/`ST_WIN`, 30 ciclos de clock sem `frame_tick` não consomem invencibilidade, múltiplos hits durante os 6 frames de proteção são ignorados sem reiniciar o contador, expiração exata no 6º `frame_tick`, transição para `ST_GAME_OVER` + `PLAYER_MORTO` no golpe fatal, limpeza da invencibilidade ao entrar em `ST_WIN` e recarga de vidas ao voltar para `ST_INICIO`.

### 3.4.3. Integração Pausa e Reset da Física — [`tests/fsm_pausa_reset_fisica_tb.vhd`](../tests/fsm_pausa_reset_fisica_tb.vhd)
Instancia simultaneamente `modulo_fsm`, `modulo_movimento`, `modulo_moedas` e `modulo_inimigos` ligados via `game_tick <= frame_tick and jogo_ativo` e `Reset`, comprovando:
1. **Em `ST_INICIO`:** `game_tick` fica travado em `'0'`; jogador permanece em `(312, 232)` mesmo com botões pressionados, sem spawn de moedas ou inimigos.
2. **Em `ST_JOGANDO`:** `game_tick` acompanha `frame_tick`; jogador se move, moedas e inimigos nascem normalmente.
3. **Game Over orgânico:** deixando o jogador parado, os inimigos o perseguem e disparam `player_hit` reais até zerar as 5 vidas e atingir `ST_GAME_OVER` (em `198` frames na simulação).
4. **Congelamento em `ST_GAME_OVER`:** 25 frames adicionais com direcionais ativos não alteram posição do jogador, moedas, inimigos nem placar.
5. **Reinício via `Reset`:** retorna para `ST_INICIO`, reposiciona o jogador em `(312, 232)`, limpa moedas/inimigos, zera `score_bcd`, recarrega `lives = 5` e mantém a física novamente pausada.

### 3.4.4. Integração Ponta a Ponta do Top Level — [`tests/top_level_tb.vhd`](../tests/top_level_tb.vhd)
Instancia diretamente a entidade estrutural completa `main` ([`src/top_level.vhd`](../src/top_level.vhd)) com clock real de 50 MHz (`20 ns`) e varredura VGA real (`clock_div` + `vga_sync`), comprovando sem forçar sinais internos:
1. **Sincronismo e Blanking:** geração periódica dos pulsos `h_sync = '0'` e `v_sync = '0'` e garantia de `VGA_R = VGA_G = VGA_B = "0000"` (`x"000"`) durante todo o intervalo de blanking.
2. **Tela Inicial (`ST_INICIO`):** no quadro inicial após *power-on*, presença do fundo espacial (`x"002"`) e dos pixels do título `"START"` (`x"3EF"`), sem desenhar linha do HUD, placar nem nave.
3. **Transição via `Reset` para `ST_JOGANDO`:** após pulso no botão `Reset` (`R13`), o quadro seguinte passa a exibir todos os elementos integrados na saída física de 12 bits: placar inicial `0000` (`x"FFF"`), corações de vida no HUD (`x"F14"`), linha divisória do HUD (`x"26F"`) e sprite da nave (`x"2EF"`).
4. **Retorno para `ST_INICIO`:** um novo pulso em `Reset` retorna o sistema à tela inicial (`"START"`, sem elementos de gameplay).

> **[PENDENTE — Imagens GTKWave]:** gerar os arquivos `.vcd`/`.ghw` dos testbenches da FSM e do `top_level_tb` e anexar capturas das formas de onda em `docs/img/` destacando as transições `ST_INICIO -> ST_JOGANDO -> ST_GAME_OVER -> ST_INICIO` e a janela `PLAYER_INVENCIVEL`.

---

## 3.5. Como Reproduzir as Simulações (GHDL + GTKWave)

Exemplo para compilar todos os módulos em VHDL-93 e executar qualquer testbench gerando forma de onda `.ghw` para o GTKWave:

```bash
# 1. Compilar todos os modulos de src/
ghdl -a --std=93 -C src/game_package.vhd src/clock_div.vhd src/vga_sync.vhd \
    src/debouncer.vhd src/modulo_fsm.vhd src/modulo_movimento.vhd \
    src/modulo_moedas.vhd src/modulo_inimigos.vhd src/modulo_placar.vhd \
    src/gerador_grafico.vhd src/top_level.vhd

# 2. Compilar e rodar um testbench (ex.: fsm_pausa_reset_fisica_tb)
ghdl -a --std=93 -C tests/fsm_pausa_reset_fisica_tb.vhd
ghdl -e --std=93 -C fsm_pausa_reset_fisica_tb
ghdl -r --std=93 -C fsm_pausa_reset_fisica_tb --assert-level=error --wave=fsm_pausa.ghw

# 3. Abrir no GTKWave
gtkwave fsm_pausa.ghw
```

---

> [← Anterior: Máquinas de Estado](02-maquinas-de-estado.md) | [Voltar ao Índice](README.md) | [Próximo: Experimentos em Sala →](04-experimentos-e-evolucao.md)
