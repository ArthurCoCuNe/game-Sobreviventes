library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all;

-- =============================================================================
-- Testbench do modulo_fsm (Transições de Estados)
--   Valida todo o diagrama de transições da máquina de estados principal:
--     1. Reset inicial coloca a FSM em ST_INICIO com jogo_ativo = '0'.
--     2. ST_INICIO -> ST_JOGANDO mediante borda de subida em btn_reset;
--        segurar btn_reset pressionado não gera disparos múltiplos.
--     3. ST_JOGANDO -> ST_INICIO mediante novo toque manual em btn_reset.
--     4. ST_JOGANDO -> ST_WIN ao atingir SCORE_VITORIA (100 pontos = x"0100"),
--        garantindo que 99 pontos (x"0099") ainda mantém ST_JOGANDO.
--     5. ST_WIN -> ST_INICIO apenas com novo toque em btn_reset.
--     6. ST_JOGANDO -> ST_GAME_OVER ao perder todas as VIDAS_INICIAIS.
--     7. ST_GAME_OVER -> ST_INICIO apenas com novo toque em btn_reset.
--     8. Prioridade em ST_JOGANDO: btn_reset > derrota > vitória.
--     9. Reset assíncrono devolve qualquer estado para ST_INICIO.
-- =============================================================================
entity modulo_fsm_tb is
end entity modulo_fsm_tb;

architecture sim of modulo_fsm_tb is

    constant T_CLK      : time    := 20 ns; -- 50 MHz
    constant INV_TESTE  : integer := 2;     -- Invencibilidade reduzida para simular rápido

    signal clk          : std_logic := '0';
    signal reset        : std_logic := '1';
    signal frame_tick   : std_logic := '0';
    signal btn_reset    : std_logic := '0';
    signal score_bcd    : std_logic_vector(4*SCORE_DIGITS-1 downto 0) := (others => '0');
    signal player_hit   : std_logic := '0';

    signal estado_atual : estado_jogo;
    signal jogo_ativo   : std_logic;
    signal lives        : std_logic_vector(2 downto 0);
    signal player_state : std_logic_vector(1 downto 0);

    signal fim          : boolean := false;

