library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.game_package.all; -- estado_jogo, SCORE_DIGITS, SCORE_VITORIA, VIDAS_INICIAIS

-- =============================================================================
-- modulo_fsm
--   Máquina de Estados Finitos principal do jogo:
--     * ST_INICIO    : aguarda um novo toque no botão de Reset para iniciar.
--     * ST_JOGANDO   : partida ativa (jogo_ativo = '1').
--                      Um toque no Reset volta para ST_INICIO.
--     * ST_GAME_OVER : atingido quando sem_vidas = '1' (VIDAS_INICIAIS perdidas).
--                      Congela o jogo e aguarda toque no Reset -> ST_INICIO.
--     * ST_WIN       : atingido quando score_bcd >= SCORE_VITORIA (100 pontos).
--                      Congela o jogo e aguarda toque no Reset -> ST_INICIO.
-- =============================================================================
entity modulo_fsm is
    port (
        clk          : in  std_logic;
        reset        : in  std_logic; -- Reset assíncrono (para simulação / inicialização forçada)
        btn_reset    : in  std_logic; -- Botão físico Reset da placa
        score_bcd    : in  std_logic_vector(4*SCORE_DIGITS-1 downto 0);
        sem_vidas    : in  std_logic; -- '1' quando perder todas as vidas (ligar no item 1.2)

        estado_atual : out estado_jogo;
        jogo_ativo   : out std_logic  -- '1' apenas em ST_JOGANDO
    );
end modulo_fsm;

architecture logica of modulo_fsm is

    -- Converte a constante inteira SCORE_VITORIA para BCD de SCORE_DIGITS dígitos
    -- (avaliada em tempo de compilação/síntese, sem custo de divisor em hardware).
    function int_to_bcd(val : integer) return std_logic_vector is
        variable tmp : integer := val;
        variable res : std_logic_vector(4*SCORE_DIGITS-1 downto 0) := (others => '0');
    begin
        for i in 0 to SCORE_DIGITS-1 loop
            res(4*i+3 downto 4*i) := std_logic_vector(to_unsigned(tmp mod 10, 4));
            tmp := tmp / 10;
        end loop;
        return res;
    end function;

    constant SCORE_VITORIA_BCD : std_logic_vector(4*SCORE_DIGITS-1 downto 0) := int_to_bcd(SCORE_VITORIA);

    signal estado_reg     : estado_jogo := ST_INICIO;
    signal estado_next    : estado_jogo;
    signal btn_reset_prev : std_logic   := '0';
    signal btn_pulso      : std_logic;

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
    -- PROCESSO 2: Lógica de Próximo Estado e Saídas (Combinacional)
    -------------------------------------------------------------------------
    proc_proximo_estado: process(estado_reg, btn_pulso, score_bcd, sem_vidas)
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
                -- Prioridade: Reset manual -> derrota -> vitória (SCORE_VITORIA)
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                elsif sem_vidas = '1' then
                    estado_next <= ST_GAME_OVER;
                elsif unsigned(score_bcd) >= unsigned(SCORE_VITORIA_BCD) then
                    estado_next <= ST_WIN;
                end if;

            when ST_GAME_OVER =>
                jogo_ativo <= '0';
                -- Volta ao início (e reseta a partida) apenas com novo toque no Reset
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                end if;

            when ST_WIN =>
                jogo_ativo <= '0';
                -- Volta ao início (e reseta a partida) apenas com novo toque no Reset
                if btn_pulso = '1' then
                    estado_next <= ST_INICIO;
                end if;

            when others =>
                jogo_ativo  <= '0';
                estado_next <= ST_INICIO;

        end case;
    end process;

    estado_atual <= estado_reg;

end logica;
