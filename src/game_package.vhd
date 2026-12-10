library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

package game_package is

    -- CONSTANTES GLOBAIS DO JOGO

    constant PLAYER_SIZE   : integer := 16; -- Tamanho da nave em pixels
    constant VELOCIDADE    : integer := 4;  -- Pixels por frame_tick
    
    constant NUM_INIMIGOS  : integer := 4;  -- Quantidade máxima de inimigos simultâneos
    constant NUM_ITEMS     : integer := 4;  -- Quantidade de objetivos a coletar

    -- MOEDAS E PLACAR

    constant COIN_SIZE         : integer := 8;   -- Lado da moeda (quadrado) em pixels
    constant COIN_SPAWN_FRAMES : integer := 120; -- Intervalo entre moedas (120 frames = 2 s a 60 Hz)
    constant HUD_HEIGHT        : integer := 32;  -- Faixa superior reservada ao placar (sem moedas)
    constant SCORE_DIGITS      : integer := 4;   -- Dígitos decimais do placar (0 a 9999)
    constant COIN_MIN_DIST     : integer := 40;  -- Distância mínima entre moedas (pixels) para evitar sobreposição ou proximidade

    -- INIMIGOS

    constant ENEMY_SIZE            : integer := 14;  -- Lado do inimigo (quadrado) em pixels
    constant ENEMY_SPAWN_FRAMES    : integer := 180; -- Intervalo entre inimigos (180 frames = 3 s a 60 Hz)
    constant ENEMY_MIN_DIST_PLAYER : integer := 150; -- Distância mínima do jogador ao nascer (pixels)
    -- Velocidade do inimigo = VELOCIDADE * ENEMY_VEL_NUM / ENEMY_VEL_DEN (2/3 da do jogador).
    -- Com VELOCIDADE = 4, o inimigo anda 8 px a cada 3 frames (passos 2, 3, 3).
    constant ENEMY_VEL_NUM         : integer := 2;
    constant ENEMY_VEL_DEN         : integer := 3;

    -- DEFINIÇÃO DOS TIPOS (ARRAYS)

    type array_coord_itens is array (0 to NUM_ITEMS-1) of std_logic_vector(9 downto 0);
    type array_coord_inim  is array (0 to NUM_INIMIGOS-1) of std_logic_vector(9 downto 0);

    -- MÁQUINA DE ESTADOS E REGRAS DA PARTIDA (PLACEHOLDERS AJUSTÁVEIS)

    constant VIDAS_INICIAIS    : integer := 5;   -- Placeholder até a definição final do sistema de vidas
    constant INVINCIBLE_FRAMES : integer := 120; -- Invencibilidade após dano (120 frames = 2 s a 60 Hz)
    constant SCORE_VITORIA     : integer := 100; -- Placeholder: pontuação necessária para vitória

    type estado_jogo is (ST_INICIO, ST_JOGANDO, ST_GAME_OVER, ST_WIN);

    -- Estados visuais/lógicos do jogador (player_state de 2 bits para o gerador_grafico)
    constant PLAYER_NORMAL     : std_logic_vector(1 downto 0) := "00";
    constant PLAYER_INVENCIVEL : std_logic_vector(1 downto 0) := "01";
    constant PLAYER_MORTO      : std_logic_vector(1 downto 0) := "10";

end game_package;
