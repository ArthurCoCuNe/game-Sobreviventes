library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all; -- PLAYER_SIZE, COIN_SIZE, ENEMY_SIZE, HUD_HEIGHT, VIDAS_INICIAIS, estado_jogo, PLAYER_*

entity gerador_grafico is
    port (
        clk            : in  std_logic;
        reset          : in  std_logic;
        frame_tick     : in  std_logic; -- Pulso de 60 Hz vindo do vga_sync
        video_on       : in  std_logic;
        pixel_x        : in  std_logic_vector(9 downto 0);
        pixel_y        : in  std_logic_vector(9 downto 0);
        -- Estado global e jogador (vindos de modulo_fsm e modulo_movimento)
        estado_atual   : in  estado_jogo;
        lives          : in  std_logic_vector(2 downto 0);
        player_state   : in  std_logic_vector(1 downto 0);
        player_x       : in  std_logic_vector(9 downto 0);
        player_y       : in  std_logic_vector(9 downto 0);
        -- Moedas (vindas do modulo_moedas)
        coins_active   : in  std_logic_vector(NUM_ITEMS-1 downto 0);
        coins_x        : in  array_coord_itens;
        coins_y        : in  array_coord_itens;
        -- Inimigos (vindos do modulo_inimigos)
        enemies_active : in  std_logic_vector(NUM_INIMIGOS-1 downto 0);
        enemies_x      : in  array_coord_inim;
        enemies_y      : in  array_coord_inim;
        -- Pixel pertence ao placar (vindo do modulo_placar)
        score_on       : in  std_logic;
        -- Saida VGA 12 bits (4 bits por canal: 11..8=R, 7..4=G, 3..0=B)
        rgb            : out std_logic_vector(11 downto 0)
    );
end gerador_grafico;

