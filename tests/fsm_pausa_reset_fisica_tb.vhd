library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all;

-- =============================================================================
-- Testbench de Pausa e Reset da Física (Integração FSM + Física)
--   Conecta modulo_fsm com modulo_movimento, modulo_moedas e modulo_inimigos
--   exatamente como no top_level.vhd (game_tick <= frame_tick and jogo_ativo;
--   reset dos módulos de física controlado pelo botão Reset) e valida:
--     1. Em ST_INICIO: jogo_ativo = '0' bloqueia game_tick; mesmo com vários
--        frame_tick e botões direcionais ativos, jogador permanece imóvel em
--        (312, 232), nenhuma moeda ou inimigo nasce e placar segue em 0000.
--     2. Ao iniciar (ST_INICIO -> ST_JOGANDO): jogo_ativo = '1' libera
--        game_tick; jogador se move, moedas e inimigos nascem e avançam.
--     3. Colisões reais inimigo x jogador enviam player_hit para a FSM até
--        esgotar as VIDAS_INICIAIS e entrar em ST_GAME_OVER.
--     4. Em ST_GAME_OVER: jogo_ativo = '0' volta a bloquear game_tick;
--        posição do jogador, moedas, inimigos e placar ficam congelados.
--     5. Novo toque em Reset (ST_GAME_OVER -> ST_INICIO): reseta todos os
--        módulos de física (jogador volta para 312, 232; moedas e inimigos
--        limpos; placar 0000; vidas = VIDAS_INICIAIS) e mantém a física
--        pausada em ST_INICIO até a próxima partida.
-- =============================================================================
entity fsm_pausa_reset_fisica_tb is
end entity fsm_pausa_reset_fisica_tb;

architecture sim of fsm_pausa_reset_fisica_tb is

    constant T_CLK       : time    := 20 ns; -- 50 MHz
    constant SPAWN_TESTE : integer := 3;     -- Spawn rápido para simulação
    constant INV_TESTE   : integer := 2;     -- Invencibilidade curta para chegar ao Game Over

    constant X_INIT      : integer := 320 - (PLAYER_SIZE / 2); -- 312
    constant Y_INIT      : integer := 240 - (PLAYER_SIZE / 2); -- 232

    signal clk            : std_logic := '0';
    signal fsm_reset      : std_logic := '1';
    signal btn_reset      : std_logic := '0';
    signal frame_tick     : std_logic := '0';
    signal decb_limpo     : std_logic_vector(3 downto 0) := (others => '0');

    -- Sinais da FSM e controle da física
    signal estado_atual   : estado_jogo;
    signal jogo_ativo     : std_logic;
    signal game_tick      : std_logic;
    signal lives          : std_logic_vector(2 downto 0);
    signal player_state   : std_logic_vector(1 downto 0);

    -- Sinais de interconexão dos módulos de física
    signal player_x       : std_logic_vector(9 downto 0);
    signal player_y       : std_logic_vector(9 downto 0);
    signal coins_active   : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal coins_x        : array_coord_itens;
    signal coins_y        : array_coord_itens;
    signal score_bcd      : std_logic_vector(4*SCORE_DIGITS-1 downto 0);
    signal enemies_active : std_logic_vector(NUM_INIMIGOS-1 downto 0);
    signal enemies_x      : array_coord_inim;
    signal enemies_y      : array_coord_inim;
    signal coins_kill     : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal player_hit     : std_logic;

    signal fim            : boolean := false;

    function int(v : std_logic_vector) return integer is
    begin
        return to_integer(unsigned(v));
    end function;

