library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all;

-- Testbench do modulo_movimento: testa posicao inicial, 8 direcoes,
-- direcoes opostas e limites da area jogavel (incluindo HUD).
entity modulo_movimento_tb is
end entity modulo_movimento_tb;

architecture sim of modulo_movimento_tb is
    -- Clock em 60 Hz (1 / 60 s = 16.67 ms, equivalente a 1 frame)
    constant CLK_PERIOD : time := 16.67 ms;

    constant X_INIT : integer := 320 - (PLAYER_SIZE / 2); -- 312
    constant Y_INIT : integer := 240 - (PLAYER_SIZE / 2); -- 232
    constant X_MIN  : integer := 0;
    constant X_MAX  : integer := 639 - PLAYER_SIZE;       -- 623
    constant Y_MIN  : integer := HUD_HEIGHT;              -- 32
    constant Y_MAX  : integer := 479 - PLAYER_SIZE;       -- 463

    -- Sinais locais para conectar na UUT
    signal clk        : std_logic := '0';
    signal reset      : std_logic := '1';
    signal frame_tick : std_logic := '1';
    signal decb_limpo : std_logic_vector(3 downto 0) := (others => '0');
    signal player_x   : std_logic_vector(9 downto 0);
    signal player_y   : std_logic_vector(9 downto 0);
    signal fim        : boolean   := false;

    function int(v : std_logic_vector) return integer is
    begin
        return to_integer(unsigned(v));
    end function;

begin
    -- Instanciação do módulo de movimento (UUT)
    uut: entity work.modulo_movimento
        port map (
            clk        => clk,
            reset      => reset,
            frame_tick => frame_tick,
            decb_limpo => decb_limpo,
            player_x   => player_x,
            player_y   => player_y
        );

    -- Gerador de clock controlado por 'fim' (encerra automaticamente a simulação)
    clk_process : process
    begin
        while not fim loop
            clk <= '0';
            wait for CLK_PERIOD / 2;
            clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    -- Processo de estímulos e verificações automáticas
    stim_proc : process
    begin
        -- 1. Reset inicial (centro da tela: X=312, Y=232)
        reset      <= '1';
        decb_limpo <= "0000";
        wait for CLK_PERIOD;
        reset      <= '0';
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT and int(player_y) = Y_INIT
            report "ERRO: posicao inicial apos reset incorreta" severity error;

        -- 2. Direita (X=316, Y=232)
        decb_limpo <= "1000";
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT + VELOCIDADE and int(player_y) = Y_INIT
            report "ERRO: movimento para direita falhou" severity error;

        -- 3. Esquerda (X=312, Y=232)
        decb_limpo <= "0100";
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT and int(player_y) = Y_INIT
            report "ERRO: movimento para esquerda falhou" severity error;

        -- 4. Cima (X=312, Y=228)
        decb_limpo <= "0010";
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT and int(player_y) = Y_INIT - VELOCIDADE
            report "ERRO: movimento para cima falhou" severity error;

        -- 5. Baixo (X=312, Y=232)
        decb_limpo <= "0001";
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT and int(player_y) = Y_INIT
            report "ERRO: movimento para baixo falhou" severity error;

        -- 6. Diagonal Cima + Direita (X=316, Y=228)
        decb_limpo <= "1010";
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT + VELOCIDADE and int(player_y) = Y_INIT - VELOCIDADE
            report "ERRO: movimento diagonal falhou" severity error;

        -- 7. Direcoes opostas (deve permanecer parado)
        decb_limpo <= "0011";
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT + VELOCIDADE and int(player_y) = Y_INIT - VELOCIDADE
            report "ERRO: travamento Cima+Baixo falhou" severity error;

        decb_limpo <= "1100";
        wait until rising_edge(clk);
        wait for 1 ms;
        assert int(player_x) = X_INIT + VELOCIDADE and int(player_y) = Y_INIT - VELOCIDADE
            report "ERRO: travamento Direita+Esquerda falhou" severity error;

        -- 8. Limite superior (HUD): trava em Y = HUD_HEIGHT (32)
        decb_limpo <= "0010";
        for f in 1 to 100 loop
            wait until rising_edge(clk);
            wait for 1 ms;
            assert int(player_y) >= Y_MIN
                report "ERRO: jogador invadiu a faixa do HUD (Y=" &
                       integer'image(int(player_y)) & ")" severity error;
        end loop;
        assert int(player_y) = Y_MIN
            report "ERRO: jogador nao parou exatamente na borda do HUD (Y=" &
                   integer'image(int(player_y)) & ", esperado " &
                   integer'image(Y_MIN) & ")" severity error;

        -- 9. Limites esquerdo, direito e inferior
        decb_limpo <= "0100"; -- Esquerda até o fim
        for f in 1 to 100 loop
            wait until rising_edge(clk);
        end loop;
        wait for 1 ms;
        assert int(player_x) = X_MIN
            report "ERRO: limite esquerdo incorreto" severity error;

        decb_limpo <= "1001"; -- Diagonal Baixo + Direita até o canto inferior direito
        for f in 1 to 200 loop
            wait until rising_edge(clk);
        end loop;
        wait for 1 ms;
        assert int(player_x) = X_MAX and int(player_y) = Y_MAX
            report "ERRO: limite inferior direito incorreto" severity error;

        report "Testbench do modulo de movimento finalizado com sucesso." severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
