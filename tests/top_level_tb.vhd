library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- =============================================================================
-- top_level_tb
--   Testbench de integracao ponta a ponta da entidade principal 'main'
--   (src/top_level.vhd), exercitando todos os 9 submodulos em conjunto:
--     clock_div -> vga_sync -> debouncer -> modulo_fsm ->
--     modulo_movimento + modulo_moedas + modulo_inimigos ->
--     modulo_placar + gerador_grafico -> saidas fisicas VGA 12 bits.
-- =============================================================================
entity top_level_tb is
end entity top_level_tb;

architecture sim of top_level_tb is
    constant CLK_PERIOD      : time    := 20 ns;    -- 50 MHz
    constant CYCLES_PER_LINE : natural := 800 * 2;  -- 800 pixels a 25 MHz = 1600 ciclos a 50 MHz
    constant CYCLES_PER_FRM  : natural := 525 * CYCLES_PER_LINE; -- 840.000 ciclos (1 quadro VGA)

    -- Paleta 12 bits esperada na saida fisica VGA_R & VGA_G & VGA_B
    constant COR_PRETO         : std_logic_vector(11 downto 0) := x"000";
    constant COR_FUNDO         : std_logic_vector(11 downto 0) := x"002";
    constant COR_HUD_LINHA     : std_logic_vector(11 downto 0) := x"26F";
    constant COR_JOGADOR       : std_logic_vector(11 downto 0) := x"2EF";
    constant COR_PLACAR        : std_logic_vector(11 downto 0) := x"FFF";
    constant COR_VIDA          : std_logic_vector(11 downto 0) := x"F14";
    constant COR_TITULO_INICIO : std_logic_vector(11 downto 0) := x"3EF";

    signal Clock         : std_logic := '0';
    signal Reset         : std_logic := '0';
    signal decb          : std_logic_vector(3 downto 0) := (others => '0');
    signal h_sync        : std_logic;
    signal v_sync        : std_logic;
    signal VGA_R         : std_logic_vector(3 downto 0);
    signal VGA_G         : std_logic_vector(3 downto 0);
    signal VGA_B         : std_logic_vector(3 downto 0);
    signal rgb12         : std_logic_vector(11 downto 0);

    signal sim_terminada : boolean := false;
