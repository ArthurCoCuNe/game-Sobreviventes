library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all;

entity gerador_grafico_tb is
end entity gerador_grafico_tb;

architecture sim of gerador_grafico_tb is
    signal video_on : std_logic := '1';
    signal pixel_x  : std_logic_vector(9 downto 0) := (others => '0');
    signal pixel_y  : std_logic_vector(9 downto 0) := (others => '0');
    signal player_x : std_logic_vector(9 downto 0) := (others => '0');
    signal player_y : std_logic_vector(9 downto 0) := (others => '0');
    signal coins_active   : std_logic_vector(NUM_ITEMS-1 downto 0) := (others => '0');
    signal coins_x        : array_coord_itens := (others => (others => '0'));
    signal coins_y        : array_coord_itens := (others => (others => '0'));
    signal enemies_active : std_logic_vector(NUM_INIMIGOS-1 downto 0) := (others => '0');
    signal enemies_x      : array_coord_inim := (others => (others => '0'));
    signal enemies_y      : array_coord_inim := (others => (others => '0'));
    signal score_on       : std_logic := '0';
    signal rgb      : std_logic_vector(2 downto 0);

    -- Paleta esperada
    constant PRETO    : std_logic_vector(2 downto 0) := "000"; -- Fundo / blanking
    constant AZUL     : std_logic_vector(2 downto 0) := "001"; -- Linha do HUD
    constant CIANO    : std_logic_vector(2 downto 0) := "011"; -- Jogador
    constant VERMELHO : std_logic_vector(2 downto 0) := "100"; -- Inimigo
    constant AMARELO  : std_logic_vector(2 downto 0) := "110"; -- Moeda
    constant BRANCO   : std_logic_vector(2 downto 0) := "111"; -- Placar
begin

    uut : entity work.gerador_grafico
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

    estimulos : process
        -- Coloca um pixel, espera, e confere a cor
        procedure checar (
            px, py    : natural;
            von       : std_logic;
            esperado  : std_logic_vector(2 downto 0);
            descricao : string
        ) is
        begin
            pixel_x  <= std_logic_vector(to_unsigned(px, 10));
            pixel_y  <= std_logic_vector(to_unsigned(py, 10));
            video_on <= von;
            wait for 10 ns;
            assert rgb = esperado
                report "ERRO: " & descricao severity error;
        end procedure;
    begin
        -- Jogador em (100, 200)
        player_x <= std_logic_vector(to_unsigned(100, 10));
        player_y <= std_logic_vector(to_unsigned(200, 10));
        wait for 10 ns;

        checar(105, 205, '1', CIANO, "centro do quadrado");
        checar(100, 200, '1', CIANO, "canto superior esquerdo");
        checar(115, 215, '1', CIANO, "canto inferior direito");
        checar(116, 205, '1', PRETO, "1 pixel a direita");
        checar(105, 216, '1', PRETO, "1 pixel abaixo");
        checar( 99, 205, '1', PRETO, "1 pixel a esquerda");
        checar(105, 199, '1', PRETO, "1 pixel acima");
        checar(  0,   0, '1', PRETO, "fundo");
        checar(105, 205, '0', PRETO, "blanking deve ser preto");

        -- Linha azul na base do HUD (y = HUD_HEIGHT-2 e HUD_HEIGHT-1)
        checar(300, HUD_HEIGHT-2, '1', AZUL,  "linha do HUD (1a)");
        checar(300, HUD_HEIGHT-1, '1', AZUL,  "linha do HUD (2a)");
        checar(300, HUD_HEIGHT,   '1', PRETO, "logo abaixo da linha do HUD");
        checar(300, HUD_HEIGHT-3, '1', PRETO, "logo acima da linha do HUD");

        -- Move o jogador para (300, 100)
        player_x <= std_logic_vector(to_unsigned(300, 10));
        player_y <= std_logic_vector(to_unsigned(100, 10));
        wait for 10 ns;

        checar(310, 110, '1', CIANO, "quadrado acompanhou o jogador");
        checar(105, 205, '1', PRETO, "posicao antiga deve ser fundo");

        -- Moeda 2 ativa em (50, 60)
        coins_x(2)      <= std_logic_vector(to_unsigned(50, 10));
        coins_y(2)      <= std_logic_vector(to_unsigned(60, 10));
        coins_active(2) <= '1';
        wait for 10 ns;

        checar( 50,  60, '1', AMARELO, "canto da moeda");
        checar( 57,  67, '1', AMARELO, "canto oposto da moeda");
        checar( 58,  60, '1', PRETO,   "1 pixel a direita da moeda");
        checar( 50,  68, '1', PRETO,   "1 pixel abaixo da moeda");

        -- Moeda inativa nao aparece
        coins_active(2) <= '0';
        wait for 10 ns;
        checar( 52,  62, '1', PRETO,   "moeda inativa nao deve aparecer");

        -- Jogador por cima da moeda: jogador tem prioridade
        coins_x(0)      <= std_logic_vector(to_unsigned(305, 10));
        coins_y(0)      <= std_logic_vector(to_unsigned(105, 10));
        coins_active(0) <= '1';
        wait for 10 ns;
        checar(306, 106, '1', CIANO,   "jogador sobre a moeda");

        -- Inimigo 3 ativo em (400, 300), lado ENEMY_SIZE
        enemies_x(3)      <= std_logic_vector(to_unsigned(400, 10));
        enemies_y(3)      <= std_logic_vector(to_unsigned(300, 10));
        enemies_active(3) <= '1';
        wait for 10 ns;
        checar(400, 300, '1', VERMELHO, "canto do inimigo");
        checar(400 + ENEMY_SIZE - 1, 300 + ENEMY_SIZE - 1, '1', VERMELHO, "canto oposto do inimigo");
        checar(400 + ENEMY_SIZE, 300, '1', PRETO, "1 pixel a direita do inimigo");
        checar(400, 300 + ENEMY_SIZE, '1', PRETO, "1 pixel abaixo do inimigo");

        -- Inimigo inativo nao aparece
        enemies_active(3) <= '0';
        wait for 10 ns;
        checar(402, 302, '1', PRETO, "inimigo inativo nao deve aparecer");

        -- Inimigo por cima do jogador: inimigo tem prioridade
        enemies_x(1)      <= std_logic_vector(to_unsigned(301, 10));
        enemies_y(1)      <= std_logic_vector(to_unsigned(101, 10));
        enemies_active(1) <= '1';
        wait for 10 ns;
        checar(306, 106, '1', VERMELHO, "inimigo sobre o jogador/moeda");
        checar(300, 100, '1', CIANO,    "borda do jogador fora do inimigo");

        -- Placar tem prioridade sobre tudo
        score_on <= '1';
        checar(306, 106, '1', BRANCO,  "placar sobre o inimigo");
        checar(306, 106, '0', PRETO,   "blanking vence o placar");
        score_on <= '0';

        report "Testbench do gerador grafico finalizado." severity note;
        wait;
    end process;

end architecture sim;