begin

    clk <= not clk after T_CLK / 2 when not fim else '0';

    -- Geração do sinal de pausa da física (mesma equação do top_level.vhd)
    game_tick <= frame_tick and jogo_ativo;

    -- 1. Máquina de Estados Principal
    inst_fsm: entity work.modulo_fsm
        generic map (
            INV_FRAMES => INV_TESTE
        )
        port map (
            clk          => clk,
            reset        => fsm_reset,
            frame_tick   => frame_tick,
            btn_reset    => btn_reset,
            score_bcd    => score_bcd,
            player_hit   => player_hit,
            estado_atual => estado_atual,
            jogo_ativo   => jogo_ativo,
            lives        => lives,
            player_state => player_state
        );

    -- 2. Módulo de Movimento
    inst_movimento: entity work.modulo_movimento
        port map (
            clk        => clk,
            reset      => btn_reset,
            frame_tick => game_tick,
            decb_limpo => decb_limpo,
            player_x   => player_x,
            player_y   => player_y
        );

    -- 3. Módulo de Moedas
    inst_moedas: entity work.modulo_moedas
        generic map (
            SPAWN_FRAMES => SPAWN_TESTE
        )
        port map (
            clk          => clk,
            reset        => btn_reset,
            frame_tick   => game_tick,
            player_x     => player_x,
            player_y     => player_y,
            coins_kill   => coins_kill,
            coins_active => coins_active,
            coins_x      => coins_x,
            coins_y      => coins_y,
            score_bcd    => score_bcd
        );

    -- 4. Módulo de Inimigos
    inst_inimigos: entity work.modulo_inimigos
        generic map (
            SPAWN_FRAMES => SPAWN_TESTE
        )
        port map (
            clk            => clk,
            reset          => btn_reset,
            frame_tick     => game_tick,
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

    stim_proc: process
        variable snap_px      : integer;
        variable snap_py      : integer;
        variable snap_coins   : std_logic_vector(NUM_ITEMS-1 downto 0);
        variable snap_enemies : std_logic_vector(NUM_INIMIGOS-1 downto 0);
        variable snap_ex      : array_coord_inim;
        variable snap_ey      : array_coord_inim;
        variable snap_score   : std_logic_vector(4*SCORE_DIGITS-1 downto 0);
        variable frames_jogo  : integer;

        procedure pulso_frame is
        begin
            frame_tick <= '1';
            wait until rising_edge(clk);
            frame_tick <= '0';
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure toque_reset is
        begin
            btn_reset <= '1';
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            btn_reset <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        -- =====================================================================
        -- 1. Inicialização em ST_INICIO com física resetada
        -- =====================================================================
        fsm_reset <= '1';
        btn_reset <= '1';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        fsm_reset <= '0';
        btn_reset <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;

        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 1a: esperado ST_INICIO e jogo_ativo='0'" severity error;
        assert int(player_x) = X_INIT and int(player_y) = Y_INIT
            report "ERRO 1b: jogador nao iniciou centralizado" severity error;

        -- Tenta mover o jogador e avançar 20 frames enquanto está em ST_INICIO
        decb_limpo <= "1010"; -- Direita + Cima
        for f in 1 to 20 loop
            frame_tick <= '1';
            wait for 1 ns;
            assert game_tick = '0'
                report "ERRO 1c: game_tick deveria ficar em '0' durante ST_INICIO" severity error;
            wait until rising_edge(clk);
            frame_tick <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;

        assert int(player_x) = X_INIT and int(player_y) = Y_INIT
            report "ERRO 1d: jogador se moveu durante pausa de ST_INICIO" severity error;
        assert coins_active = (coins_active'range => '0')
            report "ERRO 1e: moedas nasceram durante pausa de ST_INICIO" severity error;
        assert enemies_active = (enemies_active'range => '0')
            report "ERRO 1f: inimigos nasceram durante pausa de ST_INICIO" severity error;
        assert score_bcd = x"0000"
            report "ERRO 1g: placar alterou durante pausa de ST_INICIO" severity error;

        -- =====================================================================
        -- 2. Inicia partida (ST_INICIO -> ST_JOGANDO): física deve destravar
        -- =====================================================================
        decb_limpo <= "0000";
        toque_reset;
        assert estado_atual = ST_JOGANDO and jogo_ativo = '1'
            report "ERRO 2a: esperado ST_JOGANDO com jogo_ativo='1'" severity error;

        -- Move o jogador 10 frames para Direita e verifica avanço + spawn
        decb_limpo <= "1000";
        for f in 1 to 10 loop
            frame_tick <= '1';
            wait for 1 ns;
            assert game_tick = '1'
                report "ERRO 2b: game_tick deveria acompanhar frame_tick em ST_JOGANDO" severity error;
            wait until rising_edge(clk);
            frame_tick <= '0';
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;

        assert int(player_x) > X_INIT
            report "ERRO 2c: jogador nao se moveu durante ST_JOGANDO" severity error;
        assert coins_active /= (coins_active'range => '0')
            report "ERRO 2d: nenhuma moeda nasceu durante ST_JOGANDO" severity error;
        assert enemies_active /= (enemies_active'range => '0')
            report "ERRO 2e: nenhum inimigo nasceu durante ST_JOGANDO" severity error;

        -- =====================================================================
        -- 3. Deixa o jogador parado até inimigos causarem Game Over real
        -- =====================================================================
        decb_limpo  <= "0000";
        frames_jogo := 0;
        while estado_atual = ST_JOGANDO and frames_jogo < 2000 loop
            pulso_frame;
            frames_jogo := frames_jogo + 1;
        end loop;

        assert estado_atual = ST_GAME_OVER
            report "ERRO 3: partida nao chegou a ST_GAME_OVER apos " &
                   integer'image(frames_jogo) & " frames (lives=" &
                   integer'image(int(lives)) & ")" severity error;
        assert jogo_ativo = '0' and int(lives) = 0 and player_state = PLAYER_MORTO
            report "ERRO 3b: estado de saidas incorreto ao entrar em ST_GAME_OVER" severity error;

        -- =====================================================================
        -- 4. Em ST_GAME_OVER: física deve congelar completamente
        -- =====================================================================
        snap_px      := int(player_x);
        snap_py      := int(player_y);
        snap_coins   := coins_active;
        snap_enemies := enemies_active;
        snap_ex      := enemies_x;
        snap_ey      := enemies_y;
        snap_score   := score_bcd;

        decb_limpo <= "0101"; -- Esquerda + Baixo
        for f in 1 to 25 loop
            frame_tick <= '1';
            wait for 1 ns;
            assert game_tick = '0'
                report "ERRO 4a: game_tick deveria ficar em '0' durante ST_GAME_OVER" severity error;
            wait until rising_edge(clk);
            frame_tick <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;

        assert int(player_x) = snap_px and int(player_y) = snap_py
            report "ERRO 4b: jogador se moveu durante ST_GAME_OVER" severity error;
        assert coins_active = snap_coins
            report "ERRO 4c: coins_active mudou durante ST_GAME_OVER" severity error;
        assert enemies_active = snap_enemies and enemies_x = snap_ex and enemies_y = snap_ey
            report "ERRO 4d: inimigos se moveram ou mudaram durante ST_GAME_OVER" severity error;
        assert score_bcd = snap_score
            report "ERRO 4e: placar mudou durante ST_GAME_OVER" severity error;

        -- =====================================================================
        -- 5. Reinício via Reset (ST_GAME_OVER -> ST_INICIO): reseta toda a física
        --    e mantém pausada até o próximo início
        -- =====================================================================
        toque_reset;
        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 5a: esperado ST_INICIO apos Reset em ST_GAME_OVER" severity error;
        assert int(player_x) = X_INIT and int(player_y) = Y_INIT
            report "ERRO 5b: jogador nao retornou ao centro apos Reset" severity error;
        assert coins_active = (coins_active'range => '0')
            report "ERRO 5c: moedas nao foram limpas apos Reset" severity error;
        assert enemies_active = (enemies_active'range => '0')
            report "ERRO 5d: inimigos nao foram limpos apos Reset" severity error;
        assert score_bcd = x"0000"
            report "ERRO 5e: placar nao zerou apos Reset" severity error;
        assert int(lives) = VIDAS_INICIAIS and player_state = PLAYER_NORMAL
            report "ERRO 5f: vidas/player_state nao resetaram apos Reset" severity error;

        -- Confirma que continua pausado em ST_INICIO após o reinício
        decb_limpo <= "1000";
        for f in 1 to 15 loop
            pulso_frame;
        end loop;
        assert int(player_x) = X_INIT and int(player_y) = Y_INIT
            report "ERRO 5g: fisica nao permaneceu pausada apos retornar a ST_INICIO" severity error;
        assert coins_active = (coins_active'range => '0') and enemies_active = (enemies_active'range => '0')
            report "ERRO 5h: moedas/inimigos nasceram enquanto pausado apos reinicio" severity error;

        report "Testbench de pausa e reset da fisica finalizado com sucesso (Game Over alcancado em " &
               integer'image(frames_jogo) & " frames)." severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
