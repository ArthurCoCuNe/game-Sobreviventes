library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.game_package.all;

-- Testbench de integracao do top level (entity main):
-- Valida o sistema completo ponta a ponta usando apenas os pinos externos da FPGA:
--   1) Estado inicial ST_INICIO (256 linhas): sincronismo horizontal, blanking preto,
--      exibicao do titulo "START" (y = 228..251) e ausencia de jogador/HUD.
--   2) Pulso de Reset (R13) -> ST_JOGANDO (1 quadro completo = 525 linhas):
--      valida 525 pulsos de h_sync, 1 pulso de v_sync, blanking preto,
--      placar 7-seg, coracoes de vidas, linha do HUD e sprite do jogador no centro.
--   3) Novo pulso de Reset (R13) -> retorno ST_JOGANDO -> ST_INICIO (32 linhas do HUD):
--      valida remocao imediata do HUD/placar/vidas e retorno ao fundo de ST_INICIO.
entity top_level_tb is
end entity top_level_tb;

architecture sim of top_level_tb is

    constant T_CLK        : time    := 20 ns;  -- 50 MHz
    constant H_TOTAL      : integer := 800;
    constant V_TOTAL      : integer := 525;
    constant CICLOS_LINHA : integer := H_TOTAL * 2; -- 1.600 ciclos de 50 MHz por linha

    -- Paleta 12 bits esperada (espelha src/gerador_grafico.vhd)
    constant COR_PRETO         : std_logic_vector(11 downto 0) := x"000";
    constant COR_FUNDO         : std_logic_vector(11 downto 0) := x"002";
    constant COR_HUD_LINHA     : std_logic_vector(11 downto 0) := x"26F";
    constant COR_JOGADOR       : std_logic_vector(11 downto 0) := x"2EF";
    constant COR_PLACAR        : std_logic_vector(11 downto 0) := x"FFF";
    constant COR_VIDA          : std_logic_vector(11 downto 0) := x"F14";
    constant COR_TITULO_INICIO : std_logic_vector(11 downto 0) := x"3EF";

    signal Clock  : std_logic := '0';
    signal Reset  : std_logic := '0';
    signal decb   : std_logic_vector(3 downto 0) := (others => '0');
    signal h_sync : std_logic;
    signal v_sync : std_logic;
    signal VGA_R  : std_logic_vector(3 downto 0);
    signal VGA_G  : std_logic_vector(3 downto 0);
    signal VGA_B  : std_logic_vector(3 downto 0);

    signal rgb_12 : std_logic_vector(11 downto 0);
    signal fim    : boolean := false;

