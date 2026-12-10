library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all; -- PLAYER_SIZE, VELOCIDADE, HUD_HEIGHT

-- Controla a posicao do jogador a 60 Hz em 8 direcoes,
-- mantendo o movimento dentro da area jogavel (abaixo do HUD).
entity modulo_movimento is
    port (
        clk        : in  std_logic;
        reset      : in  std_logic;
        frame_tick : in  std_logic;

        -- Botoes filtrados: (3)=Direita, (2)=Esquerda, (1)=Cima, (0)=Baixo
        decb_limpo : in  std_logic_vector(3 downto 0);

        player_x   : out std_logic_vector(9 downto 0);
        player_y   : out std_logic_vector(9 downto 0)
    );
end modulo_movimento;

architecture logica of modulo_movimento is

    -- Limites da area jogavel (Y_MIN = HUD_HEIGHT para nao entrar no placar)
    constant X_MIN : integer := 0;
    constant X_MAX : integer := 639 - PLAYER_SIZE; -- 623
    constant Y_MIN : integer := HUD_HEIGHT;        -- 32
    constant Y_MAX : integer := 479 - PLAYER_SIZE; -- 463

    -- Posição inicial (centro da tela 640x480)
    constant X_INIT : integer := 320 - (PLAYER_SIZE / 2); -- 312
    constant Y_INIT : integer := 240 - (PLAYER_SIZE / 2); -- 232

    -- Registradores de estado atual e próximo estado
    signal x_reg, x_next : integer range 0 to 639;
    signal y_reg, y_next : integer range 0 to 479;

begin

    -- Registradores de posicao (atualiza no frame_tick a 60 Hz)
    proc_memoria: process(clk, reset)
    begin
        if reset = '1' then
            x_reg <= X_INIT;
            y_reg <= Y_INIT;
        elsif rising_edge(clk) then
            if frame_tick = '1' then
                x_reg <= x_next;
                y_reg <= y_next;
            end if;
        end if;
    end process;

    -- Calculo do proximo movimento e limites da tela
    proc_fisica: process(x_reg, y_reg, decb_limpo)
    begin
        -- Mantem a posicao atual por padrao (inclusive se apertar direcoes opostas)
        x_next <= x_reg;
        y_next <= y_reg;

        -- Eixo X: decb_limpo(3) = Direita, decb_limpo(2) = Esquerda
        if decb_limpo(3) = '1' and decb_limpo(2) = '0' then
            if x_reg < (X_MAX - VELOCIDADE) then
                x_next <= x_reg + VELOCIDADE;
            else
                x_next <= X_MAX;
            end if;
        elsif decb_limpo(2) = '1' and decb_limpo(3) = '0' then
            if x_reg > (X_MIN + VELOCIDADE) then
                x_next <= x_reg - VELOCIDADE;
            else
                x_next <= X_MIN;
            end if;
        end if;

        -- Eixo Y: decb_limpo(1) = Cima, decb_limpo(0) = Baixo (Y cresce para baixo)
        if decb_limpo(0) = '1' and decb_limpo(1) = '0' then
            if y_reg < (Y_MAX - VELOCIDADE) then
                y_next <= y_reg + VELOCIDADE;
            else
                y_next <= Y_MAX;
            end if;
        elsif decb_limpo(1) = '1' and decb_limpo(0) = '0' then
            if y_reg > (Y_MIN + VELOCIDADE) then
                y_next <= y_reg - VELOCIDADE;
            else
                y_next <= Y_MIN;
            end if;
        end if;
    end process;

    -- Conversão das coordenadas inteiras para vetores de 10 bits
    player_x <= std_logic_vector(to_unsigned(x_reg, 10));
    player_y <= std_logic_vector(to_unsigned(y_reg, 10));

end logica;