begin

    clk <= not clk after T_CLK / 2 when not fim else '0';

    uut: entity work.modulo_fsm
        generic map (
            INV_FRAMES => INV_TESTE
        )
        port map (
            clk          => clk,
            reset        => reset,
            frame_tick   => frame_tick,
            btn_reset    => btn_reset,
            score_bcd    => score_bcd,
            player_hit   => player_hit,
            estado_atual => estado_atual,
            jogo_ativo   => jogo_ativo,
            lives        => lives,
            player_state => player_state
        );

    stim_proc: process

        procedure tick_clk(n : integer := 1) is
        begin
            for i in 1 to n loop
                wait until rising_edge(clk);
            end loop;
            wait for 1 ns;
        end procedure;

        procedure pulso_frame is
        begin
            frame_tick <= '1';
            wait until rising_edge(clk);
            frame_tick <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure pulso_hit is
        begin
            player_hit <= '1';
            wait until rising_edge(clk);
            player_hit <= '0';
            wait for 1 ns;
        end procedure;

        procedure toque_btn_reset(ciclos_segurado : integer := 3) is
        begin
            btn_reset <= '1';
            tick_clk(ciclos_segurado);
            btn_reset <= '0';
            tick_clk(1);
        end procedure;

        -- Aplica dano fatal completo (VIDAS_INICIAIS golpes espaçados pela invencibilidade)
        procedure zerar_vidas is
        begin
            for k in 1 to VIDAS_INICIAIS loop
                pulso_hit;
                if k < VIDAS_INICIAIS then
                    for f in 1 to INV_TESTE loop
                        pulso_frame;
                    end loop;
                end if;
            end loop;
        end procedure;

    begin
        -- =====================================================================
        -- 1. Reset inicial -> ST_INICIO
        -- =====================================================================
        reset      <= '1';
        btn_reset  <= '0';
        score_bcd  <= x"0000";
        player_hit <= '0';
        tick_clk(2);
        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 1: esperado ST_INICIO e jogo_ativo='0' durante reset" severity error;

        reset <= '0';
        tick_clk(2);
        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 1b: FSM deveria permanecer em ST_INICIO apos soltar reset" severity error;

        -- =====================================================================
        -- 2. ST_INICIO -> ST_JOGANDO (segurando btn_reset por varios ciclos)
        -- =====================================================================
        btn_reset <= '1';
        for i in 1 to 6 loop
            tick_clk(1);
            assert estado_atual = ST_JOGANDO and jogo_ativo = '1'
                report "ERRO 2: esperado ST_JOGANDO estavel enquanto btn_reset segue pressionado" severity error;
        end loop;
        btn_reset <= '0';
        tick_clk(2);
        assert estado_atual = ST_JOGANDO and jogo_ativo = '1'
            report "ERRO 2b: esperado manter ST_JOGANDO ao soltar btn_reset" severity error;

        -- =====================================================================
        -- 3. ST_JOGANDO -> ST_INICIO (reset manual durante partida)
        -- =====================================================================
        toque_btn_reset(4);
        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 3: toque em btn_reset durante ST_JOGANDO deveria voltar para ST_INICIO" severity error;

        -- =====================================================================
        -- 4. ST_INICIO -> ST_JOGANDO -> ST_WIN (99 nao vence; 100 vence)
        -- =====================================================================
        toque_btn_reset(2);
        assert estado_atual = ST_JOGANDO
            report "ERRO 4a: esperado ST_JOGANDO" severity error;

        score_bcd <= x"0099";
        tick_clk(3);
        assert estado_atual = ST_JOGANDO and jogo_ativo = '1'
            report "ERRO 4b: 99 pontos nao deveria acionar ST_WIN" severity error;

        score_bcd <= x"0100";
        tick_clk(1);
        assert estado_atual = ST_WIN and jogo_ativo = '0'
            report "ERRO 4c: 100 pontos deveria acionar ST_WIN com jogo_ativo='0'" severity error;

        -- Permanece em ST_WIN sem novo toque no btn_reset
        tick_clk(5);
        assert estado_atual = ST_WIN
            report "ERRO 4d: FSM saiu de ST_WIN sem toque em btn_reset" severity error;

        -- =====================================================================
        -- 5. ST_WIN -> ST_INICIO via btn_reset
        -- =====================================================================
        score_bcd <= x"0000";
        toque_btn_reset(3);
        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 5: esperado ST_INICIO ao sair de ST_WIN" severity error;

        -- =====================================================================
        -- 6. ST_INICIO -> ST_JOGANDO -> ST_GAME_OVER (perder todas as vidas)
        -- =====================================================================
        toque_btn_reset(2);
        assert estado_atual = ST_JOGANDO
            report "ERRO 6a: esperado ST_JOGANDO" severity error;

        zerar_vidas;
        assert estado_atual = ST_GAME_OVER and jogo_ativo = '0'
            report "ERRO 6b: esperado ST_GAME_OVER ao zerar vidas" severity error;

        -- Permanece em ST_GAME_OVER sem novo toque no btn_reset
        tick_clk(5);
        assert estado_atual = ST_GAME_OVER
            report "ERRO 6c: FSM saiu de ST_GAME_OVER sem toque em btn_reset" severity error;

        -- =====================================================================
        -- 7. ST_GAME_OVER -> ST_INICIO via btn_reset
        -- =====================================================================
        toque_btn_reset(3);
        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 7: esperado ST_INICIO ao sair de ST_GAME_OVER" severity error;

        -- =====================================================================
        -- 8. Prioridade em ST_JOGANDO: derrota tem prioridade sobre vitoria
        --    quando o ultimo hit e o placar de vitoria coincidem no mesmo ciclo
        -- =====================================================================
        toque_btn_reset(2);
        -- Reduz vidas ate restar exatamente 1 vida e espera invencibilidade acabar
        for k in 1 to VIDAS_INICIAIS - 1 loop
            pulso_hit;
            for f in 1 to INV_TESTE loop
                pulso_frame;
            end loop;
        end loop;
        assert to_integer(unsigned(lives)) = 1
            report "ERRO 8a: esperado restar exatamente 1 vida" severity error;

        -- Aplica golpe fatal e placar de 100 pontos simultaneamente
        score_bcd  <= x"0100";
        player_hit <= '1';
        tick_clk(1);
        player_hit <= '0';
        assert estado_atual = ST_GAME_OVER
            report "ERRO 8b: derrota deveria ter prioridade sobre vitoria no mesmo ciclo" severity error;

        -- =====================================================================
        -- 9. Prioridade em ST_JOGANDO: btn_reset > derrota/vitoria
        -- =====================================================================
        score_bcd <= x"0000";
        toque_btn_reset(2); -- ST_GAME_OVER -> ST_INICIO
        toque_btn_reset(2); -- ST_INICIO -> ST_JOGANDO
        assert estado_atual = ST_JOGANDO
            report "ERRO 9a: esperado ST_JOGANDO" severity error;

        score_bcd <= x"0100";
        btn_reset <= '1';
        tick_clk(1);
        assert estado_atual = ST_INICIO
            report "ERRO 9b: btn_reset deveria ter prioridade sobre ST_WIN" severity error;
        btn_reset <= '0';
        score_bcd <= x"0000";
        tick_clk(1);

        -- =====================================================================
        -- 10. Reset assincrono interrompe ST_JOGANDO e volta para ST_INICIO
        -- =====================================================================
        toque_btn_reset(2);
        assert estado_atual = ST_JOGANDO
            report "ERRO 10a: esperado ST_JOGANDO" severity error;

        reset <= '1';
        wait for 2 ns;
        assert estado_atual = ST_INICIO and jogo_ativo = '0'
            report "ERRO 10b: reset assincrono nao retornou imediatamente para ST_INICIO" severity error;
        reset <= '0';
        tick_clk(1);

        report "Testbench de transicoes da modulo_fsm finalizado com sucesso." severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
