library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all;

entity gerador_grafico_tb is
end entity gerador_grafico_tb;

architecture sim of gerador_grafico_tb is
    constant CLK_PERIOD : time := 20 ns;

    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal frame_tick     : std_logic := '0';
    signal video_on       : std_logic := '1';
    signal pixel_x        : std_logic_vector(9 downto 0) := (others => '0');
    signal pixel_y        : std_logic_vector(9 downto 0) := (others => '0');
    signal estado_atual   : estado_jogo := ST_JOGANDO;
    signal lives          : std_logic_vector(2 downto 0) := "101"; -- 5 vidas iniciais
    signal player_state   : std_logic_vector(1 downto 0) := PLAYER_NORMAL;
    signal player_x       : std_logic_vector(9 downto 0) := (others => '0');
    signal player_y       : std_logic_vector(9 downto 0) := (others => '0');
    signal coins_active   : std_logic_vector(NUM_ITEMS-1 downto 0) := (others => '0');
    signal coins_x        : array_coord_itens := (others => (others => '0'));
    signal coins_y        : array_coord_itens := (others => (others => '0'));
    signal enemies_active : std_logic_vector(NUM_INIMIGOS-1 downto 0) := (others => '0');
    signal enemies_x      : array_coord_inim := (others => (others => '0'));
    signal enemies_y      : array_coord_inim := (others => (others => '0'));
    signal score_on       : std_logic := '0';
    signal rgb            : std_logic_vector(11 downto 0);

    signal sim_terminada  : boolean := false;

    -- Paleta 12 bits esperada (deve coincidir com gerador_grafico.vhd)
    constant COR_PRETO         : std_logic_vector(11 downto 0) := x"000";
    constant COR_FUNDO         : std_logic_vector(11 downto 0) := x"002";
    constant COR_HUD_LINHA     : std_logic_vector(11 downto 0) := x"26F";
    constant COR_JOGADOR       : std_logic_vector(11 downto 0) := x"2EF";
    constant COR_JOGADOR_DANO  : std_logic_vector(11 downto 0) := x"F51";
    constant COR_MOEDA         : std_logic_vector(11 downto 0) := x"FD0";
    constant COR_INIMIGO       : std_logic_vector(11 downto 0) := x"E22";
    constant COR_PLACAR        : std_logic_vector(11 downto 0) := x"FFF";
    constant COR_VIDA          : std_logic_vector(11 downto 0) := x"F14";
    constant COR_TITULO_INICIO : std_logic_vector(11 downto 0) := x"3EF";
    constant COR_TEXTO_GO      : std_logic_vector(11 downto 0) := x"F22";
    constant COR_TEXTO_WIN     : std_logic_vector(11 downto 0) := x"3F5";

    -- Geometria dos coracoes no HUD (espelha gerador_grafico.vhd)
    constant HEART_X0    : integer := 512;
    constant HEART_Y0    : integer := 5;
    constant HEART_PITCH : integer := 24;

    -- Geometria das telas de texto (espelha gerador_grafico.vhd)
    constant TEXT_Y0     : integer := 228;
    constant START_X0    : integer := 172;
    constant GAMEOVER_X0 : integer := 44;
    constant WIN_X0      : integer := 236;