architecture rtl of gerador_grafico is

    -- =========================================================================
    -- Paleta de cores 12 bits (R=11..8, G=7..4, B=3..0)
    -- =========================================================================
    constant COR_PRETO         : std_logic_vector(11 downto 0) := x"000"; -- Blanking obrigatorio
    constant COR_FUNDO         : std_logic_vector(11 downto 0) := x"002"; -- Azul-escuro espacial
    constant COR_HUD_LINHA     : std_logic_vector(11 downto 0) := x"26F"; -- Azul brilhante (divisor HUD)
    constant COR_JOGADOR       : std_logic_vector(11 downto 0) := x"2EF"; -- Ciano espacial (nave)
    constant COR_JOGADOR_DANO  : std_logic_vector(11 downto 0) := x"F51"; -- Laranja-vermelho (dano/explosao)
    constant COR_MOEDA         : std_logic_vector(11 downto 0) := x"FD0"; -- Amarelo-ouro (moeda)
    constant COR_INIMIGO       : std_logic_vector(11 downto 0) := x"E22"; -- Vermelho intenso (asteroide)
    constant COR_PLACAR        : std_logic_vector(11 downto 0) := x"FFF"; -- Branco (placar 7-seg)
    constant COR_VIDA          : std_logic_vector(11 downto 0) := x"F14"; -- Vermelho-rubi (coracoes)
    constant COR_TITULO_INICIO : std_logic_vector(11 downto 0) := x"3EF"; -- Ciano vibrante ("START")
    constant COR_TEXTO_GO      : std_logic_vector(11 downto 0) := x"F22"; -- Vermelho vivo ("GAME OVER")
    constant COR_TEXTO_WIN     : std_logic_vector(11 downto 0) := x"3F5"; -- Verde-esmeralda ("WIN")

    -- Linha horizontal de 2 px na base da faixa do HUD
    constant HUD_LINHA_Y : integer := HUD_HEIGHT - 2;

    -- =========================================================================
    -- ROMs de Sprites (bit '1' = pixel desenhado, bit '0' = transparente)
    -- Indice de coluna (0 to N-1) mantem a orientacao visual esquerda->direita
    -- =========================================================================
    type sprite_player_t is array (0 to PLAYER_SIZE-1) of std_logic_vector(0 to PLAYER_SIZE-1);
    type sprite_coin_t   is array (0 to COIN_SIZE-1)   of std_logic_vector(0 to COIN_SIZE-1);
    type sprite_enemy_t  is array (0 to ENEMY_SIZE-1)  of std_logic_vector(0 to ENEMY_SIZE-1);

    -- Jogador 16x16: nave espacial com cabine vazada, asas e propulsores
    constant SPRITE_JOGADOR : sprite_player_t := (
        0  => "0000000110000000",
        1  => "0000001111000000",
        2  => "0000011111100000",
        3  => "0000011111100000",
        4  => "0000111001110000",
        5  => "0000111001110000",
        6  => "0001111111111000",
        7  => "0011111111111100",
        8  => "0111111111111110",
        9  => "1111111111111111",
        10 => "1111011111101111",
        11 => "1110011111100111",
        12 => "1100011111100011",
        13 => "1000001111000001",
        14 => "0000011001100000",
        15 => "0000010000100000"
    );

    -- Moeda 8x8: moeda arredondada com brilho interno
    constant SPRITE_MOEDA : sprite_coin_t := (
        0 => "00111100",
        1 => "01111110",
        2 => "11100111",
        3 => "11011011",
        4 => "11011011",
        5 => "11100111",
        6 => "01111110",
        7 => "00111100"
    );

    -- Inimigo 14x14: asteroide/ameaca espacial com contorno irregular e crateras
    constant SPRITE_INIMIGO : sprite_enemy_t := (
        0  => "00001111100000",
        1  => "00111111111000",
        2  => "01111111111100",
        3  => "01111111111110",
        4  => "11100111100110",
        5  => "11100111100111",
        6  => "11111111111111",
        7  => "11111100111111",
        8  => "11111111111111",
        9  => "01110111101110",
        10 => "01111000011110",
        11 => "00111111111100",
        12 => "00011111111000",
        13 => "00000111100000"
    );

    -- =========================================================================
    -- HUD de Vidas: ate VIDAS_INICIAIS (5) coracoes no canto superior direito
    -- Bitmap base 10x10 escalado em 2x (20x20 px na tela) sem divisao/modulo
    -- Posicao: X = 512..627 (bem a direita do placar, que termina em X = 83)
    --          Y = 5..24    (centralizado na faixa HUD_HEIGHT = 32, acima da linha)
    -- =========================================================================
    constant HEART_BMP_SIZE : integer := 10;
    constant HEART_DRAW_SZ  : integer := 20; -- Escala 2x (deslocamento de 1 bit)
    constant HEART_PITCH    : integer := 24; -- 20 px de icone + 4 px de espaco
    constant HEART_X0       : integer := 512;
    constant HEART_Y0       : integer := 5;

    type sprite_heart_t is array (0 to HEART_BMP_SIZE-1) of std_logic_vector(0 to HEART_BMP_SIZE-1);

    constant SPRITE_CORACAO : sprite_heart_t := (
        0 => "0000000000",
        1 => "0110000110",
        2 => "1111001111",
        3 => "1111111111",
        4 => "1111111111",
        5 => "1111111111",
        6 => "0111111110",
        7 => "0011111100",
        8 => "0001111000",
        9 => "0000110000"
    );

    -- =========================================================================
    -- Fonte bitmap 5x7 para as telas da FSM ("START", "GAME OVER", "WIN")
    -- Escala 8x8 px por bit (caractere 40x56 px) em celula de 64 px de largura
    -- (potencias de 2: indice de caractere = rel_x(9:6), coluna = rel_x(5:3))
    -- =========================================================================
    constant CH_SPACE : integer := 0;
    constant CH_A     : integer := 1;
    constant CH_E     : integer := 2;
    constant CH_G     : integer := 3;
    constant CH_I     : integer := 4;
    constant CH_M     : integer := 5;
    constant CH_N     : integer := 6;
    constant CH_O     : integer := 7;
    constant CH_R     : integer := 8;
    constant CH_S     : integer := 9;
    constant CH_T     : integer := 10;
    constant CH_V     : integer := 11;
    constant CH_W     : integer := 12;

    type glyph_5x7_t is array (0 to 6) of std_logic_vector(0 to 4);
    type font_rom_t  is array (0 to 12) of glyph_5x7_t;

    constant FONT_ROM : font_rom_t := (
        CH_SPACE => (
            "00000", "00000", "00000", "00000", "00000", "00000", "00000"
        ),
        CH_A => (
            "01110", "10001", "10001", "11111", "10001", "10001", "10001"
        ),
        CH_E => (
            "11111", "10000", "10000", "11110", "10000", "10000", "11111"
        ),
        CH_G => (
            "01110", "10001", "10000", "10111", "10001", "10001", "01110"
        ),
        CH_I => (
            "11111", "00100", "00100", "00100", "00100", "00100", "11111"
        ),
        CH_M => (
            "10001", "11011", "10101", "10101", "10001", "10001", "10001"
        ),
        CH_N => (
            "10001", "11001", "10101", "10011", "10001", "10001", "10001"
        ),
        CH_O => (
            "01110", "10001", "10001", "10001", "10001", "10001", "01110"
        ),
        CH_R => (
            "11110", "10001", "10001", "11110", "10100", "10010", "10001"
        ),
        CH_S => (
            "01111", "10000", "10000", "01110", "00001", "00001", "11110"
        ),
        CH_T => (
            "11111", "00100", "00100", "00100", "00100", "00100", "00100"
        ),
        CH_V => (
            "10001", "10001", "10001", "10001", "10001", "01010", "00100"
        ),
        CH_W => (
            "10001", "10001", "10001", "10101", "10101", "11011", "10001"
        )
    );

    type msg_start_t    is array (0 to 4) of integer range 0 to 12;
    type msg_gameover_t is array (0 to 8) of integer range 0 to 12;
    type msg_win_t      is array (0 to 2) of integer range 0 to 12;

    constant MSG_START    : msg_start_t    := (CH_S, CH_T, CH_A, CH_R, CH_T);
    constant MSG_GAMEOVER : msg_gameover_t := (CH_G, CH_A, CH_M, CH_E, CH_SPACE, CH_O, CH_V, CH_E, CH_R);
    constant MSG_WIN      : msg_win_t      := (CH_W, CH_I, CH_N);

    -- Coordenadas centralizadas das mensagens (altura 7 * 8 = 56 px)
    constant TEXT_Y0        : integer := 228;
    constant TEXT_H         : integer := 56;
    constant START_X0       : integer := 172; -- 5 celulas de 64 px -> texto util de 296 px (margens de 172 px)
    constant GAMEOVER_X0    : integer := 44;  -- 9 celulas de 64 px -> texto util de 552 px (margens de 44 px)
    constant WIN_X0         : integer := 236; -- 3 celulas de 64 px -> texto util de 168 px (margens de 236 px)

    -- =========================================================================
    -- Sinais internos
    -- =========================================================================
    signal pix_x, pix_y  : unsigned(9 downto 0) := (others => '0');
    signal p_x, p_y      : unsigned(9 downto 0) := (others => '0');

    -- Contador de 3 bits para piscar da invencibilidade:
    -- bit 2 alterna a cada 4 frames -> 4 quadros visivel, 4 oculto (~7,5 Hz a 60 Hz)
    signal blink_cnt     : unsigned(2 downto 0) := (others => '0');

    signal player_on     : std_logic;
    signal coin_on       : std_logic;
    signal enemy_on      : std_logic;
    signal hud_on        : std_logic;
    signal life_on       : std_logic;
    signal text_on       : std_logic;

