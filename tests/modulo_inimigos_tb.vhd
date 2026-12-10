library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all;

-- =============================================================================
-- Testbench do modulo_inimigos
--   Confere a cada frame:
--     * inimigos sempre dentro da área jogável (nunca entram no HUD);
--     * dois inimigos ativos nunca ficam encostados (se encostam, somem);
--     * nenhum inimigo ativo fica em cima de moeda ativa;
--     * nenhum inimigo ativo fica sobreposto ao jogador (ao colidir, some e
--       dispara o pulso player_hit de 1 ciclo);
--     * nascimento sempre na borda e longe do jogador;
--     * velocidade: no máximo PASSO_MAX px por frame e exatamente 8 px a cada
--       3 frames quando o alvo está longe (2/3 dos 12 px do jogador).
--   Cenários: enche os 4 slots, colisões com jogador (player_hit) e entre si,
--   inimigo destrói moeda (coins_kill), jogador escondido no HUD e reset.
-- =============================================================================
entity modulo_inimigos_tb is
end entity modulo_inimigos_tb;

architecture sim of modulo_inimigos_tb is
    constant T_CLK : time    := 20 ns; -- 50 MHz
    constant SPAWN : integer := 5;     -- Intervalo reduzido para simular rápido

    constant X_MAX     : integer := 639 - ENEMY_SIZE;
    constant Y_MIN     : integer := HUD_HEIGHT;
    constant Y_MAX     : integer := 479 - ENEMY_SIZE;
    constant CENTRO    : integer := (PLAYER_SIZE - ENEMY_SIZE) / 2;
    constant PASSO_MAX : integer := (ENEMY_VEL_DEN - 1 + ENEMY_VEL_NUM * VELOCIDADE) / ENEMY_VEL_DEN;
    constant DESL_3F   : integer := 3 * VELOCIDADE * ENEMY_VEL_NUM / ENEMY_VEL_DEN; -- 8 px

    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal frame_tick     : std_logic := '0';
    signal player_x       : std_logic_vector(9 downto 0) := (others => '0');
    signal player_y       : std_logic_vector(9 downto 0) := (others => '0');
    signal coins_active   : std_logic_vector(NUM_ITEMS-1 downto 0) := (others => '0');
    signal coins_x        : array_coord_itens := (others => (others => '0'));
    signal coins_y        : array_coord_itens := (others => (others => '0'));
    signal enemies_active : std_logic_vector(NUM_INIMIGOS-1 downto 0);
    signal enemies_x      : array_coord_inim;
    signal enemies_y      : array_coord_inim;
    signal coins_kill     : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal player_hit     : std_logic;

    -- Captura os pulsos de 1 ciclo de coins_kill e player_hit
    signal kill_visto     : std_logic_vector(NUM_ITEMS-1 downto 0) := (others => '0');
    signal limpa_kill     : std_logic := '0';
    signal hit_visto      : std_logic := '0';
    signal hit_ciclos     : integer   := 0;
    signal limpa_hit      : std_logic := '0';

    signal fim : boolean := false;

    function qtd_ativos(v : std_logic_vector) return integer is
        variable n : integer := 0;
    begin
        for i in v'range loop
            if v(i) = '1' then n := n + 1; end if;
        end loop;
        return n;
    end function;

    function int(v : std_logic_vector) return integer is
    begin
        return to_integer(unsigned(v));
    end function;

    function slv10(n : integer) return std_logic_vector is
    begin
        return std_logic_vector(to_unsigned(n, 10));
    end function;
