library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all; -- COIN_SIZE, NUM_ITEMS, HUD_HEIGHT, SCORE_DIGITS, COIN_MIN_DIST...

-- =============================================================================
-- modulo_moedas
--   * Gerador de moedas periódicas (quadrados COIN_SIZE x COIN_SIZE) em
--     posições pseudoaleatórias dentro da área visível jogável.
--   * Lógica anti-sobreposição: impede moedas de nascerem coladas ou sobrepostas
--     (respeita COIN_MIN_DIST) e impede nascer sobre o jogador.
--   * Posição fixa: moedas ativas NUNCA trocam de lugar até serem coletadas.
--   * Moedas destruídas por inimigos (entrada coins_kill) somem sem pontuar.
--   * Processos separados (conforme orientação do professor):
--       1. proc_lfsr: gerador pseudoaleatório (50 MHz).
--       2. proc_geracao_moedas: spawn, temporizador, posicionamento e colisão.
--       3. proc_placar: contador BCD desacoplado que reage a moeda_coletada.
-- =============================================================================
entity modulo_moedas is
    generic (
        -- Intervalo (em frames) entre o nascimento de duas moedas.
        -- Pode ser reduzido no testbench para acelerar a simulação.
        SPAWN_FRAMES : integer := COIN_SPAWN_FRAMES
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        frame_tick   : in  std_logic;

        -- Posição atual do jogador (vinda do modulo_movimento)
        player_x     : in  std_logic_vector(9 downto 0);
        player_y     : in  std_logic_vector(9 downto 0);

        -- Moedas destruídas por inimigos (vindo do modulo_inimigos).
        -- Bit j = '1' desativa a moeda j SEM somar ponto no placar.
        coins_kill   : in  std_logic_vector(NUM_ITEMS-1 downto 0);

        -- Saídas para o Gerador Gráfico
        coins_active : out std_logic_vector(NUM_ITEMS-1 downto 0);
        coins_x      : out array_coord_itens;
        coins_y      : out array_coord_itens;

        -- Placar em BCD: dígito i ocupa os bits (4*i+3 downto 4*i), i=0 é a unidade
        score_bcd    : out std_logic_vector(4*SCORE_DIGITS-1 downto 0)
    );
end modulo_moedas;

architecture logica of modulo_moedas is

    -- Limites de sorteio das posições (canto superior esquerdo da moeda)
    constant X_MAX : integer := 639 - COIN_SIZE;              -- 631
    constant Y_MAX : integer := 479 - COIN_SIZE - HUD_HEIGHT; -- 439 (somado a HUD_HEIGHT depois)

    -- Faixas separadas para X e Y: Y nunca passa de 479, então cabe em 9 bits
    -- (evita flip-flops com bit 9 constante em '0', que o ISE avisa e remove)
    type array_pos_x is array (0 to NUM_ITEMS-1) of integer range 0 to 639;
    type array_pos_y is array (0 to NUM_ITEMS-1) of integer range 0 to 479;
    type array_bcd   is array (0 to SCORE_DIGITS-1) of integer range 0 to 9;

    -- LFSR de 20 bits (polinômio x^20 + x^17 + 1, período máximo 2^20 - 1)
    signal lfsr           : std_logic_vector(19 downto 0) := x"ACE11";

    -- Registradores de estado das moedas
    signal active_reg     : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal x_reg          : array_pos_x;
    signal y_reg          : array_pos_y;
    signal timer          : integer range 0 to SPAWN_FRAMES-1;

    -- Sinal de pulso gerado pelo processo de moedas para incrementar o placar
    signal moeda_coletada : std_logic;

    -- Registradores do placar (BCD)
    signal digits         : array_bcd;

    -- Função puramente sintetizável para checar se |a - b| < d
    function dist_menor(a, b, d : integer) return boolean is
    begin
        if a >= b then
            return (a - b) < d;
        else
            return (b - a) < d;
        end if;
    end function;

