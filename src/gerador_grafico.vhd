library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all; -- Importa PLAYER_SIZE, COIN_SIZE, ENEMY_SIZE, HUD_HEIGHT...

entity gerador_grafico is
    port (
        video_on       : in  std_logic;
        pixel_x        : in  std_logic_vector(9 downto 0);
        pixel_y        : in  std_logic_vector(9 downto 0);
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
        -- 1 bit por canal (R, G, B). O top level estende cada bit para os 4 bits do DAC.
        rgb            : out std_logic_vector(2 downto 0)
    );
end gerador_grafico;

architecture primitivo of gerador_grafico is

    -- Paleta (8 cores possíveis: bit 2 = R, bit 1 = G, bit 0 = B)
    constant COR_FUNDO   : std_logic_vector(2 downto 0) := "000"; -- Preto (espaço)
    constant COR_HUD     : std_logic_vector(2 downto 0) := "001"; -- Azul (linha que separa o HUD)
    constant COR_JOGADOR : std_logic_vector(2 downto 0) := "011"; -- Ciano
    constant COR_INIMIGO : std_logic_vector(2 downto 0) := "100"; -- Vermelho
    constant COR_MOEDA   : std_logic_vector(2 downto 0) := "110"; -- Amarelo
    constant COR_PLACAR  : std_logic_vector(2 downto 0) := "111"; -- Branco

    -- Linha horizontal de 2 px na base da faixa do HUD
    constant HUD_LINHA_Y : integer := HUD_HEIGHT - 2;

    signal pix_x, pix_y : unsigned(9 downto 0);
    signal p_x, p_y     : unsigned(9 downto 0);
    signal player_on    : std_logic;
    signal coin_on      : std_logic;
    signal enemy_on     : std_logic;
    signal hud_on       : std_logic;

begin

    -- Conversão de std_logic_vector para unsigned para permitir comparações matemáticas
    pix_x <= unsigned(pixel_x);
    pix_y <= unsigned(pixel_y);
    p_x   <= unsigned(player_x);
    p_y   <= unsigned(player_y);

    -- Verifica se a varredura atual do monitor está dentro da caixa do jogador
    player_on <= '1' when (pix_x >= p_x) and (pix_x < p_x + PLAYER_SIZE) and
                          (pix_y >= p_y) and (pix_y < p_y + PLAYER_SIZE) else '0';

    -- Linha separadora do HUD
    hud_on <= '1' when (pix_y >= HUD_LINHA_Y) and (pix_y < HUD_HEIGHT) else '0';

    -- Verifica se a varredura atual está dentro de alguma moeda ativa
    process (pix_x, pix_y, coins_active, coins_x, coins_y)
        variable c_x, c_y : unsigned(9 downto 0);
        variable acerto   : std_logic;
    begin
        acerto := '0';
        for i in 0 to NUM_ITEMS-1 loop
            c_x := unsigned(coins_x(i));
            c_y := unsigned(coins_y(i));
            if coins_active(i) = '1' and
               (pix_x >= c_x) and (pix_x < c_x + COIN_SIZE) and
               (pix_y >= c_y) and (pix_y < c_y + COIN_SIZE) then
                acerto := '1';
            end if;
        end loop;
        coin_on <= acerto;
    end process;

    -- Verifica se a varredura atual está dentro de algum inimigo ativo
    process (pix_x, pix_y, enemies_active, enemies_x, enemies_y)
        variable e_x, e_y : unsigned(9 downto 0);
        variable acerto   : std_logic;
    begin
        acerto := '0';
        for i in 0 to NUM_INIMIGOS-1 loop
            e_x := unsigned(enemies_x(i));
            e_y := unsigned(enemies_y(i));
            if enemies_active(i) = '1' and
               (pix_x >= e_x) and (pix_x < e_x + ENEMY_SIZE) and
               (pix_y >= e_y) and (pix_y < e_y + ENEMY_SIZE) then
                acerto := '1';
            end if;
        end loop;
        enemy_on <= acerto;
    end process;

    -- Multiplexador de cores com blanking obrigatório fora da área visível
    -- Prioridade: placar > inimigos > jogador > moedas > linha do HUD > fundo
    -- (o inimigo fica por cima do jogador para não sumir quando o alcança)
    process (video_on, score_on, enemy_on, player_on, coin_on, hud_on)
    begin
        if video_on = '0' then
            rgb <= "000"; -- Força preto nas bordas de sincronismo (blanking)
        elsif score_on = '1' then
            rgb <= COR_PLACAR;
        elsif enemy_on = '1' then
            rgb <= COR_INIMIGO;
        elsif player_on = '1' then
            rgb <= COR_JOGADOR;
        elsif coin_on = '1' then
            rgb <= COR_MOEDA;
        elsif hud_on = '1' then
            rgb <= COR_HUD;
        else
            rgb <= COR_FUNDO;
        end if;
    end process;

end primitivo;