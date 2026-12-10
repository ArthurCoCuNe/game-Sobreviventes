library ieee;
use ieee.std_logic_1164.all;
use work.game_package.all;

entity main is
    port (
        Clock  : in  std_logic;
        Reset  : in  std_logic;
        decb   : in  std_logic_vector(3 downto 0); -- Direita, Esquerda, Cima, Baixo
        h_sync : out std_logic;
        v_sync : out std_logic;
        -- DAC VGA de 12 bits da placa (4 bits por canal, bit 3 = mais significativo)
        VGA_R  : out std_logic_vector(3 downto 0);
        VGA_G  : out std_logic_vector(3 downto 0);
        VGA_B  : out std_logic_vector(3 downto 0)
    );
end main;

architecture estrutural of main is

    -- Sinais internos de temporização e controle VGA
    signal tick_rate  : std_logic;
    signal frame_tick : std_logic;
    signal video_on   : std_logic;
    signal pixel_x    : std_logic_vector(9 downto 0);
    signal pixel_y    : std_logic_vector(9 downto 0);

    -- Sinal dos botões filtrado pelo debouncer
    signal decb_limpo : std_logic_vector(3 downto 0);

    -- Sinais de controle da FSM principal
    signal jogo_ativo : std_logic;
    signal game_tick  : std_logic;

    -- Sinais de posição do jogador vindos do modulo_movimento
    signal player_x   : std_logic_vector(9 downto 0);
    signal player_y   : std_logic_vector(9 downto 0);

    -- Sinais das moedas e do placar
    signal coins_active : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal coins_x      : array_coord_itens;
    signal coins_y      : array_coord_itens;
    signal score_bcd    : std_logic_vector(4*SCORE_DIGITS-1 downto 0);
    signal score_on     : std_logic;

    -- Sinais dos inimigos
    signal enemies_active : std_logic_vector(NUM_INIMIGOS-1 downto 0);
    signal enemies_x      : array_coord_inim;
    signal enemies_y      : array_coord_inim;
    signal coins_kill     : std_logic_vector(NUM_ITEMS-1 downto 0);
    signal player_hit     : std_logic;

    -- Cor de 3 bits (1 por canal) gerada pelo gerador gráfico
    signal rgb : std_logic_vector(2 downto 0);

begin

    -- 1. Divisor de Clock (50 MHz -> pulso de 25 MHz)
    inst_clock_div: entity work.clock_div
        port map (
            Clock     => Clock,
            Reset     => Reset,
            tick_rate => tick_rate
        );

    -- 2. Sincronizador VGA (640x480 @ 60Hz)
    inst_vga_sync: entity work.vga_sync
        port map (
            Clock      => Clock,
            Reset      => Reset,
            tick_rate  => tick_rate,
            h_sync     => h_sync,
            v_sync     => v_sync,
            pixel_x    => pixel_x,
            pixel_y    => pixel_y,
            video_on   => video_on,
            frame_tick => frame_tick
        );

    -- 3. Debouncer para os 4 botões direcionais
    inst_debouncer: entity work.debouncer
        generic map (
            CLK_FREQ_HZ => 50_000_000,
            DEBOUNCE_MS => 20,
            N           => 4
        )
        port map (
            clk        => Clock,
            reset      => Reset,
            decb       => decb,
            decb_limpo => decb_limpo
        );

    -- 4. Máquina de Estados Principal (ST_INICIO, ST_JOGANDO, ST_GAME_OVER, ST_WIN)
    inst_fsm: entity work.modulo_fsm
        port map (
            clk          => Clock,
            reset        => '0',
            frame_tick   => frame_tick,
            btn_reset    => Reset,
            score_bcd    => score_bcd,
            player_hit   => player_hit,
            -- Desconectados até a integração das telas, vidas e piscada no gerador_grafico
            estado_atual => open,
            jogo_ativo   => jogo_ativo,
            lives        => open,
            player_state => open
        );

    -- Habilita os módulos de física (60 Hz) apenas durante ST_JOGANDO
    game_tick <= frame_tick and jogo_ativo;

    -- 5. Módulo de Movimento (Física do MVP)
    inst_movimento: entity work.modulo_movimento
        port map (
            clk        => Clock,
            reset      => Reset,
            frame_tick => game_tick,
            decb_limpo => decb_limpo,
            player_x   => player_x,
            player_y   => player_y
        );

    -- 6. Módulo de Moedas (nascimento periódico, coleta e pontuação)
    inst_moedas: entity work.modulo_moedas
        port map (
            clk          => Clock,
            reset        => Reset,
            frame_tick   => game_tick,
            player_x     => player_x,
            player_y     => player_y,
            coins_kill   => coins_kill,
            coins_active => coins_active,
            coins_x      => coins_x,
            coins_y      => coins_y,
            score_bcd    => score_bcd
        );

    -- 7. Módulo de Inimigos (perseguição e colisões com inimigos, moedas e jogador)
    inst_inimigos: entity work.modulo_inimigos
        port map (
            clk            => Clock,
            reset          => Reset,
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

    -- 8. Placar em 7 segmentos (canto superior esquerdo)
    inst_placar: entity work.modulo_placar
        port map (
            pixel_x   => pixel_x,
            pixel_y   => pixel_y,
            score_bcd => score_bcd,
            score_on  => score_on
        );

    -- 9. Gerador Gráfico (fundo + HUD + moedas + jogador + inimigos + placar)
    inst_gerador_grafico: entity work.gerador_grafico
        port map (
            video_on       => video_on,
            pixel_x        => pixel_x,
            pixel_y        => pixel_y,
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

    -- 10. Extensão de sinal 3 bits -> 12 bits
    -- Cada canal continua ligado/desligado (8 cores), mas agora aciona os 4
    -- resistores do DAC da placa: '1' vira "1111" (intensidade máxima) em vez
    -- de usar só o bit mais significativo (que dava cerca de metade do brilho).
    VGA_R <= (others => rgb(2));
    VGA_G <= (others => rgb(1));
    VGA_B <= (others => rgb(0));

end estrutural;