begin

    clk <= not clk after T_CLK / 2 when not fim;

    uut : entity work.modulo_inimigos
        generic map (SPAWN_FRAMES => SPAWN)
        port map (
            clk            => clk,
            reset          => reset,
            frame_tick     => frame_tick,
            player_x       => player_x,
            player_y       => player_y,
            coins_active   => coins_active,
            coins_x        => coins_x,
            coins_y        => coins_y,
            enemies_active => enemies_active,
            enemies_x      => enemies_x,
            enemies_y      => enemies_y,
            coins_kill     => coins_kill,
            player_hit     => player_hit
        );

    proc_kill: process(clk)
    begin
        if rising_edge(clk) then
            if limpa_kill = '1' then
                kill_visto <= (others => '0');
            else
                kill_visto <= kill_visto or coins_kill;
            end if;

            if limpa_hit = '1' then
                hit_visto  <= '0';
                hit_ciclos <= 0;
            elsif player_hit = '1' then
                hit_visto  <= '1';
                hit_ciclos <= hit_ciclos + 1;
            end if;
        end if;
    end process;

    estimulos : process
        type int_arr is array (0 to NUM_INIMIGOS-1) of integer;
        type hist_t  is array (0 to 3) of int_arr; -- (0) = agora, (3) = 3 frames atrás

        variable hx, hy      : hist_t := (others => (others => 0));
        variable idade       : int_arr := (others => 0);
        variable ativo_ant   : std_logic_vector(NUM_INIMIGOS-1 downto 0) := (others => '0');
        variable nascimentos : integer := 0;
        variable mortes      : integer := 0;
        variable max_ativos  : integer := 0;
        variable alvo        : integer;
        variable achou       : boolean;
        variable sx, sy      : integer;

        -- Gera um pulso de frame_tick (1 ciclo) e espera estabilizar
        procedure frame is
        begin
            wait until rising_edge(clk);
            frame_tick <= '1';
            wait until rising_edge(clk);
            frame_tick <= '0';
            for k in 0 to 6 loop
                wait until rising_edge(clk);
            end loop;
        end procedure;

        -- Esquece o histórico de velocidade (chamar quando o jogador se move)
        procedure reinicia_rastreio is
        begin
            idade := (others => 0);
        end procedure;

        -- Invariantes que devem valer depois de qualquer frame
        procedure checar_invariantes is
            variable xi, yi, xj, yj, cx, cy, px, py : integer;
        begin
            px := int(player_x);
            py := int(player_y);

            for i in 0 to NUM_INIMIGOS-1 loop
                if enemies_active(i) = '1' then
                    xi := int(enemies_x(i));
                    yi := int(enemies_y(i));
                    assert xi <= X_MAX and yi >= Y_MIN and yi <= Y_MAX
                        report "ERRO: inimigo " & integer'image(i) & " fora da area jogavel (" &
                               integer'image(xi) & "," & integer'image(yi) & ")"
                        severity error;

                    -- Nenhum inimigo ativo pode permanecer sobreposto ao jogador
                    assert not (xi < px + PLAYER_SIZE and px < xi + ENEMY_SIZE and
                                yi < py + PLAYER_SIZE and py < yi + ENEMY_SIZE)
                        report "ERRO: inimigo " & integer'image(i) & " ativo sobreposto ao jogador"
                        severity error;

                    for j in i+1 to NUM_INIMIGOS-1 loop
                        if enemies_active(j) = '1' then
                            xj := int(enemies_x(j));
                            yj := int(enemies_y(j));
                            assert abs(xi - xj) >= ENEMY_SIZE or abs(yi - yj) >= ENEMY_SIZE
                                report "ERRO: inimigos " & integer'image(i) & " e " & integer'image(j) &
                                       " encostados e ainda ativos"
                                severity error;
                        end if;
                    end loop;

                    for j in 0 to NUM_ITEMS-1 loop
                        if coins_active(j) = '1' then
                            cx := int(coins_x(j));
                            cy := int(coins_y(j));
                            assert not (xi < cx + COIN_SIZE and cx < xi + ENEMY_SIZE and
                                        yi < cy + COIN_SIZE and cy < yi + ENEMY_SIZE)
                                report "ERRO: inimigo " & integer'image(i) & " ativo em cima da moeda " &
                                       integer'image(j)
                                severity error;
                        end if;
                    end loop;
                end if;
            end loop;
        end procedure;

        -- Rastreia nascimentos, mortes e velocidade de cada slot
        procedure rastrear is
            variable x, y, px, py, tx, ty, d : integer;
            variable novo                    : boolean;
        begin
            px := int(player_x);
            py := int(player_y);
            tx := px + CENTRO;
            if tx > X_MAX then tx := X_MAX; end if;
            ty := py + CENTRO;
            if ty < Y_MIN then ty := Y_MIN; elsif ty > Y_MAX then ty := Y_MAX; end if;

            for i in 0 to NUM_INIMIGOS-1 loop
                x := int(enemies_x(i));
                y := int(enemies_y(i));

                if enemies_active(i) = '1' then
                    -- Nascimento: slot estava vazio ou o inimigo "pulou" (morreu e
                    -- outro nasceu no mesmo slot no mesmo frame)
                    novo := ativo_ant(i) = '0' or
                            abs(x - hx(0)(i)) > PASSO_MAX or abs(y - hy(0)(i)) > PASSO_MAX;

                    if novo then
                        nascimentos := nascimentos + 1;
                        if ativo_ant(i) = '1' then
                            mortes := mortes + 1;
                        end if;
                        assert x = 0 or x = X_MAX or y = Y_MIN or y = Y_MAX
                            report "ERRO: inimigo " & integer'image(i) & " nasceu fora da borda (" &
                                   integer'image(x) & "," & integer'image(y) & ")"
                            severity error;
                        assert abs(x - px) >= ENEMY_MIN_DIST_PLAYER or abs(y - py) >= ENEMY_MIN_DIST_PLAYER
                            report "ERRO: inimigo " & integer'image(i) & " nasceu perto do jogador"
                            severity error;
                        idade(i) := 0;
                    else
                        idade(i) := idade(i) + 1;
                    end if;

                    for k in 3 downto 1 loop
                        hx(k)(i) := hx(k-1)(i);
                        hy(k)(i) := hy(k-1)(i);
                    end loop;
                    hx(0)(i) := x;
                    hy(0)(i) := y;

                    -- Velocidade em janelas de 3 frames
                    if idade(i) >= 3 then
                        d := abs(x - hx(3)(i));
                        assert d <= DESL_3F
                            report "ERRO: inimigo " & integer'image(i) & " andou " & integer'image(d) &
                                   " px em X em 3 frames (max " & integer'image(DESL_3F) & ")"
                            severity error;
                        if abs(tx - hx(3)(i)) >= DESL_3F then
                            assert d = DESL_3F
                                report "ERRO: inimigo " & integer'image(i) & " andou " & integer'image(d) &
                                       " px em X em 3 frames (esperado " & integer'image(DESL_3F) & ")"
                                severity error;
                        end if;

                        d := abs(y - hy(3)(i));
                        assert d <= DESL_3F
                            report "ERRO: inimigo " & integer'image(i) & " andou " & integer'image(d) &
                                   " px em Y em 3 frames (max " & integer'image(DESL_3F) & ")"
                            severity error;
                        if abs(ty - hy(3)(i)) >= DESL_3F then
                            assert d = DESL_3F
                                report "ERRO: inimigo " & integer'image(i) & " andou " & integer'image(d) &
                                       " px em Y em 3 frames (esperado " & integer'image(DESL_3F) & ")"
                                severity error;
                        end if;
                    end if;
                else
                    if ativo_ant(i) = '1' then
                        mortes := mortes + 1;
                    end if;
                    idade(i) := 0;
                end if;

                ativo_ant(i) := enemies_active(i);
            end loop;

            if qtd_ativos(enemies_active) > max_ativos then
                max_ativos := qtd_ativos(enemies_active);
            end if;
        end procedure;

        procedure frame_checado is
        begin
            frame;
            checar_invariantes;
            rastrear;
        end procedure;

    begin
        -- Jogador parado no centro da tela
        player_x <= slv10(312);
        player_y <= slv10(232);
        wait for 5 * T_CLK;
        reset <= '0';
        wait until rising_edge(clk);

        assert qtd_ativos(enemies_active) = 0 report "ERRO: inimigos ativos apos reset" severity error;
        assert player_hit = '0' report "ERRO: player_hit ativo apos reset" severity error;

        -- 1) Enche os slots e deixa os inimigos convergirem (colisões com jogador e entre si)
        limpa_hit <= '1';
        wait until rising_edge(clk);
        limpa_hit <= '0';

        for f in 1 to 600 loop
            frame_checado;
            assert qtd_ativos(enemies_active) <= NUM_INIMIGOS
                report "ERRO: mais inimigos que o maximo" severity error;
        end loop;

        assert max_ativos = NUM_INIMIGOS
            report "ERRO: nunca chegou a " & integer'image(NUM_INIMIGOS) & " inimigos simultaneos" severity error;
        assert mortes > 0
            report "ERRO: nenhum inimigo sumiu por colisao" severity error;
        assert hit_visto = '1'
            report "ERRO: nenhum inimigo disparou player_hit ao alcancar o jogador" severity error;
        report "Fase 1: nascimentos = " & integer'image(nascimentos) &
               ", mortes = " & integer'image(mortes) &
               ", hits no jogador = " & integer'image(hit_ciclos) severity note;

        -- 2) Inimigo encosta numa moeda: os dois somem (coins_kill)
        for tentativa in 1 to 3 loop
            -- Espera ter um inimigo ativo
            achou := false;
            while not achou loop
                for i in 0 to NUM_INIMIGOS-1 loop
                    if enemies_active(i) = '1' and not achou then
                        alvo  := i;
                        achou := true;
                    end if;
                end loop;
                if not achou then
                    frame_checado;
                end if;
            end loop;

            -- Coloca a moeda (slot da tentativa) no caminho do inimigo
            sx := int(enemies_x(alvo));
            sy := int(enemies_y(alvo));
            coins_x(tentativa)      <= slv10(sx + 3);
            coins_y(tentativa)      <= slv10(sy + 3);
            coins_active(tentativa) <= '1';
            limpa_kill <= '1';
            wait until rising_edge(clk);
            limpa_kill <= '0';

            frame;

            assert kill_visto(tentativa) = '1'
                report "ERRO: coins_kill nao sinalizou a moeda destruida" severity error;
            for j in 0 to NUM_ITEMS-1 loop
                if j /= tentativa then
                    assert kill_visto(j) = '0'
                        report "ERRO: coins_kill sinalizou moeda inativa " & integer'image(j) severity error;
                end if;
            end loop;
            assert enemies_active(alvo) = '0' or
                   abs(int(enemies_x(alvo)) - sx) > PASSO_MAX or abs(int(enemies_y(alvo)) - sy) > PASSO_MAX
                report "ERRO: inimigo que encostou na moeda continuou ativo" severity error;

            -- Faz o papel do modulo_moedas: retira a moeda destruída
            coins_active(tentativa) <= '0';
            wait until rising_edge(clk);
            checar_invariantes;
            rastrear;
        end loop;

        -- 2b) Colisão direta inimigo x jogador: valida pulso único de 1 ciclo em player_hit
        achou := false;
        while not achou loop
            for i in 0 to NUM_INIMIGOS-1 loop
                if enemies_active(i) = '1' and not achou then
                    alvo  := i;
                    achou := true;
                end if;
            end loop;
            if not achou then
                frame_checado;
            end if;
        end loop;

        -- Move o jogador para encostar exatamente no inimigo escolhido
        sx := int(enemies_x(alvo));
        sy := int(enemies_y(alvo));
        player_x <= slv10(sx);
        player_y <= slv10(sy);
        reinicia_rastreio;
        limpa_hit <= '1';
        wait until rising_edge(clk);
        limpa_hit <= '0';

        frame;

        assert hit_visto = '1' and hit_ciclos = 1
            report "ERRO: player_hit deveria pulsar exatamente 1 ciclo na colisao (ciclos=" &
                   integer'image(hit_ciclos) & ")" severity error;
        assert enemies_active(alvo) = '0' or
               abs(int(enemies_x(alvo)) - sx) > PASSO_MAX or abs(int(enemies_y(alvo)) - sy) > PASSO_MAX
            report "ERRO: inimigo que atingiu o jogador continuou ativo" severity error;
        checar_invariantes;
        rastrear;

        -- 3) Jogador entra no HUD (canto 0,0): inimigos não podem entrar no HUD nem acertar o jogador
        player_x <= slv10(0);
        player_y <= slv10(0);
        reinicia_rastreio;
        limpa_hit <= '1';
        wait until rising_edge(clk);
        limpa_hit <= '0';
        for f in 1 to 300 loop
            frame_checado;
        end loop;
        assert hit_visto = '0'
            report "ERRO: player_hit disparou enquanto jogador estava fora da area jogavel (HUD)" severity error;

        -- 4) Jogador no canto inferior direito
        player_x <= slv10(639 - PLAYER_SIZE);
        player_y <= slv10(479 - PLAYER_SIZE);
        reinicia_rastreio;
        for f in 1 to 300 loop
            frame_checado;
        end loop;

        report "Total: nascimentos = " & integer'image(nascimentos) &
               ", mortes = " & integer'image(mortes) severity note;

        -- 5) Reset zera tudo
        reset <= '1';
        wait for 2 * T_CLK;
        reset <= '0';
        wait until rising_edge(clk);
        assert qtd_ativos(enemies_active) = 0
            report "ERRO: reset nao limpou os inimigos" severity error;
        assert player_hit = '0'
            report "ERRO: reset nao zerou player_hit" severity error;

        report "Testbench do modulo de inimigos finalizado." severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
