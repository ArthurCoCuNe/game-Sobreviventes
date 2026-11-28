library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all;

entity modulo_placar_tb is
end entity modulo_placar_tb;

architecture sim of modulo_placar_tb is
    signal pixel_x   : std_logic_vector(9 downto 0) := (others => '0');
    signal pixel_y   : std_logic_vector(9 downto 0) := (others => '0');
    signal score_bcd : std_logic_vector(4*SCORE_DIGITS-1 downto 0) := (others => '0');
    signal score_on  : std_logic;
begin

    uut : entity work.modulo_placar
        port map (
            pixel_x   => pixel_x,
            pixel_y   => pixel_y,
            score_bcd => score_bcd,
            score_on  => score_on
        );

    estimulos : process
        procedure checar (px, py : natural; esperado : std_logic; descricao : string) is
        begin
            pixel_x <= std_logic_vector(to_unsigned(px, 10));
            pixel_y <= std_logic_vector(to_unsigned(py, 10));
            wait for 10 ns;
            assert score_on = esperado report "ERRO: " & descricao severity error;
        end procedure;

        -- Imprime a região do placar em ASCII ('#' = aceso) para inspeção visual
        procedure desenhar is
            variable linha : string(1 to 84);
        begin
            for py in 2 to 29 loop
                for px in 4 to 87 loop
                    pixel_x <= std_logic_vector(to_unsigned(px, 10));
                    pixel_y <= std_logic_vector(to_unsigned(py, 10));
                    wait for 1 ns;
                    if score_on = '1' then linha(px - 3) := '#'; else linha(px - 3) := '.'; end if;
                end loop;
                report linha severity note;
            end loop;
        end procedure;
    begin
        -- Placar = 1080
        score_bcd <= x"1080";
        wait for 10 ns;

        -- Dígito 1 (x 8..23): só segmentos b e c
        checar(22,  9, '1', "digito 1: segmento b aceso");
        checar(22, 22, '1', "digito 1: segmento c aceso");
        checar( 9,  9, '0', "digito 1: segmento f apagado");
        checar(16,  5, '0', "digito 1: segmento a apagado");

        -- Dígito 0 (x 28..43): a aceso, g apagado
        checar(36,  5, '1', "digito 0: segmento a aceso");
        checar(36, 15, '0', "digito 0: segmento g apagado");

        -- Dígito 8 (x 48..63): g aceso, miolo apagado
        checar(56, 15, '1', "digito 8: segmento g aceso");
        checar(56, 10, '0', "digito 8: miolo apagado");

        -- Fora do placar
        checar(25, 10, '0', "espaco entre digitos");
        checar(100, 10, '0', "a direita do placar");
        checar(36, 40, '0', "abaixo do placar");

        report "Placar = 1080:" severity note;
        desenhar;

        score_bcd <= x"2345";
        wait for 10 ns;
        report "Placar = 2345:" severity note;
        desenhar;

        score_bcd <= x"6789";
        wait for 10 ns;
        report "Placar = 6789:" severity note;
        desenhar;

        report "Testbench do placar finalizado." severity note;
        wait;
    end process;

end architecture sim;