begin

    -- Instanciacao da entidade principal completa (top_level.vhd)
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

    rgb12 <= VGA_R & VGA_G & VGA_B;

    -- Clock de 50 MHz
    clk_proc : process
    begin
        while not sim_terminada loop
            Clock <= '0';
            wait for CLK_PERIOD / 2;
            Clock <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    stim_proc : process
        procedure varrer_ciclos (
            num_ciclos      : in  natural;
            hsync_low       : out natural;
            vsync_low       : out natural;
            cnt_fundo       : out natural;
            cnt_start       : out natural;
            cnt_placar      : out natural;
            cnt_vida        : out natural;
            cnt_hud_linha   : out natural;
            cnt_jogador     : out natural
        ) is
            variable v_hs  : natural := 0;
            variable v_vs  : natural := 0;
            variable v_fnd : natural := 0;
            variable v_ini : natural := 0;
            variable v_plc : natural := 0;
            variable v_vid : natural := 0;
            variable v_hud : natural := 0;
            variable v_jog : natural := 0;
        begin
            for c in 1 to num_ciclos loop
                wait until rising_edge(Clock);
                wait for 1 ns;

                if h_sync = '0' then
                    v_hs := v_hs + 1;
                    assert rgb12 = COR_PRETO
                        report "ERRO: RGB deve ser x000 durante pulso h_sync"
                        severity error;
                end if;

                if v_sync = '0' then
                    v_vs := v_vs + 1;
                    assert rgb12 = COR_PRETO
                        report "ERRO: RGB deve ser x000 durante pulso v_sync"
                        severity error;
                end if;

                if rgb12 = COR_FUNDO then
                    v_fnd := v_fnd + 1;
                elsif rgb12 = COR_TITULO_INICIO then
                    v_ini := v_ini + 1;
                elsif rgb12 = COR_PLACAR then
                    v_plc := v_plc + 1;
                elsif rgb12 = COR_VIDA then
                    v_vid := v_vid + 1;
                elsif rgb12 = COR_HUD_LINHA then
                    v_hud := v_hud + 1;
                elsif rgb12 = COR_JOGADOR then
                    v_jog := v_jog + 1;
                end if;
            end loop;

            hsync_low     := v_hs;
            vsync_low     := v_vs;
            cnt_fundo     := v_fnd;
            cnt_start     := v_ini;
            cnt_placar    := v_plc;
            cnt_vida      := v_vid;
            cnt_hud_linha := v_hud;
            cnt_jogador   := v_jog;
        end procedure;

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

        variable hs_cnt, vs_cnt  : natural;
        variable fnd_cnt         : natural;
        variable start_cnt       : natural;
        variable placar_cnt      : natural;
        variable vida_cnt        : natural;
        variable hud_cnt         : natural;
        variable jog_cnt         : natural;
    begin
        -- =====================================================================
        -- Fase 1: Power-on em ST_INICIO (1 quadro VGA completo)
        -- =====================================================================
        report "Fase 1: Validando sincronismo VGA, blanking e tela ST_INICIO (START)" severity note;
        Reset <= '0';
        decb  <= (others => '0');

        varrer_ciclos(CYCLES_PER_FRM, hs_cnt, vs_cnt,
                      fnd_cnt, start_cnt, placar_cnt, vida_cnt, hud_cnt, jog_cnt);

        assert hs_cnt = 525 * 96 * 2
            report "ERRO [ST_INICIO]: contagem de ciclos com h_sync='0' inesperada: " &
                   integer'image(hs_cnt) severity error;
        assert vs_cnt = 2 * 800 * 2
            report "ERRO [ST_INICIO]: contagem de ciclos com v_sync='0' inesperada: " &
                   integer'image(vs_cnt) severity error;
        assert fnd_cnt > 0
            report "ERRO [ST_INICIO]: fundo espacial nao encontrado" severity error;
        assert start_cnt > 0
            report "ERRO [ST_INICIO]: texto START nao renderizado na tela inicial" severity error;
        assert placar_cnt = 0 and vida_cnt = 0 and hud_cnt = 0 and jog_cnt = 0
            report "ERRO [ST_INICIO]: elementos de gameplay nao devem aparecer na tela inicial"
            severity error;

        -- =====================================================================
        -- Fase 2: Pulso em Reset (R13) -> ST_JOGANDO (1 quadro VGA completo)
        -- =====================================================================
        report "Fase 2: Pulsando Reset para entrar em ST_JOGANDO e validando HUD + sprites" severity note;
        pulsar_reset;

        varrer_ciclos(CYCLES_PER_FRM, hs_cnt, vs_cnt,
                      fnd_cnt, start_cnt, placar_cnt, vida_cnt, hud_cnt, jog_cnt);

        assert hs_cnt = 525 * 96 * 2
            report "ERRO [ST_JOGANDO]: contagem de ciclos com h_sync='0' inesperada: " &
                   integer'image(hs_cnt) severity error;
        assert vs_cnt = 2 * 800 * 2
            report "ERRO [ST_JOGANDO]: contagem de ciclos com v_sync='0' inesperada: " &
                   integer'image(vs_cnt) severity error;
        assert start_cnt = 0
            report "ERRO [ST_JOGANDO]: texto START nao deve aparecer durante o jogo" severity error;
        assert placar_cnt > 0
            report "ERRO [ST_JOGANDO]: placar 0000 nao renderizado no HUD" severity error;
        assert vida_cnt > 0
            report "ERRO [ST_JOGANDO]: coracoes de vida nao renderizados no HUD" severity error;
        assert hud_cnt > 0
            report "ERRO [ST_JOGANDO]: linha divisoria do HUD nao renderizada" severity error;
        assert jog_cnt > 0
            report "ERRO [ST_JOGANDO]: sprite do jogador nao renderizado na tela" severity error;
        assert fnd_cnt > 0
            report "ERRO [ST_JOGANDO]: fundo espacial nao encontrado" severity error;

        -- =====================================================================
        -- Fase 3: Novo pulso em Reset (R13) -> retorno a ST_INICIO (300 linhas)
        -- =====================================================================
        report "Fase 3: Pulsando Reset novamente para validar retorno a ST_INICIO" severity note;
        pulsar_reset;

        -- 300 linhas cobrem HUD (y=0..31), texto START (y=228..283) e spawn da nave (y=232..247)
        varrer_ciclos(300 * CYCLES_PER_LINE, hs_cnt, vs_cnt,
                      fnd_cnt, start_cnt, placar_cnt, vida_cnt, hud_cnt, jog_cnt);

        assert start_cnt > 0
            report "ERRO [Retorno ST_INICIO]: texto START nao reapareceu apos Reset" severity error;
        assert placar_cnt = 0 and vida_cnt = 0 and hud_cnt = 0 and jog_cnt = 0
            report "ERRO [Retorno ST_INICIO]: gameplay deveria estar oculto em ST_INICIO"
            severity error;

        report "SUCESSO: integracao completa do top_level (main) validada no GHDL!" severity note;
        sim_terminada <= true;
        wait;
    end process;

end architecture sim;