begin

    -------------------------------------------------------------------------
    -- PROCESSO 1: LFSR (Gerador Pseudoaleatório)
    -- Avança a cada ciclo de 50 MHz para máxima entropia.
    -------------------------------------------------------------------------
    proc_lfsr: process(clk, reset)
    begin
        if reset = '1' then
            lfsr <= x"ACE11"; -- Semente não-nula
        elsif rising_edge(clk) then
            lfsr <= lfsr(18 downto 0) & (lfsr(19) xor lfsr(16));
        end if;
    end process;

    -------------------------------------------------------------------------
    -- PROCESSO 2: Geração, Controle e Colisão das Moedas
    -- * Atualiza a 60 Hz (frame_tick).
    -- * Verifica colisão do jogador com moedas ativas e gera pulso de coleta.
    -- * Nasce uma moeda por vez em slot vago caso haja vaga disponível.
    -- * Rejeita posições que fiquem a menos de COIN_MIN_DIST de moedas já ativas
    --   ou que colidam com a posição do próprio jogador.
    -- * Mantém posições das moedas ativas estritamente inalteradas.
    -------------------------------------------------------------------------
    proc_geracao_moedas: process(clk, reset)
        variable px, py         : integer range 0 to 1023;
        variable rx, ry         : integer range 0 to 1023;
        variable cand_x, cand_y : integer range 0 to 1023;
        variable coletou        : boolean;
        variable novo_ativo     : std_logic_vector(NUM_ITEMS-1 downto 0);
        variable tem_livre      : boolean;
        variable slot_livre     : integer range 0 to NUM_ITEMS-1;
        variable sobreposto     : boolean;
    begin
        if reset = '1' then
            active_reg     <= (others => '0');
            x_reg          <= (others => 0);
            y_reg          <= (others => 0);
            timer          <= 0;
            moeda_coletada <= '0';

        elsif rising_edge(clk) then
            -- O pulso moeda_coletada dura exatamente 1 ciclo de clock
            moeda_coletada <= '0';

            if frame_tick = '1' then
                px := to_integer(unsigned(player_x));
                py := to_integer(unsigned(player_y));
                -- Moedas destruídas por inimigos saem antes da coleta (não pontuam)
                novo_ativo := active_reg and not coins_kill;

                -- 1) Coleta: detecta colisão do jogador com qualquer moeda ativa
                coletou := false;
                for i in 0 to NUM_ITEMS-1 loop
                    if (not coletou) and novo_ativo(i) = '1' and
                       px < x_reg(i) + COIN_SIZE and x_reg(i) < px + PLAYER_SIZE and
                       py < y_reg(i) + COIN_SIZE and y_reg(i) < py + PLAYER_SIZE then
                        novo_ativo(i)  := '0';
                        coletou        := true;
                        moeda_coletada <= '1'; -- Dispara contagem no proc_placar
                    end if;
                end loop;

                -- 2) Busca por slot livre (índice 0 a NUM_ITEMS-1)
                tem_livre  := false;
                slot_livre := 0;
                for i in 0 to NUM_ITEMS-1 loop
                    if novo_ativo(i) = '0' and not tem_livre then
                        slot_livre := i;
                        tem_livre  := true;
                    end if;
                end loop;

                -- 3) Nascimento de nova moeda
                if tem_livre then
                    if timer = SPAWN_FRAMES-1 then
                        -- Sorteia coordenadas candidatas
                        rx := to_integer(unsigned(lfsr(9 downto 0)));
                        if rx > X_MAX then
                            rx := rx - 512;
                        end if;
                        ry := to_integer(unsigned(lfsr(18 downto 10)));
                        if ry > Y_MAX then
                            ry := ry - 256;
                        end if;

                        cand_x := rx;
                        cand_y := ry + HUD_HEIGHT;

                        -- Verifica se está sobreposta ou muito próxima de moedas já ativas
                        sobreposto := false;
                        for i in 0 to NUM_ITEMS-1 loop
                            if novo_ativo(i) = '1' then
                                if dist_menor(cand_x, x_reg(i), COIN_MIN_DIST) and
                                   dist_menor(cand_y, y_reg(i), COIN_MIN_DIST) then
                                    sobreposto := true;
                                end if;
                            end if;
                        end loop;

                        -- Evita nascer exatamente em cima do jogador
                        if dist_menor(cand_x, px, PLAYER_SIZE + COIN_SIZE) and
                           dist_menor(cand_y, py, PLAYER_SIZE + COIN_SIZE) then
                            sobreposto := true;
                        end if;

                        -- Se a posição é livre e desobstruída, grava e reseta timer
                        if not sobreposto then
                            for i in 0 to NUM_ITEMS-1 loop
                                if i = slot_livre then
                                    x_reg(i) <= cand_x;
                                    y_reg(i) <= cand_y;
                                end if;
                            end loop;
                            novo_ativo(slot_livre) := '1';
                            timer                  <= 0;
                        else
                            -- Se sobrepôs, não reseta o timer: no próximo frame_tick (16 ms)
                            -- o LFSR terá outro valor e tentará novamente sem espera perceptível
                            null;
                        end if;
                    else
                        timer <= timer + 1;
                    end if;
                else
                    -- Quando todos os slots estão ocupados, não há nascimento e o timer fica em 0
                    timer <= 0;
                end if;

                active_reg <= novo_ativo;
            else
                -- O pulso coins_kill normalmente chega 1 ciclo depois do frame_tick
                -- (é registrado pelo modulo_inimigos): remove a moeda imediatamente
                active_reg <= active_reg and not coins_kill;
            end if;
        end if;
    end process;

    -------------------------------------------------------------------------
    -- PROCESSO 3: Placar (Contador BCD isolado)
    -- Processo desacoplado: aguarda pulso de moeda_coletada.
    -- Incrementa os 4 dígitos BCD e satura em 9999.
    -------------------------------------------------------------------------
    proc_placar: process(clk, reset)
        variable vai_um     : boolean;
        variable pode_somar : boolean;
    begin
        if reset = '1' then
            digits <= (others => 0);
        elsif rising_edge(clk) then
            if moeda_coletada = '1' then
                -- Checa se não atingiu saturação 9999
                pode_somar := false;
                for i in 0 to SCORE_DIGITS-1 loop
                    if digits(i) /= 9 then
                        pode_somar := true;
                    end if;
                end loop;

                if pode_somar then
                    for i in 0 to SCORE_DIGITS-1 loop
                        vai_um := true;
                        for j in 0 to SCORE_DIGITS-1 loop
                            if j < i and digits(j) /= 9 then
                                vai_um := false;
                            end if;
                        end loop;

                        if vai_um then
                            if digits(i) = 9 then
                                digits(i) <= 0;
                            else
                                digits(i) <= digits(i) + 1;
                            end if;
                        end if;
                    end loop;
                end if;
            end if;
        end if;
    end process;

    -- Conversão das saídas
    coins_active <= active_reg;

    gen_saidas: for i in 0 to NUM_ITEMS-1 generate
        coins_x(i) <= std_logic_vector(to_unsigned(x_reg(i), 10));
        coins_y(i) <= std_logic_vector(to_unsigned(y_reg(i), 10));
    end generate;

    gen_bcd: for i in 0 to SCORE_DIGITS-1 generate
        score_bcd(4*i+3 downto 4*i) <= std_logic_vector(to_unsigned(digits(i), 4));
    end generate;

end logica;
