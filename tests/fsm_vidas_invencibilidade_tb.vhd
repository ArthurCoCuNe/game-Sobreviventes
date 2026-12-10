library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all;

-- =============================================================================
-- Testbench de Vidas e Invencibilidade (modulo_fsm)
--   Valida em detalhe a lógica do item 1.2:
--     1. Carga inicial de VIDAS_INICIAIS (5) e player_state = PLAYER_NORMAL.
--     2. Pulsos player_hit fora de ST_JOGANDO (ST_INICIO, ST_GAME_OVER, ST_WIN)
--        são ignorados e não alteram vidas nem ativam invencibilidade.
--     3. Primeiro hit válido em ST_JOGANDO desconta 1 vida e entra em
--        PLAYER_INVENCIVEL ("01").
--     4. Clocks sem frame_tick NÃO consomem a janela de invencibilidade.
--     5. Múltiplos player_hit durante os INV_FRAMES de proteção são ignorados
--        (não descontam vidas nem reiniciam o temporizador).
--     6. Exatamente após INV_FRAMES pulsos de frame_tick, player_state volta
--        para PLAYER_NORMAL ("00") e o jogador volta a sofrer dano.
--     7. Ao zerar vidas (último golpe), lives = 0, estado = ST_GAME_OVER e
--        player_state = PLAYER_MORTO ("10") no mesmo ciclo.
--     8. Vitória durante invencibilidade limpa PLAYER_INVENCIVEL -> PLAYER_NORMAL
--        e preserva as vidas restantes.
--     9. Voltar para ST_INICIO (via btn_reset) recarrega lives = VIDAS_INICIAIS
--        e limpa qualquer invencibilidade pendente.
-- =============================================================================
entity fsm_vidas_invencibilidade_tb is
end entity fsm_vidas_invencibilidade_tb;

