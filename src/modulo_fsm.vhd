library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all; -- estado_jogo, SCORE_DIGITS, SCORE_VITORIA, VIDAS_INICIAIS, INVINCIBLE_FRAMES, PLAYER_*

-- =============================================================================
-- modulo_fsm
--   Máquina de Estados Finitos principal do jogo + sistema de vidas e
--   invencibilidade temporária:
--     * ST_INICIO    : aguarda um novo toque no botão de Reset para iniciar.
--                      Recarrega lives = VIDAS_INICIAIS e zera invencibilidade.
--     * ST_JOGANDO   : partida ativa (jogo_ativo = '1').
--                      - Ao receber pulso player_hit fora da invencibilidade:
--                        desconta 1 vida e inicia temporizador de INV_FRAMES.
--                      - Ao zerar as vidas: vai para ST_GAME_OVER.
--                      - Ao atingir SCORE_VITORIA: vai para ST_WIN.
--                      - Um toque no Reset volta para ST_INICIO.
--     * ST_GAME_OVER : congela o jogo (player_state = PLAYER_MORTO) e aguarda
--                      novo toque no Reset -> ST_INICIO.
--     * ST_WIN       : congela o jogo e aguarda novo toque no Reset -> ST_INICIO.
-- =============================================================================
entity modulo_fsm is
    generic (
        -- Duração da invencibilidade em frames (60 Hz).
        -- Pode ser reduzida no testbench para acelerar a simulação.
        INV_FRAMES : integer := INVINCIBLE_FRAMES
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic; -- Reset assíncrono (para simulação / inicialização forçada)
        frame_tick   : in  std_logic; -- Pulso de 60 Hz (vga_sync) para contagem da invencibilidade
        btn_reset    : in  std_logic; -- Botão físico Reset da placa
        score_bcd    : in  std_logic_vector(4*SCORE_DIGITS-1 downto 0);
        player_hit   : in  std_logic; -- Pulso de 1 ciclo vindo do modulo_inimigos

        estado_atual : out estado_jogo;
        jogo_ativo   : out std_logic;                     -- '1' apenas em ST_JOGANDO
        lives        : out std_logic_vector(2 downto 0);  -- Vidas restantes (0 a 7)
        player_state : out std_logic_vector(1 downto 0)   -- Normal / Invencível / Morto
    );
end modulo_fsm;

architecture logica of modulo_fsm is

    -- Conversão estática de SCORE_VITORIA para BCD de 4 dígitos.
    -- Todos os operandos de '/' e 'mod' são constantes, garantindo compatibilidade
    -- com o sintetizador legado do Xilinx ISE (Spartan-3AN / VHDL-93, sem Xst:769).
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

    -- Detector de borda de subida do botão Reset:
    -- impede múltiplos disparos caso o jogador segure o botão pressionado.
    btn_pulso <= btn_reset and (not btn_reset_prev);

    -------------------------------------------------------------------------
    -- PROCESSO 1: Registradores de Estado e Borda (Sequencial)
    -------------------------------------------------------------------------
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

    -------------------------------------------------------------------------
    -- PROCESSO 2: Contador de Vidas e Temporizador de Invencibilidade (Sequencial)
    --   * Em ST_INICIO (ou ao voltar para ele): recarrega VIDAS_INICIAIS e zera
    --     o temporizador de invencibilidade.
    --   * Em ST_JOGANDO:
    --       - Se player_hit = '1' e inv_timer = 0: perde 1 vida; se ainda
    --         restar vida (> 1 antes do golpe), inicia INV_FRAMES de proteção.
    --       - Se inv_timer > 0: ignora player_hit e decrementa a cada frame_tick.
    -------------------------------------------------------------------------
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

    -------------------------------------------------------------------------
    -- PROCESSO 3: Lógica de Próximo Estado e Saída jogo_ativo (Combinacional)
    -------------------------------------------------------------------------
    proc_proximo_estado: process(estado_reg, btn_pulso, score_bcd, player_hit, lives_reg, inv_timer)
    begin
        -- Valores padrão para evitar inferência de latches
        estado_next <= estado_reg;
        jogo_ativo  <= '0';

        case estado_reg is

            when ST_INICIO =>
                jogo_ativo <= '0';
                -- Inicia a partida apenas com um novo toque no botão de Reset
                if btn_pulso = '1' then
                    estado_next <= ST_JOGANDO;
                end if;

            when ST_JOGANDO =>
                jogo_ativo <= '1';
                -- Prioridade: Reset manual -> derrota (zerou vidas) -> vitória (SCORE_VITORIA)
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                elsif (lives_reg = 0) or (player_hit = '1' and inv_timer = 0 and lives_reg = 1) then
                    estado_next <= ST_GAME_OVER;
                elsif unsigned(score_bcd) >= unsigned(SCORE_VITORIA_BCD) then
                    estado_next <= ST_WIN;
                end if;

            when ST_GAME_OVER =>
                jogo_ativo <= '0';
                -- Volta ao início (recarregando as vidas) apenas com novo toque no Reset
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                end if;

            when ST_WIN =>
                jogo_ativo <= '0';
                -- Volta ao início (recarregando as vidas) apenas com novo toque no Reset
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                end if;

            when others =>
                jogo_ativo  <= '0';
                estado_next <= ST_INICIO;

        end case;
    end process;

    -- Saídas do módulo
    estado_atual <= estado_reg;
    lives        <= std_logic_vector(to_unsigned(lives_reg, 3));

    player_state <= PLAYER_MORTO      when (estado_reg = ST_GAME_OVER) or (lives_reg = 0) else
                    PLAYER_INVENCIVEL when (estado_reg = ST_JOGANDO) and (inv_timer > 0) else
                    PLAYER_NORMAL;

end logica;
