library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all; -- SCORE_DIGITS

-- =============================================================================
-- modulo_placar
--   Desenha o placar no canto superior esquerdo da tela, no estilo de um
--   display de 7 segmentos. Totalmente combinacional: para cada pixel da
--   varredura VGA responde se ele faz parte de algum segmento aceso.
--
--   Layout de um dígito (DIG_W x DIG_H pixels, segmentos com espessura SEG_T):
--
--         aaaaaaaa
--        f        b
--        f        b
--         gggggggg
--        e        c
--        e        c
--         dddddddd
-- =============================================================================
entity modulo_placar is
    port (
        pixel_x   : in  std_logic_vector(9 downto 0);
        pixel_y   : in  std_logic_vector(9 downto 0);
        -- Placar em BCD: dígito i ocupa os bits (4*i+3 downto 4*i), i=0 é a unidade
        score_bcd : in  std_logic_vector(4*SCORE_DIGITS-1 downto 0);
        score_on  : out std_logic
    );
end modulo_placar;

architecture logica of modulo_placar is

    -- Posição e dimensões do placar (cabe dentro da faixa HUD_HEIGHT = 32)
    constant ORIG_X : integer := 8;   -- Canto superior esquerdo do 1º dígito
    constant ORIG_Y : integer := 4;
    constant DIG_W  : integer := 16;  -- Largura de um dígito
    constant DIG_H  : integer := 24;  -- Altura de um dígito
    constant SEG_T  : integer := 3;   -- Espessura dos segmentos
    constant PITCH  : integer := 20;  -- Distância entre o início de dígitos vizinhos

    -- Segmentos acesos para cada valor: bits (6 downto 0) = a b c d e f g
    type tabela_7seg is array (0 to 15) of std_logic_vector(6 downto 0);
    constant SEGMENTOS : tabela_7seg := (
        0      => "1111110",
        1      => "0110000",
        2      => "1101101",
        3      => "1111001",
        4      => "0110011",
        5      => "1011011",
        6      => "1011111",
        7      => "1110000",
        8      => "1111111",
        9      => "1111011",
        others => "0000000"  -- Valores inválidos de BCD ficam apagados
    );

    -- Máscara de zeros e vetor de detecção por dígito
    constant DIG_ZEROS : std_logic_vector(0 to SCORE_DIGITS-1) := (others => '0');
    signal dig_on      : std_logic_vector(0 to SCORE_DIGITS-1);
    signal px          : integer range 0 to 1023;
    signal py          : integer range 0 to 1023;

begin

    px <= to_integer(unsigned(pixel_x));
    py <= to_integer(unsigned(pixel_y));

    -- Gera um decodificador combinacional paralelo para cada dígito do placar
    -- (evita variáveis temporárias em laço e elimina warnings Xst:646 de sinal não usado).
    -- O dígito mais significativo é desenhado à esquerda (posição 0).
    gen_digitos: for pos in 0 to SCORE_DIGITS-1 generate
        constant X0  : integer := ORIG_X + pos * PITCH;
        signal   seg : std_logic_vector(6 downto 0);
    begin
        seg <= SEGMENTOS(to_integer(unsigned(
            score_bcd(4*(SCORE_DIGITS-1-pos)+3 downto 4*(SCORE_DIGITS-1-pos)))));

        dig_on(pos) <= '1' when
            (px >= X0 and px < X0 + DIG_W and py >= ORIG_Y and py < ORIG_Y + DIG_H) and
            ((seg(6) = '1' and py < ORIG_Y + SEG_T) or                                         -- a
             (seg(5) = '1' and px >= X0 + DIG_W - SEG_T and py <= ORIG_Y + DIG_H / 2) or       -- b
             (seg(4) = '1' and px >= X0 + DIG_W - SEG_T and py >= ORIG_Y + DIG_H / 2 - 1) or   -- c
             (seg(3) = '1' and py >= ORIG_Y + DIG_H - SEG_T) or                                -- d
             (seg(2) = '1' and px < X0 + SEG_T and py >= ORIG_Y + DIG_H / 2 - 1) or            -- e
             (seg(1) = '1' and px < X0 + SEG_T and py <= ORIG_Y + DIG_H / 2) or                -- f
             (seg(0) = '1' and py >= ORIG_Y + DIG_H / 2 - 2 and py <= ORIG_Y + DIG_H / 2))     -- g
            else '0';
    end generate;

    -- Pixel aceso se qualquer um dos dígitos estiver ativo na coordenada atual
    score_on <= '1' when dig_on /= DIG_ZEROS else '0';

end logica;