architecture sim of fsm_vidas_invencibilidade_tb is

    constant T_CLK     : time    := 20 ns; -- 50 MHz
    constant INV_TESTE : integer := 6;     -- Janela de 6 frames para checagem exata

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

    function int(v : std_logic_vector) return integer is
    begin
        return to_integer(unsigned(v));
    end function;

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

        procedure toque_btn_reset is
        begin
            btn_reset <= '1';
            tick_clk(2);
            btn_reset <= '0';
            tick_clk(1);
        end procedure;

    begin
        -- =====================================================================
        -- 1. Reset inicial: lives = VIDAS_INICIAIS, PLAYER_NORMAL
        -- =====================================================================
        reset <= '1';
        tick_clk(2);
        reset <= '0';
        tick_clk(1);

        assert estado_atual = ST_INICIO
            report "ERRO 1a: esperado ST_INICIO" severity error;
        assert int(lives) = VIDAS_INICIAIS
            report "ERRO 1b: esperado lives = VIDAS_INICIAIS (" &
                   integer'image(VIDAS_INICIAIS) & "), obtido " &
                   integer'image(int(lives)) severity error;
        assert player_state = PLAYER_NORMAL
            report "ERRO 1c: esperado PLAYER_NORMAL em ST_INICIO" severity error;

        -- =====================================================================
        -- 2. Hits em ST_INICIO devem ser totalmente ignorados
        -- =====================================================================
        pulso_hit;
        pulso_hit;
        assert int(lives) = VIDAS_INICIAIS and player_state = PLAYER_NORMAL
            report "ERRO 2: player_hit em ST_INICIO nao deveria afetar vidas ou estado" severity error;

        -- =====================================================================
        -- 3. Inicia partida e aplica primeiro dano
        -- =====================================================================
        toque_btn_reset;
        assert estado_atual = ST_JOGANDO and int(lives) = VIDAS_INICIAIS
            report "ERRO 3a: partida nao iniciou com vidas cheias" severity error;

        pulso_hit;
        assert int(lives) = VIDAS_INICIAIS - 1
            report "ERRO 3b: esperado perder exatamente 1 vida" severity error;
        assert player_state = PLAYER_INVENCIVEL
            report "ERRO 3c: esperado PLAYER_INVENCIVEL logo apos o dano" severity error;
        assert estado_atual = ST_JOGANDO
            report "ERRO 3d: deveria permanecer em ST_JOGANDO" severity error;

        -- =====================================================================
        -- 4. Clocks sem frame_tick NAO devem decrementar a invencibilidade
        -- =====================================================================
        tick_clk(30);
        assert player_state = PLAYER_INVENCIVEL
            report "ERRO 4: invencibilidade expirou sem receber frame_tick" severity error;

        -- =====================================================================
        -- 5. Hits repetidos durante toda a janela de INV_TESTE frames
        --    nao descontam vida nem reiniciam o contador de invencibilidade
        -- =====================================================================
        for f in 1 to INV_TESTE - 1 loop
            pulso_hit;
            pulso_hit;
            assert int(lives) = VIDAS_INICIAIS - 1
                report "ERRO 5a: perdeu vida durante invencibilidade no frame " &
                       integer'image(f) severity error;
            assert player_state = PLAYER_INVENCIVEL
                report "ERRO 5b: saiu de invencibilidade antes da hora no frame " &
                       integer'image(f) severity error;
            pulso_frame;
        end loop;

        -- Ainda deve estar invencível antes do último frame_tick
        assert player_state = PLAYER_INVENCIVEL
            report "ERRO 5c: deveria continuar invencivel ate o ultimo frame" severity error;

        -- =====================================================================
        -- 6. Último frame_tick encerra a invencibilidade com precisão
        -- =====================================================================
        pulso_frame;
        assert player_state = PLAYER_NORMAL
            report "ERRO 6a: invencibilidade nao encerrou apos INV_TESTE frames" severity error;

        -- Novo hit agora deve voltar a descontar vida
        pulso_hit;
        assert int(lives) = VIDAS_INICIAIS - 2
            report "ERRO 6b: apos expirar invencibilidade, novo hit deveria descontar vida" severity error;
        assert player_state = PLAYER_INVENCIVEL
            report "ERRO 6c: novo hit deveria reativar invencibilidade" severity error;

        -- =====================================================================
        -- 7. Consome as vidas restantes até zerar -> ST_GAME_OVER + PLAYER_MORTO
        -- =====================================================================
        for k in 3 to VIDAS_INICIAIS loop
            for f in 1 to INV_TESTE loop
                pulso_frame;
            end loop;
            assert player_state = PLAYER_NORMAL
                report "ERRO 7a: esperado PLAYER_NORMAL antes do golpe " &
                       integer'image(k) severity error;

            pulso_hit;
            if k < VIDAS_INICIAIS then
                assert int(lives) = VIDAS_INICIAIS - k
                    report "ERRO 7b: vidas incorretas no golpe " & integer'image(k) severity error;
                assert estado_atual = ST_JOGANDO and player_state = PLAYER_INVENCIVEL
                    report "ERRO 7c: esperado ST_JOGANDO e PLAYER_INVENCIVEL" severity error;
            else
                assert int(lives) = 0
                    report "ERRO 7d: esperado lives = 0 no golpe fatal" severity error;
                assert estado_atual = ST_GAME_OVER
                    report "ERRO 7e: esperado ST_GAME_OVER ao zerar vidas" severity error;
                assert player_state = PLAYER_MORTO
                    report "ERRO 7f: esperado PLAYER_MORTO em ST_GAME_OVER" severity error;
            end if;
        end loop;

        -- Hits extras em ST_GAME_OVER não causam underflow nem alteram estado
        pulso_hit;
        assert int(lives) = 0 and estado_atual = ST_GAME_OVER and player_state = PLAYER_MORTO
            report "ERRO 7g: hit em ST_GAME_OVER alterou lives ou player_state" severity error;

        -- =====================================================================
        -- 8. Retorno a ST_INICIO recarrega todas as vidas e zera invencibilidade
        -- =====================================================================
        toque_btn_reset;
        assert estado_atual = ST_INICIO
            report "ERRO 8a: esperado ST_INICIO" severity error;
        assert int(lives) = VIDAS_INICIAIS
            report "ERRO 8b: vidas nao recarregaram ao voltar para ST_INICIO" severity error;
        assert player_state = PLAYER_NORMAL
            report "ERRO 8c: esperado PLAYER_NORMAL ao voltar para ST_INICIO" severity error;

        -- =====================================================================
        -- 9. Vitória durante invencibilidade limpa PLAYER_INVENCIVEL e preserva vidas
        -- =====================================================================
        toque_btn_reset; -- ST_INICIO -> ST_JOGANDO
        pulso_hit;
        assert int(lives) = VIDAS_INICIAIS - 1 and player_state = PLAYER_INVENCIVEL
            report "ERRO 9a: esperado 1 vida perdida e PLAYER_INVENCIVEL" severity error;

        score_bcd <= x"0100";
        tick_clk(1);
        assert estado_atual = ST_WIN
            report "ERRO 9b: esperado ST_WIN" severity error;
        assert player_state = PLAYER_NORMAL
            report "ERRO 9c: ST_WIN deveria limpar PLAYER_INVENCIVEL para PLAYER_NORMAL" severity error;
        assert int(lives) = VIDAS_INICIAIS - 1
            report "ERRO 9d: ST_WIN deveria preservar as vidas restantes" severity error;

        -- Hit em ST_WIN deve ser ignorado
        pulso_hit;
        assert int(lives) = VIDAS_INICIAIS - 1 and player_state = PLAYER_NORMAL
            report "ERRO 9e: hit em ST_WIN nao deveria alterar vidas" severity error;

        -- Volta para ST_INICIO e verifica recarga de vidas
        score_bcd <= x"0000";
        toque_btn_reset;
        assert estado_atual = ST_INICIO and int(lives) = VIDAS_INICIAIS
            report "ERRO 9f: retorno de ST_WIN nao recarregou vidas" severity error;

        -- =====================================================================
        -- 10. Reset manual durante invencibilidade em ST_JOGANDO recarrega tudo
        -- =====================================================================
        toque_btn_reset; -- ST_INICIO -> ST_JOGANDO
        pulso_hit;
        assert player_state = PLAYER_INVENCIVEL
            report "ERRO 10a: esperado invencibilidade ativa" severity error;

        toque_btn_reset; -- ST_JOGANDO -> ST_INICIO
        assert estado_atual = ST_INICIO and int(lives) = VIDAS_INICIAIS and player_state = PLAYER_NORMAL
            report "ERRO 10b: reset manual em ST_JOGANDO nao limpou vidas/invencibilidade" severity error;

        report "Testbench de vidas e invencibilidade finalizado com sucesso." severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
