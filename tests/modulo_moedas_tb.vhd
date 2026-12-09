library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all;

entity modulo_moedas_tb is
end entity modulo_moedas_tb;

architecture sim of modulo_moedas_tb is
    constant T_CLK  : time    := 20 ns; -- 50 MHz
    constant SPAWN  : integer := 3;     -- Intervalo reduzido para simular rápido

    signal clk          : std_logic := '0';
    signal reset        : std_logic := '1';
    signal frame_tick   : std_logic := '0';
    signal player_x     : std_logic_vector(9 downto 0) := (others => '0');
    signal player_y     : std_logic_vector(9 downto 0) := (others => '0');
    signal coins_kill   : std_logic_vector(NUM_ITEMS-1 downto 0) := (others => '0');
    signal coins_active : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal coins_x      : array_coord_itens;
    signal coins_y      : array_coord_itens;
    signal score_bcd    : std_logic_vector(4*SCORE_DIGITS-1 downto 0);

    signal fim : boolean := false;

    function qtd_ativas(v : std_logic_vector) return integer is
        variable n : integer := 0;
    begin
        for i in v'range loop
            if v(i) = '1' then n := n + 1; end if;
        end loop;
        return n;
    end function;
begin

    clk <= not clk after T_CLK / 2 when not fim;

    uut : entity work.modulo_moedas
        generic map (SPAWN_FRAMES => SPAWN)
        port map (
            clk          => clk,
            reset        => reset,
            frame_tick   => frame_tick,
            player_x     => player_x,
            player_y     => player_y,
            coins_kill   => coins_kill,
            coins_active => coins_active,
            coins_x      => coins_x,
            coins_y      => coins_y,
            score_bcd    => score_bcd
        );

    estimulos : process
        -- Gera um pulso de frame_tick (1 ciclo) e espera estabilizar
        procedure frame is
        begin
            wait until rising_edge(clk);
            frame_tick <= '1';
            wait until rising_edge(clk);
            frame_tick <= '0';
            -- alguns ciclos entre frames para o LFSR variar
            for k in 0 to 6 loop
                wait until rising_edge(clk);
            end loop;
        end procedure;

        -- Confere se todas as moedas ativas estão dentro da área jogável
        procedure checar_limites is
            variable cx, cy : integer;
        begin
            for i in 0 to NUM_ITEMS-1 loop
                if coins_active(i) = '1' then
                    cx := to_integer(unsigned(coins_x(i)));
                    cy := to_integer(unsigned(coins_y(i)));
                    assert cx >= 0 and cx + COIN_SIZE <= 640
                        report "ERRO: moeda " & integer'image(i) & " fora da tela em X = " & integer'image(cx)
                        severity error;
                    assert cy >= HUD_HEIGHT and cy + COIN_SIZE <= 480
                        report "ERRO: moeda " & integer'image(i) & " fora da area jogavel em Y = " & integer'image(cy)
                        severity error;
                end if;
            end loop;
        end procedure;

        -- Confere se nenhuma moeda ativa está sobreposta ou mais próxima que COIN_MIN_DIST
        procedure checar_distancias is
            variable x1, y1, x2, y2 : integer;
        begin
            for i in 0 to NUM_ITEMS-1 loop
                if coins_active(i) = '1' then
                    x1 := to_integer(unsigned(coins_x(i)));
                    y1 := to_integer(unsigned(coins_y(i)));
                    for j in i+1 to NUM_ITEMS-1 loop
                        if coins_active(j) = '1' then
                            x2 := to_integer(unsigned(coins_x(j)));
                            y2 := to_integer(unsigned(coins_y(j)));
                            assert (abs(x1 - x2) >= COIN_MIN_DIST) or (abs(y1 - y2) >= COIN_MIN_DIST)
                                report "ERRO: moedas " & integer'image(i) & " e " & integer'image(j) &
                                       " estao muito proximas ou sobrepostas! Pos1=(" &
                                       integer'image(x1) & "," & integer'image(y1) & ") Pos2=(" &
                                       integer'image(x2) & "," & integer'image(y2) & ")"
                                severity error;
                        end if;
                    end loop;
                end if;
            end loop;
        end procedure;

        variable salvo_x : array_coord_itens;
        variable salvo_y : array_coord_itens;
        variable alvo    : integer;
    begin
        -- Jogador estacionado em (0,0): dentro do HUD, nunca encosta em moedas
        wait for 5 * T_CLK;
        reset <= '0';
        wait until rising_edge(clk);

        assert qtd_ativas(coins_active) = 0 report "ERRO: moedas ativas apos reset" severity error;
        assert score_bcd = x"0000"           report "ERRO: placar nao zerou no reset" severity error;

        -- 1) Nascimento periódico: aguarda as 4 moedas nascerem
        for n in 1 to NUM_ITEMS loop
            while qtd_ativas(coins_active) < n loop
                frame;
                checar_limites;
                checar_distancias;
            end loop;
        end loop;

        assert qtd_ativas(coins_active) = NUM_ITEMS
            report "ERRO: esperado 4 moedas ativas" severity error;

        -- 2) Teste de persistência de posições (especialmente a 4ª moeda):
        --    Salva as coordenadas das 4 moedas ativas e roda múltiplos ciclos
        for i in 0 to NUM_ITEMS-1 loop
            salvo_x(i) := coins_x(i);
            salvo_y(i) := coins_y(i);
        end loop;

        for f in 1 to 10 * SPAWN loop
            frame;
            checar_limites;
            checar_distancias;
            -- Garante que NENHUMA moeda (em especial a quarta moeda, indice 3)
            -- troca de posicao enquanto nao for coletada!
            for i in 0 to NUM_ITEMS-1 loop
                assert coins_x(i) = salvo_x(i) and coins_y(i) = salvo_y(i)
                    report "ERRO: moeda " & integer'image(i) & " teve sua posicao alterada sem ter sido coletada!"
                    severity error;
            end loop;
        end loop;

        assert qtd_ativas(coins_active) = NUM_ITEMS
            report "ERRO: numero de moedas mudou durante espera" severity error;
        assert score_bcd = x"0000"
            report "ERRO: placar mudou sem coleta" severity error;

        -- 3) Coleta FORA DE ORDEM: coleta especificamente a moeda 2
        player_x <= coins_x(2);
        player_y <= coins_y(2);
        frame;
        player_x <= (others => '0');
        player_y <= (others => '0');

        wait until rising_edge(clk); -- espera processo do placar computar
        assert coins_active(2) = '0' report "ERRO: moeda 2 coletada continuou ativa" severity error;
        assert coins_active(0) = '1' and coins_active(1) = '1' and coins_active(3) = '1'
            report "ERRO: moedas nao-coletadas foram desativadas incorretamente" severity error;

        -- As moedas 0, 1 e 3 devem continuar exatamente nas posicoes anteriores
        assert coins_x(0) = salvo_x(0) and coins_y(0) = salvo_y(0) report "ERRO: moeda 0 mudou" severity error;
        assert coins_x(1) = salvo_x(1) and coins_y(1) = salvo_y(1) report "ERRO: moeda 1 mudou" severity error;
        assert coins_x(3) = salvo_x(3) and coins_y(3) = salvo_y(3) report "ERRO: moeda 3 mudou" severity error;
        assert score_bcd = x"0001"   report "ERRO: placar deveria ser 0001" severity error;

        -- Aguarda o spawn da moeda repositora no slot 2
        while coins_active(2) = '0' loop
            frame;
            checar_limites;
            checar_distancias;
        end loop;

        -- Confere que agora as 4 estão novamente ativas e sem sobreposição
        assert qtd_ativas(coins_active) = 4 report "ERRO: slot 2 nao foi reposto" severity error;
        checar_distancias;

        -- 3b) Moeda destruida por inimigo (coins_kill): some SEM pontuar
        wait until rising_edge(clk);
        coins_kill(1) <= '1';
        wait until rising_edge(clk);
        coins_kill(1) <= '0';
        wait until rising_edge(clk);
        assert coins_active(1) = '0'
            report "ERRO: moeda 1 nao sumiu com coins_kill" severity error;
        assert coins_active(0) = '1' and coins_active(2) = '1' and coins_active(3) = '1'
            report "ERRO: coins_kill desativou moedas erradas" severity error;
        assert score_bcd = x"0001"
            report "ERRO: moeda destruida por inimigo nao pode pontuar" severity error;

        -- O slot 1 deve ser reposto normalmente
        while coins_active(1) = '0' loop
            frame;
            checar_limites;
            checar_distancias;
        end loop;

        -- 4) Coleta de todas as moedas até 12 pontos (testa o BCD e dezenas)
        for p in 2 to 12 loop
            while qtd_ativas(coins_active) = 0 loop
                frame;
            end loop;
            alvo := 0;
            for i in NUM_ITEMS-1 downto 0 loop
                if coins_active(i) = '1' then alvo := i; end if;
            end loop;
            player_x <= coins_x(alvo);
            player_y <= coins_y(alvo);
            frame;
            player_x <= (others => '0');
            player_y <= (others => '0');
            wait until rising_edge(clk);
            checar_limites;
            checar_distancias;
        end loop;

        assert score_bcd = x"0012"
            report "ERRO: placar deveria ser 0012 (BCD)" severity error;

        -- 5) Reset zera tudo
        reset <= '1';
        wait for 2 * T_CLK;
        reset <= '0';
        wait until rising_edge(clk);
        assert score_bcd = x"0000" and qtd_ativas(coins_active) = 0
            report "ERRO: reset nao limpou moedas/placar" severity error;

        report "Testbench do modulo de moedas finalizado com sucesso." severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