begin

    -- Conversao de coordenadas para unsigned
    pix_x <= unsigned(pixel_x);
    pix_y <= unsigned(pixel_y);
    p_x   <= unsigned(player_x);
    p_y   <= unsigned(player_y);

    -- Linha separadora na base do HUD (y = HUD_HEIGHT-2 e HUD_HEIGHT-1)
    hud_on <= '1' when (pix_y >= HUD_LINHA_Y) and (pix_y < HUD_HEIGHT) else '0';

    -- =========================================================================
    -- Temporizador de piscar na invencibilidade (incrementa em frame_tick)
    -- =========================================================================
    proc_blink : process (clk, reset)
    begin
        if reset = '1' then
            blink_cnt <= (others => '0');
        elsif rising_edge(clk) then
            if player_state /= PLAYER_INVENCIVEL then
                blink_cnt <= (others => '0');
            elsif frame_tick = '1' then
                blink_cnt <= blink_cnt + 1;
            end if;
        end if;
    end process;

    -- =========================================================================
    -- Sprite do jogador (16x16 com transparencia e piscar na invencibilidade)
    -- =========================================================================
    proc_player : process (pix_x, pix_y, p_x, p_y, player_state, blink_cnt)
        variable dx, dy : integer range 0 to PLAYER_SIZE-1;
        variable oculto : std_logic;
    begin
        player_on <= '0';
        oculto    := '0';

        if player_state = PLAYER_INVENCIVEL and blink_cnt(2) = '1' then
            oculto := '1';
        end if;

        if oculto = '0' and
           (pix_x >= p_x) and (pix_x < p_x + PLAYER_SIZE) and
           (pix_y >= p_y) and (pix_y < p_y + PLAYER_SIZE) then
            dx := to_integer(pix_x - p_x);
            dy := to_integer(pix_y - p_y);
            player_on <= SPRITE_JOGADOR(dy)(dx);
        end if;
    end process;

    -- =========================================================================
    -- Sprites das moedas ativas (8x8 com transparencia)
    -- =========================================================================
    proc_coins : process (pix_x, pix_y, coins_active, coins_x, coins_y)
        variable c_x, c_y : unsigned(9 downto 0);
        variable dx, dy   : integer range 0 to COIN_SIZE-1;
        variable acerto   : std_logic;
    begin
        acerto := '0';
        for i in 0 to NUM_ITEMS-1 loop
            c_x := unsigned(coins_x(i));
            c_y := unsigned(coins_y(i));
            if coins_active(i) = '1' and
               (pix_x >= c_x) and (pix_x < c_x + COIN_SIZE) and
               (pix_y >= c_y) and (pix_y < c_y + COIN_SIZE) then
                dx := to_integer(pix_x - c_x);
                dy := to_integer(pix_y - c_y);
                if SPRITE_MOEDA(dy)(dx) = '1' then
                    acerto := '1';
                end if;
            end if;
        end loop;
        coin_on <= acerto;
    end process;

    -- =========================================================================
    -- Sprites dos inimigos ativos (14x14 com transparencia)
    -- =========================================================================
    proc_enemies : process (pix_x, pix_y, enemies_active, enemies_x, enemies_y)
        variable e_x, e_y : unsigned(9 downto 0);
        variable dx, dy   : integer range 0 to ENEMY_SIZE-1;
        variable acerto   : std_logic;
    begin
        acerto := '0';
        for i in 0 to NUM_INIMIGOS-1 loop
            e_x := unsigned(enemies_x(i));
            e_y := unsigned(enemies_y(i));
            if enemies_active(i) = '1' and
               (pix_x >= e_x) and (pix_x < e_x + ENEMY_SIZE) and
               (pix_y >= e_y) and (pix_y < e_y + ENEMY_SIZE) then
                dx := to_integer(pix_x - e_x);
                dy := to_integer(pix_y - e_y);
                if SPRITE_INIMIGO(dy)(dx) = '1' then
                    acerto := '1';
                end if;
            end if;
        end loop;
        enemy_on <= acerto;
    end process;

    -- =========================================================================
    -- HUD de vidas: desenha 'lives' coracoes (0..VIDAS_INICIAIS) na faixa HUD
    -- =========================================================================
    proc_lives : process (pix_x, pix_y, lives)
        variable vidas_int : integer range 0 to 7;
        variable hx_base   : unsigned(9 downto 0);
        variable rel_x     : unsigned(9 downto 0);
        variable rel_y     : unsigned(9 downto 0);
        variable bx, by    : integer range 0 to HEART_BMP_SIZE-1;
        variable acerto    : std_logic;
    begin
        acerto    := '0';
        vidas_int := to_integer(unsigned(lives));

        if (pix_y >= HEART_Y0) and (pix_y < HEART_Y0 + HEART_DRAW_SZ) then
            rel_y := pix_y - to_unsigned(HEART_Y0, 10);
            by    := to_integer(rel_y(4 downto 1)); -- Divide por 2 (escala 2x)

            for i in 0 to VIDAS_INICIAIS-1 loop
                hx_base := to_unsigned(HEART_X0 + i * HEART_PITCH, 10);
                if (i < vidas_int) and
                   (pix_x >= hx_base) and (pix_x < hx_base + HEART_DRAW_SZ) then
                    rel_x := pix_x - hx_base;
                    bx    := to_integer(rel_x(4 downto 1)); -- Divide por 2 (escala 2x)
                    if SPRITE_CORACAO(by)(bx) = '1' then
                        acerto := '1';
                    end if;
                end if;
            end loop;
        end if;

        life_on <= acerto;
    end process;

    -- =========================================================================
    -- Textos centralizados das telas da FSM ("START", "GAME OVER", "WIN")
    -- =========================================================================
    proc_text : process (pix_x, pix_y, estado_atual)
        variable rel_x    : unsigned(9 downto 0);
        variable rel_y    : unsigned(9 downto 0);
        variable char_idx : integer range 0 to 15;
        variable g_col    : integer range 0 to 7;
        variable g_row    : integer range 0 to 7;
        variable glyph_id : integer range 0 to 12;
        variable ativo    : std_logic;
    begin
        ativo    := '0';
        glyph_id := CH_SPACE;

        if (pix_y >= TEXT_Y0) and (pix_y < TEXT_Y0 + TEXT_H) then
            rel_y := pix_y - to_unsigned(TEXT_Y0, 10);
            g_row := to_integer(rel_y(5 downto 3)); -- Escala vertical 8x (0..6)

            case estado_atual is
                when ST_INICIO =>
                    if (pix_x >= START_X0) and (pix_x < START_X0 + 5 * 64) then
                        rel_x    := pix_x - to_unsigned(START_X0, 10);
                        char_idx := to_integer(rel_x(9 downto 6)); -- 0..4
                        g_col    := to_integer(rel_x(5 downto 3)); -- 0..7
                        if char_idx <= 4 and g_col <= 4 and g_row <= 6 then
                            glyph_id := MSG_START(char_idx);
                            ativo    := FONT_ROM(glyph_id)(g_row)(g_col);
                        end if;
                    end if;

                when ST_GAME_OVER =>
                    if (pix_x >= GAMEOVER_X0) and (pix_x < GAMEOVER_X0 + 9 * 64) then
                        rel_x    := pix_x - to_unsigned(GAMEOVER_X0, 10);
                        char_idx := to_integer(rel_x(9 downto 6)); -- 0..8
                        g_col    := to_integer(rel_x(5 downto 3)); -- 0..7
                        if char_idx <= 8 and g_col <= 4 and g_row <= 6 then
                            glyph_id := MSG_GAMEOVER(char_idx);
                            ativo    := FONT_ROM(glyph_id)(g_row)(g_col);
                        end if;
                    end if;

                when ST_WIN =>
                    if (pix_x >= WIN_X0) and (pix_x < WIN_X0 + 3 * 64) then
                        rel_x    := pix_x - to_unsigned(WIN_X0, 10);
                        char_idx := to_integer(rel_x(9 downto 6)); -- 0..2
                        g_col    := to_integer(rel_x(5 downto 3)); -- 0..7
                        if char_idx <= 2 and g_col <= 4 and g_row <= 6 then
                            glyph_id := MSG_WIN(char_idx);
                            ativo    := FONT_ROM(glyph_id)(g_row)(g_col);
                        end if;
                    end if;

                when others =>
                    ativo := '0';
            end case;
        end if;

        text_on <= ativo;
    end process;

    -- =========================================================================
    -- Multiplexador final de cores (12 bits) com blanking obrigatorio
    -- Prioridade em ST_JOGANDO:
    --   placar > HUD de vidas > inimigos > jogador > moedas > linha do HUD > fundo
    -- =========================================================================
    proc_mux : process (video_on, estado_atual, score_on, life_on,
                        enemy_on, player_on, player_state, coin_on, hud_on, text_on)
    begin
        -- Valor padrao evita inferencia de latch
        rgb <= COR_PRETO;

        if video_on = '0' then
            rgb <= COR_PRETO;
        else
            case estado_atual is
                when ST_INICIO =>
                    if text_on = '1' then
                        rgb <= COR_TITULO_INICIO;
                    else
                        rgb <= COR_FUNDO;
                    end if;

                when ST_JOGANDO =>
                    if score_on = '1' then
                        rgb <= COR_PLACAR;
                    elsif life_on = '1' then
                        rgb <= COR_VIDA;
                    elsif enemy_on = '1' then
                        rgb <= COR_INIMIGO;
                    elsif player_on = '1' then
                        if player_state = PLAYER_MORTO then
                            rgb <= COR_JOGADOR_DANO;
                        else
                            rgb <= COR_JOGADOR;
                        end if;
                    elsif coin_on = '1' then
                        rgb <= COR_MOEDA;
                    elsif hud_on = '1' then
                        rgb <= COR_HUD_LINHA;
                    else
                        rgb <= COR_FUNDO;
                    end if;

                when ST_GAME_OVER =>
                    -- Mantem o placar final e a barra do HUD visiveis
                    if score_on = '1' then
                        rgb <= COR_PLACAR;
                    elsif life_on = '1' then
                        rgb <= COR_VIDA;
                    elsif hud_on = '1' then
                        rgb <= COR_HUD_LINHA;
                    elsif text_on = '1' then
                        rgb <= COR_TEXTO_GO;
                    else
                        rgb <= COR_FUNDO;
                    end if;

                when ST_WIN =>
                    -- Mantem o placar final, vidas restantes e barra do HUD visiveis
                    if score_on = '1' then
                        rgb <= COR_PLACAR;
                    elsif life_on = '1' then
                        rgb <= COR_VIDA;
                    elsif hud_on = '1' then
                        rgb <= COR_HUD_LINHA;
                    elsif text_on = '1' then
                        rgb <= COR_TEXTO_WIN;
                    else
                        rgb <= COR_FUNDO;
                    end if;

                when others =>
                    rgb <= COR_FUNDO;
            end case;
        end if;
    end process;

end rtl;
