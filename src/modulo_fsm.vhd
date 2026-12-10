library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all;

-- FSM principal do jogo: controla estados (inicio, jogando, game over e vitoria),
-- vidas restantes e tempo de invencibilidade apos levar dano.
entity modulo_fsm is
    generic (
        -- Duracao da invencibilidade em frames (reduzivel no testbench)
        INV_FRAMES : integer := INVINCIBLE_FRAMES
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        frame_tick   : in  std_logic; -- Pulso de 60 Hz
        btn_reset    : in  std_logic; -- Botao Reset da placa (inicia/reinicia)
        score_bcd    : in  std_logic_vector(4*SCORE_DIGITS-1 downto 0);
        player_hit   : in  std_logic; -- Pulso de colisao com inimigo

        estado_atual : out estado_jogo;
        jogo_ativo   : out std_logic;
        lives        : out std_logic_vector(2 downto 0);
        player_state : out std_logic_vector(1 downto 0)
    );
end modulo_fsm;

architecture logica of modulo_fsm is

    -- Converte SCORE_VITORIA para BCD de 4 digitos
    constant DIG_MIL : integer := (SCORE_VITORIA / 1000) mod 10;
    constant DIG_CEN : integer := (SCORE_VITORIA / 100)  mod 10;
    constant DIG_DEZ : integer := (SCORE_VITORIA / 10)   mod 10;
    constant DIG_UNI : integer :=  SCORE_VITORIA         mod 10;

    constant SCORE_VITORIA_BCD : std_logic_vector(4*SCORE_DIGITS-1 downto 0) :=
        std_logic_vector(to_unsigned(DIG_MIL, 4)) &
        std_logic_vector(to_unsigned(DIG_CEN, 4)) &
        std_logic_vector(to_unsigned(DIG_DEZ, 4)) &
        std_logic_vector(to_unsigned(DIG_UNI, 4));

    signal estado_reg     : estado_jogo := ST_INICIO;
    signal estado_next    : estado_jogo;
    signal btn_reset_prev : std_logic   := '0';
    signal btn_pulso      : std_logic;

    signal lives_reg      : integer range 0 to VIDAS_INICIAIS := VIDAS_INICIAIS;
    signal inv_timer      : integer range 0 to INV_FRAMES     := 0;

begin

    -- Borda de subida do botao Reset (evita repetir o comando se segurar)
    btn_pulso <= btn_reset and (not btn_reset_prev);

    -- Registradores de estado e borda do botao
    proc_estado: process(clk, reset)
    begin
        if reset = '1' then
            estado_reg     <= ST_INICIO;
            btn_reset_prev <= '0';
        elsif rising_edge(clk) then
            estado_reg     <= estado_next;
            btn_reset_prev <= btn_reset;
        end if;
    end process;

    -- Controle de vidas e temporizador de invencibilidade
    proc_vidas_inv: process(clk, reset)
    begin
        if reset = '1' then
            lives_reg <= VIDAS_INICIAIS;
            inv_timer <= 0;
        elsif rising_edge(clk) then
            if estado_next = ST_INICIO then
                lives_reg <= VIDAS_INICIAIS;
                inv_timer <= 0;
            elsif estado_next = ST_WIN then
                inv_timer <= 0;
            elsif estado_reg = ST_JOGANDO then
                if player_hit = '1' and inv_timer = 0 then
                    if lives_reg > 0 then
                        lives_reg <= lives_reg - 1;
                    end if;
                    if lives_reg > 1 then
                        inv_timer <= INV_FRAMES;
                    else
                        inv_timer <= 0;
                    end if;
                elsif frame_tick = '1' and inv_timer > 0 then
                    inv_timer <= inv_timer - 1;
                end if;
            end if;
        end if;
    end process;

    -- Logica de proximo estado e saida jogo_ativo
    proc_proximo_estado: process(estado_reg, btn_pulso, score_bcd, player_hit, lives_reg, inv_timer)
    begin
        estado_next <= estado_reg;
        jogo_ativo  <= '0';

        case estado_reg is

            when ST_INICIO =>
                jogo_ativo <= '0';
                if btn_pulso = '1' then
                    estado_next <= ST_JOGANDO;
                end if;

            when ST_JOGANDO =>
                jogo_ativo <= '1';
                -- Prioridade: reset manual, depois derrota, depois vitoria
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                elsif (lives_reg = 0) or (player_hit = '1' and inv_timer = 0 and lives_reg = 1) then
                    estado_next <= ST_GAME_OVER;
                elsif unsigned(score_bcd) >= unsigned(SCORE_VITORIA_BCD) then
                    estado_next <= ST_WIN;
                end if;

            when ST_GAME_OVER =>
                jogo_ativo <= '0';
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                end if;

            when ST_WIN =>
                jogo_ativo <= '0';
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                end if;

            when others =>
                jogo_ativo  <= '0';
                estado_next <= ST_INICIO;

        end case;
    end process;

    estado_atual <= estado_reg;
    lives        <= std_logic_vector(to_unsigned(lives_reg, 3));

    player_state <= PLAYER_MORTO      when (estado_reg = ST_GAME_OVER) or (lives_reg = 0) else
                    PLAYER_INVENCIVEL when (estado_reg = ST_JOGANDO) and (inv_timer > 0) else
                    PLAYER_NORMAL;

end logica;