begin

    rgb_12 <= VGA_R & VGA_G & VGA_B;

    -- Clock de 50 MHz
    clk_proc : process
    begin
        while not fim loop
            Clock <= '0';
            wait for T_CLK / 2;
            Clock <= '1';
            wait for T_CLK / 2;
        end loop;
        wait;
    end process;

    -- Instancia completa do sistema (Top Level)
    uut : entity work.main
        port map (
            Clock  => Clock,
            Reset  => Reset,
            decb   => decb,
            h_sync => h_sync,
            v_sync => v_sync,
            VGA_R  => VGA_R,
            VGA_G  => VGA_G,
            VGA_B  => VGA_B
        );

    estimulos : process
        variable hsync_pulsos : integer;
        variable vsync_pulsos : integer;
        variable px_start     : integer;
        variable px_jogador   : integer;
        variable px_placar    : integer;
        variable px_vida      : integer;
        variable px_hud       : integer;
        variable px_fundo     : integer;

        -- Varre 'n_linhas' linhas VGA (n_linhas * 1.600 ciclos de 50 MHz),
        -- amostrando na borda de descida do Clock (sinais ja estaveis apos a borda de subida).
        procedure varrer_linhas (n_linhas : positive) is
            variable hsync_ant : std_logic;
            variable vsync_ant : std_logic;
            variable total_c   : integer;
        begin
            hsync_pulsos := 0;
            vsync_pulsos := 0;
            px_start     := 0;
            px_jogador   := 0;
            px_placar    := 0;
            px_vida      := 0;
            px_hud       := 0;
            px_fundo     := 0;

            hsync_ant := h_sync;
            vsync_ant := v_sync;
            total_c   := n_linhas * CICLOS_LINHA;

            for c in 0 to total_c - 1 loop
                wait until falling_edge(Clock);

                if hsync_ant = '1' and h_sync = '0' then
                    hsync_pulsos := hsync_pulsos + 1;
                end if;
                if vsync_ant = '1' and v_sync = '0' then
                    vsync_pulsos := vsync_pulsos + 1;
                end if;
                hsync_ant := h_sync;
                vsync_ant := v_sync;

                -- Durante pulsos de sincronismo (blanking), a saida VGA deve ser preta
                if h_sync = '0' or v_sync = '0' then
                    assert rgb_12 = COR_PRETO
                        report "ERRO: saida VGA nao ficou preta durante blanking"
                        severity error;
                end if;

                -- Amostra 1 vez por pixel (2 ciclos de 50 MHz = 1 pixel de 25 MHz)
                if (c mod 2) = 0 then
                    if rgb_12 = COR_TITULO_INICIO then
                        px_start := px_start + 1;
                    elsif rgb_12 = COR_JOGADOR then
                        px_jogador := px_jogador + 1;
                    elsif rgb_12 = COR_PLACAR then
                        px_placar := px_placar + 1;
                    elsif rgb_12 = COR_VIDA then
                        px_vida := px_vida + 1;
                    elsif rgb_12 = COR_HUD_LINHA then
                        px_hud := px_hud + 1;
                    elsif rgb_12 = COR_FUNDO then
                        px_fundo := px_fundo + 1;
                    end if;
                end if;
            end loop;

            assert hsync_pulsos = n_linhas
                report "ERRO: esperado " & integer'image(n_linhas) &
                       " pulsos de h_sync, obtido " & integer'image(hsync_pulsos)
                severity error;
        end procedure;

        -- Pulso sincronizado no botao Reset (R13)
        procedure pulsar_reset is
        begin
            wait until falling_edge(Clock);
            Reset <= '1';
            for k in 1 to 4 loop
                wait until rising_edge(Clock);
            end loop;
            wait until falling_edge(Clock);
            Reset <= '0';
        end procedure;

    begin
        -- =====================================================================
        -- FASE 1: Estado inicial ST_INICIO (linhas 0..255 cobrem titulo "START")
        -- =====================================================================
        report "Fase 1: validando tela inicial ST_INICIO (256 linhas)..." severity note;
        varrer_linhas(256);

        assert px_start > 0
            report "ERRO Fase 1: titulo START nao apareceu em ST_INICIO" severity error;
        assert px_fundo > 0
            report "ERRO Fase 1: cor de fundo nao apareceu em ST_INICIO" severity error;
        assert px_jogador = 0 and px_placar = 0 and px_vida = 0 and px_hud = 0
            report "ERRO Fase 1: elementos de jogo/HUD nao devem aparecer em ST_INICIO"
            severity error;

        -- =====================================================================
        -- FASE 2: Pulso de Reset -> ST_JOGANDO (1 quadro completo = 525 linhas)
        -- =====================================================================
        report "Fase 2: iniciando partida via Reset e varrendo 1 quadro completo (525 linhas)..."
            severity note;
        pulsar_reset;
        varrer_linhas(V_TOTAL);

        assert vsync_pulsos = 1
            report "ERRO Fase 2: esperado 1 pulso de v_sync no quadro completo, obtido " &
                   integer'image(vsync_pulsos)
            severity error;
        assert px_start = 0
            report "ERRO Fase 2: titulo START continuou visivel em ST_JOGANDO" severity error;
        assert px_jogador > 0
            report "ERRO Fase 2: sprite do jogador nao apareceu em ST_JOGANDO" severity error;
        assert px_placar > 0
            report "ERRO Fase 2: placar 7-seg nao apareceu em ST_JOGANDO" severity error;
        assert px_vida > 0
            report "ERRO Fase 2: coracoes de vidas nao apareceram no HUD" severity error;
        assert px_hud > 0
            report "ERRO Fase 2: linha divisoria do HUD nao apareceu em ST_JOGANDO" severity error;
        assert px_fundo > 0
            report "ERRO Fase 2: cor de fundo nao apareceu em ST_JOGANDO" severity error;

        report "Fase 2 OK: px_placar=" & integer'image(px_placar) &
               ", px_vida=" & integer'image(px_vida) &
               ", px_hud=" & integer'image(px_hud) &
               ", px_jogador=" & integer'image(px_jogador) severity note;

        -- =====================================================================
        -- FASE 3: Novo pulso de Reset -> retorno ST_JOGANDO -> ST_INICIO (32 linhas HUD)
        -- =====================================================================
        report "Fase 3: reiniciando partida via Reset (ST_JOGANDO -> ST_INICIO)..." severity note;
        pulsar_reset;
        varrer_linhas(32);

        assert px_placar = 0 and px_vida = 0 and px_hud = 0
            report "ERRO Fase 3: HUD permaneceu visivel apos retorno a ST_INICIO" severity error;
        assert px_fundo > 0
            report "ERRO Fase 3: cor de fundo nao apareceu apos retorno a ST_INICIO" severity error;

        report "Testbench de integracao top_level_tb finalizado com sucesso!" severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
