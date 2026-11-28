library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all; -- Importa PLAYER_SIZE (16 pixels)

entity gerador_grafico is
    port (
        video_on     : in  std_logic;
        pixel_x      : in  std_logic_vector(9 downto 0);
        pixel_y      : in  std_logic_vector(9 downto 0);
        player_x     : in  std_logic_vector(9 downto 0);
        player_y     : in  std_logic_vector(9 downto 0);
        -- Moedas (vindas do modulo_moedas)
        coins_active : in  std_logic_vector(NUM_ITEMS-1 downto 0);
        coins_x      : in  array_coord_itens;
        coins_y      : in  array_coord_itens;
        -- Pixel pertence ao placar (vindo do modulo_placar)
        score_on     : in  std_logic;
        rgb          : out std_logic_vector(2 downto 0)
    );
end gerador_grafico;

architecture primitivo of gerador_grafico is

    signal pix_x, pix_y : unsigned(9 downto 0);
    signal p_x, p_y     : unsigned(9 downto 0);
    signal player_on    : std_logic;
    signal coin_on      : std_logic;

begin

    -- Conversão de std_logic_vector para unsigned para permitir comparações matemáticas
    pix_x <= unsigned(pixel_x);
    pix_y <= unsigned(pixel_y);
    p_x   <= unsigned(player_x);
    p_y   <= unsigned(player_y);

    -- Verifica se a varredura atual do monitor está dentro da caixa do jogador
    player_on <= '1' when (pix_x >= p_x) and (pix_x < p_x + PLAYER_SIZE) and
                          (pix_y >= p_y) and (pix_y < p_y + PLAYER_SIZE) else '0';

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

    -- Multiplexador de cores com blanking obrigatório fora da área visível
    -- Prioridade: placar > jogador > moedas > fundo
    -- (os inimigos devem entrar aqui, com o seu próprio sinal *_on)
    process (video_on, score_on, player_on, coin_on)
    begin
        if video_on = '0' then
            rgb <= "000"; -- Força preto nas bordas de sincronismo (blanking)
        elsif score_on = '1' then
            rgb <= "111"; -- Cor do placar: Branco
        elsif player_on = '1' then
            rgb <= "010"; -- Cor do jogador: Verde ("100"=Vermelho, "111"=Branco, etc.)
        elsif coin_on = '1' then
            rgb <= "110"; -- Cor das moedas: Amarelo
        else
            rgb <= "001"; -- Cor de fundo na área visível: Azul ("000" para fundo preto)
        end if;
    end process;

end primitivo;