begin

    uut : entity work.gerador_grafico
        port map (
            clk            => clk,
            reset          => reset,
            frame_tick     => frame_tick,
            video_on       => video_on,
            pixel_x        => pixel_x,
            pixel_y        => pixel_y,
            estado_atual   => estado_atual,
            lives          => lives,
            player_state   => player_state,
            player_x       => player_x,
            player_y       => player_y,
            coins_active   => coins_active,
            coins_x        => coins_x,
            coins_y        => coins_y,
            enemies_active => enemies_active,
            enemies_x      => enemies_x,
            enemies_y      => enemies_y,
            score_on       => score_on,
            rgb            => rgb
        );

    clk_proc : process
    begin
        while not sim_terminada loop
            clk <= '0';
            wait for CLK_PERIOD / 2;
            clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    estimulos : process
        procedure checar (
            px, py    : natural;
            von       : std_logic;
            esperado  : std_logic_vector(11 downto 0);
            descricao : string
        ) is
        begin
            pixel_x  <= std_logic_vector(to_unsigned(px, 10));
            pixel_y  <= std_logic_vector(to_unsigned(py, 10));
            video_on <= von;
            wait for CLK_PERIOD;
            assert rgb = esperado
                report "ERRO [" & descricao & "] em (" &
                       integer'image(px) & "," & integer'image(py) &
                       ") esperado=0x" &
                       integer'image(to_integer(unsigned(esperado))) &
                       " obtido=0x" &
                       integer'image(to_integer(unsigned(rgb)))
                severity error;
        end procedure;

        procedure pulsar_frame (n : positive) is
        begin
            for k in 1 to n loop
                wait until falling_edge(clk);
                frame_tick <= '1';
                wait until rising_edge(clk);
                wait until falling_edge(clk);
                frame_tick <= '0';
            end loop;
            wait for CLK_PERIOD;
        end procedure;

        variable cor_esp : std_logic_vector(11 downto 0);
    begin
        -- =====================================================================
        -- 0. Reset inicial
        -- =====================================================================
        reset        <= '1';
        estado_atual <= ST_JOGANDO;
        lives        <= std_logic_vector(to_unsigned(VIDAS_INICIAIS, 3));
        player_state <= PLAYER_NORMAL;
        player_x     <= std_logic_vector(to_unsigned(100, 10));
        player_y     <= std_logic_vector(to_unsigned(200, 10));
        wait for 2 * CLK_PERIOD;
        reset <= '0';
        wait for CLK_PERIOD;

        -- =====================================================================
        -- 1. Sprite do jogador (16x16), transparencia e blanking (video_on='0')
        -- =====================================================================
        report "Teste 1: Sprite do jogador, transparencia e blanking" severity note;
        checar(107, 200, '1', COR_JOGADOR, "bico da nave (dx=7, dy=0 -> '1')");
        checar(107, 207, '1', COR_JOGADOR, "centro da nave (dx=7, dy=7 -> '1')");
        checar(100, 209, '1', COR_JOGADOR, "ponta da asa esquerda (dx=0, dy=9 -> '1')");
        checar(100, 200, '1', COR_FUNDO,   "canto transparente da nave (dx=0, dy=0 -> '0')");
        checar(107, 204, '1', COR_FUNDO,   "cabine transparente da nave (dx=7, dy=4 -> '0')");
        checar(116, 207, '1', COR_FUNDO,   "1 px fora da caixa do jogador");
        checar(107, 207, '0', COR_PRETO,   "blanking sobre jogador deve gerar x000");

        -- Linha do HUD (y = HUD_HEIGHT-2 e HUD_HEIGHT-1)
        checar(300, HUD_HEIGHT - 2, '1', COR_HUD_LINHA, "linha do HUD (1a linha)");
        checar(300, HUD_HEIGHT - 1, '1', COR_HUD_LINHA, "linha do HUD (2a linha)");
        checar(300, HUD_HEIGHT,     '1', COR_FUNDO,     "logo abaixo da linha do HUD");
        checar(300, HUD_HEIGHT - 3, '1', COR_FUNDO,     "logo acima da linha do HUD");

        -- =====================================================================
        -- 2. Sprite da moeda (8x8) e transparencia
        -- =====================================================================
        report "Teste 2: Sprite da moeda e transparencia" severity note;
        coins_x(2)      <= std_logic_vector(to_unsigned(50, 10));
        coins_y(2)      <= std_logic_vector(to_unsigned(60, 10));
        coins_active(2) <= '1';
        wait for CLK_PERIOD;

        checar(53, 60, '1', COR_MOEDA, "borda superior da moeda (dx=3, dy=0 -> '1')");
        checar(53, 63, '1', COR_MOEDA, "miolo da moeda (dx=3, dy=3 -> '1')");
        checar(50, 60, '1', COR_FUNDO, "canto transparente da moeda (dx=0, dy=0 -> '0')");
        checar(53, 62, '1', COR_FUNDO, "detalhe transparente da moeda (dx=3, dy=2 -> '0')");
        checar(58, 63, '1', COR_FUNDO, "1 px a direita da moeda");

        coins_active(2) <= '0';
        wait for CLK_PERIOD;
        checar(53, 63, '1', COR_FUNDO, "moeda inativa nao deve aparecer");

        -- =====================================================================
        -- 3. Sprite do inimigo (14x14) e transparencia
        -- =====================================================================
        report "Teste 3: Sprite do inimigo e transparencia" severity note;
        enemies_x(3)      <= std_logic_vector(to_unsigned(400, 10));
        enemies_y(3)      <= std_logic_vector(to_unsigned(300, 10));
        enemies_active(3) <= '1';
        wait for CLK_PERIOD;

        checar(406, 306, '1', COR_INIMIGO, "corpo solido do inimigo (dx=6, dy=6 -> '1')");
        checar(404, 300, '1', COR_INIMIGO, "topo do inimigo (dx=4, dy=0 -> '1')");
        checar(400, 300, '1', COR_FUNDO,   "canto transparente do inimigo (dx=0, dy=0 -> '0')");
        checar(403, 304, '1', COR_FUNDO,   "cratera transparente do inimigo (dx=3, dy=4 -> '0')");
        checar(414, 306, '1', COR_FUNDO,   "1 px fora da caixa do inimigo");

        enemies_active(3) <= '0';
        wait for CLK_PERIOD;
        checar(406, 306, '1', COR_FUNDO, "inimigo inativo nao deve aparecer");

        -- =====================================================================
        -- 4. Prioridade de camadas e transparencia entre camadas
        --    placar > HUD vidas > inimigos > jogador > moedas > linha HUD > fundo
        -- =====================================================================
        report "Teste 4: Prioridade de camadas e transparencia sobreposta" severity note;

        -- Moeda sobre a linha do HUD (y = HUD_HEIGHT - 2 = 30)
        coins_x(1)      <= std_logic_vector(to_unsigned(200, 10));
        coins_y(1)      <= std_logic_vector(to_unsigned(HUD_HEIGHT - 4, 10)); -- y=28..35
        coins_active(1) <= '1';
        wait for CLK_PERIOD;
        -- Em (201, 30): moeda tem dx=1, dy=2 -> '1' sobre a linha do HUD
        checar(201, HUD_HEIGHT - 2, '1', COR_MOEDA, "moeda vence linha do HUD");
        -- Em (203, 30): moeda tem dx=3, dy=2 -> '0' (transparente) revela linha do HUD!
        checar(203, HUD_HEIGHT - 2, '1', COR_HUD_LINHA, "transparencia da moeda revela linha do HUD");
        coins_active(1) <= '0';

        -- Sobreposicao moeda + jogador + inimigo em (100, 200)
        coins_x(0)        <= std_logic_vector(to_unsigned(100, 10));
        coins_y(0)        <= std_logic_vector(to_unsigned(200, 10));
        coins_active(0)   <= '1';
        enemies_x(1)      <= std_logic_vector(to_unsigned(100, 10));
        enemies_y(1)      <= std_logic_vector(to_unsigned(200, 10));
        enemies_active(1) <= '1';
        wait for CLK_PERIOD;

        -- (103, 200): inimigo(3,0)='0', jogador(3,0)='0', moeda(3,0)='1' -> revela moeda!
        checar(103, 200, '1', COR_MOEDA, "transparencia de inimigo e jogador revela moeda");
        -- (107, 207): inimigo(7,7)='0' (centro vazado), jogador(7,7)='1' -> revela jogador!
        checar(107, 207, '1', COR_JOGADOR, "transparencia do inimigo revela jogador");
        -- (106, 206): inimigo(6,6)='1', jogador(6,6)='1' -> inimigo vence jogador!
        checar(106, 206, '1', COR_INIMIGO, "inimigo vence jogador em pixel solido");

        -- Jogador vence moeda quando inimigo nao ocupa o pixel
        enemies_active(1) <= '0';
        wait for CLK_PERIOD;
        -- (106, 206): jogador(6,6)='1', moeda(6,6)='1' -> jogador vence moeda!
        checar(106, 206, '1', COR_JOGADOR, "jogador vence moeda em pixel solido");
        coins_active(0) <= '0';

        -- HUD de vidas vence inimigo; Placar vence HUD de vidas; Blanking vence Placar
        enemies_x(0)      <= std_logic_vector(to_unsigned(HEART_X0, 10));
        enemies_y(0)      <= std_logic_vector(to_unsigned(HEART_Y0 + 2, 10));
        enemies_active(0) <= '1';
        lives             <= "011"; -- 3 vidas
        wait for CLK_PERIOD;
        -- Pixel (HEART_X0+6, HEART_Y0+8): coracao 0 (bx=3, by=4 -> '1'), inimigo (dx=6, dy=6 -> '1')
        checar(HEART_X0 + 6, HEART_Y0 + 8, '1', COR_VIDA, "HUD de vidas vence inimigo");

        score_on <= '1';
        checar(HEART_X0 + 6, HEART_Y0 + 8, '1', COR_PLACAR, "placar vence HUD de vidas e inimigo");
        checar(HEART_X0 + 6, HEART_Y0 + 8, '0', COR_PRETO,  "blanking vence placar");
        score_on          <= '0';
        enemies_active(0) <= '0';
        wait for CLK_PERIOD;

        -- =====================================================================
        -- 5. HUD de vidas para lives = 5, 4, 3, 2, 1 e 0
        -- =====================================================================
        report "Teste 5: HUD de vidas (0 a VIDAS_INICIAIS coracoes)" severity note;
        -- Canto transparente do coracao 0 (bx=0, by=0 -> '0')
        lives <= "101";
        wait for CLK_PERIOD;
        checar(HEART_X0, HEART_Y0, '1', COR_FUNDO, "canto transparente do coracao 0");

        for v in VIDAS_INICIAIS downto 0 loop
            lives <= std_logic_vector(to_unsigned(v, 3));
            wait for CLK_PERIOD;
            for i in 0 to VIDAS_INICIAIS-1 loop
                if i < v then
                    cor_esp := COR_VIDA;
                else
                    cor_esp := COR_FUNDO;
                end if;
                checar(HEART_X0 + i * HEART_PITCH + 6, HEART_Y0 + 8, '1', cor_esp,
                       "coracao " & integer'image(i) & " com lives=" & integer'image(v));
            end loop;
        end loop;

        -- =====================================================================
        -- 6. Feedback visual: invencibilidade (piscar) e dano/explosao
        -- =====================================================================
        report "Teste 6: Piscar de invencibilidade e feedback de dano" severity note;
        lives        <= "011";
        player_state <= PLAYER_INVENCIVEL;
        wait for CLK_PERIOD;

        -- Frames 0..3 (blink_cnt(2) = '0'): jogador visivel
        checar(107, 207, '1', COR_JOGADOR, "invencivel frame 0 -> visivel");
        pulsar_frame(3);
        checar(107, 207, '1', COR_JOGADOR, "invencivel frame 3 -> ainda visivel");

        -- Frame 4..7 (blink_cnt(2) = '1'): jogador pisca (oculto -> revela fundo)
        pulsar_frame(1);
        checar(107, 207, '1', COR_FUNDO,   "invencivel frame 4 -> oculto (piscada)");
        pulsar_frame(3);
        checar(107, 207, '1', COR_FUNDO,   "invencivel frame 7 -> ainda oculto");

        -- Frame 8 (blink_cnt(2) volta para '0'): jogador reaparece
        pulsar_frame(1);
        checar(107, 207, '1', COR_JOGADOR, "invencivel frame 8 -> visivel novamente");

        -- Estado de dano/explosao (PLAYER_MORTO = "10")
        player_state <= PLAYER_MORTO;
        wait for CLK_PERIOD;
        checar(107, 207, '1', COR_JOGADOR_DANO, "dano/explosao pinta sprite em cor de destaque");
        checar(100, 200, '1', COR_FUNDO,        "dano/explosao mantem transparencia do sprite");
        player_state <= PLAYER_NORMAL;
        wait for CLK_PERIOD;

        -- =====================================================================
        -- 7. Telas da FSM: ST_INICIO, ST_GAME_OVER e ST_WIN
        -- =====================================================================
        report "Teste 7: Telas da FSM (INICIO, GAME_OVER e WIN)" severity note;

        -- 7a. ST_INICIO ("START")
        estado_atual <= ST_INICIO;
        score_on     <= '1'; -- Nao deve aparecer na tela inicial limpa
        wait for CLK_PERIOD;
        checar(START_X0 + 8,          TEXT_Y0, '1', COR_TITULO_INICIO, "ST_INICIO letra 'S' acesa");
        checar(START_X0,              TEXT_Y0, '1', COR_FUNDO,         "ST_INICIO letra 'S' fundo");
        checar(START_X0 + 4 * 64 + 16, TEXT_Y0, '1', COR_TITULO_INICIO, "ST_INICIO letra 'T' final acesa");
        checar(107,                   207,     '1', COR_FUNDO,         "ST_INICIO oculta sprites e placar");
        checar(START_X0 + 8,          TEXT_Y0, '0', COR_PRETO,         "ST_INICIO blanking gera x000");
        score_on <= '0';

        -- 7b. ST_GAME_OVER ("GAME OVER" + placar visivel no HUD)
        estado_atual <= ST_GAME_OVER;
        lives        <= "000";
        wait for CLK_PERIOD;
        checar(GAMEOVER_X0 + 8,           TEXT_Y0, '1', COR_TEXTO_GO,  "ST_GAME_OVER letra 'G' acesa");
        checar(GAMEOVER_X0 + 4 * 64 + 16, TEXT_Y0, '1', COR_FUNDO,     "ST_GAME_OVER espaco entre palavras");
        checar(GAMEOVER_X0 + 8 * 64,      TEXT_Y0, '1', COR_TEXTO_GO,  "ST_GAME_OVER letra 'R' final acesa");
        checar(300, HUD_HEIGHT - 2,       '1', COR_HUD_LINHA,          "ST_GAME_OVER mantem linha do HUD");
        checar(107, 207,                  '1', COR_FUNDO,              "ST_GAME_OVER oculta sprites do jogo");
        score_on <= '1';
        checar(12, 10, '1', COR_PLACAR, "ST_GAME_OVER mantem placar final visivel");
        score_on <= '0';

        -- 7c. ST_WIN ("WIN" + placar e vidas restantes visiveis no HUD)
        estado_atual <= ST_WIN;
        lives        <= "011"; -- 3 vidas restantes ao vencer
        wait for CLK_PERIOD;
        checar(WIN_X0,               TEXT_Y0, '1', COR_TEXTO_WIN, "ST_WIN letra 'W' acesa");
        checar(WIN_X0 + 64 + 16,     TEXT_Y0, '1', COR_TEXTO_WIN, "ST_WIN letra 'I' acesa");
        checar(WIN_X0 + 2 * 64 + 32, TEXT_Y0, '1', COR_TEXTO_WIN, "ST_WIN letra 'N' acesa");
        checar(WIN_X0 + 8,           TEXT_Y0, '1', COR_FUNDO,     "ST_WIN espaco interno do 'W'");
        checar(HEART_X0 + 6, HEART_Y0 + 8, '1', COR_VIDA,         "ST_WIN mantem vidas restantes visiveis");
        checar(300, HUD_HEIGHT - 2,  '1', COR_HUD_LINHA,          "ST_WIN mantem linha do HUD");
        score_on <= '1';
        checar(12, 10, '1', COR_PLACAR, "ST_WIN mantem placar final visivel");
        checar(WIN_X0, TEXT_Y0, '0', COR_PRETO, "ST_WIN blanking gera x000");
        score_on <= '0';

        report "SUCESSO: todos os testes do gerador_grafico passaram sem erros!" severity note;
        sim_terminada <= true;
        wait;
    end process;

end architecture sim;
