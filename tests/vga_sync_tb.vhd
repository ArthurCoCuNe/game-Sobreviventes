library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- =============================================================================
-- Testbench isolado do vga_sync (compatível com VHDL-93)
--   Valida ao longo de 2 quadros completos (640x480 @ ~60 Hz):
--     1. Reset assíncrono zera pixel_x e pixel_y e mantém h_sync/v_sync em '1'.
--     2. Temporização horizontal: 800 ciclos de 25 MHz por linha (0..799),
--        pulso h_sync em '0' exatamente para h_count de 656 a 751 (96 pixels).
--     3. Temporização vertical: 525 linhas por quadro (0..524), pulso v_sync
--        em '0' exatamente para v_count de 490 a 491 (2 linhas completas).
--     4. video_on = '1' estritamente quando pixel_x < 640 e pixel_y < 480.
--     5. frame_tick gera pulso único de exatamente 1 ciclo de clock (50 MHz)
--        no fim de cada quadro (h=799, v=524, tick_rate='1'), com período de
--        840.000 ciclos de 50 MHz (16,8 ms ≈ 59,52 Hz).
-- =============================================================================
entity vga_sync_tb is
end entity vga_sync_tb;

architecture sim of vga_sync_tb is

    constant T_CLK       : time    := 20 ns; -- 50 MHz

    -- Parâmetros VGA 640x480 @ 60 Hz
    constant H_DISPLAY   : integer := 640;
    constant H_SYNC_INI  : integer := 656; -- HD + HF
    constant H_SYNC_FIM  : integer := 751; -- HD + HF + HR - 1
    constant H_TOTAL     : integer := 800; -- HD + HF + HR + HB

    constant V_DISPLAY   : integer := 480;
    constant V_SYNC_INI  : integer := 490; -- VD + VF
    constant V_SYNC_FIM  : integer := 491; -- VD + VF + VR - 1
    constant V_TOTAL     : integer := 525; -- VD + VF + VR + VB

    constant CICLOS_QUADRO : integer := H_TOTAL * V_TOTAL * 2; -- 840.000 ciclos de 50 MHz

    signal Clock      : std_logic := '0';
    signal Reset      : std_logic := '1';
    signal tick_rate  : std_logic := '0';
    signal h_sync     : std_logic;
    signal v_sync     : std_logic;
    signal pixel_x    : std_logic_vector(9 downto 0);
    signal pixel_y    : std_logic_vector(9 downto 0);
    signal video_on   : std_logic;
    signal frame_tick : std_logic;

    signal fim        : boolean   := false;

    function int(v : std_logic_vector) return integer is
    begin
        return to_integer(unsigned(v));
    end function;

begin

    -- Clock de 50 MHz
    clk_proc: process
    begin
        while not fim loop
            Clock <= '0';
            wait for T_CLK / 2;
            Clock <= '1';
            wait for T_CLK / 2;
        end loop;
        wait;
    end process;

    -- Instância isolada do sincronizador VGA (UUT)
    uut: entity work.vga_sync
        port map (
            Clock      => Clock,
            Reset      => Reset,
            tick_rate  => tick_rate,
            h_sync     => h_sync,
            v_sync     => v_sync,
            pixel_x    => pixel_x,
            pixel_y    => pixel_y,
            video_on   => video_on,
            frame_tick => frame_tick
        );

    -- Estímulo de tick_rate (25 MHz = toggle a cada borda de 50 MHz) e verificações
    stim_proc: process
        variable h_prev           : integer;
        variable v_prev           : integer;
        variable x_atual          : integer;
        variable y_atual          : integer;
        variable esperado_hsync   : std_logic;
        variable esperado_vsync   : std_logic;
        variable esperado_video   : std_logic;
        variable esperado_ftick   : std_logic;

        -- Contadores de auditoria por quadro
        variable h_sync_baixos    : integer := 0;
        variable v_sync_baixos    : integer := 0;
        variable video_on_ciclos  : integer := 0;
        variable frame_ticks_qtd  : integer := 0;
        variable ftick_consec     : integer := 0;
        variable ciclo_atual      : integer := 0;
        variable ciclo_ultimo_ft  : integer := -1;
        variable max_x_visto      : integer := 0;
        variable max_y_visto      : integer := 0;
    begin
        -- =====================================================================
        -- 1. Validação do Reset assíncrono
        -- =====================================================================
        Reset     <= '1';
        tick_rate <= '0';
        wait for T_CLK * 3;

        assert int(pixel_x) = 0 and int(pixel_y) = 0
            report "ERRO 1a: pixel_x/pixel_y nao zerados durante Reset" severity error;
        assert h_sync = '1' and v_sync = '1'
            report "ERRO 1b: h_sync/v_sync deveriam ficar em '1' durante Reset" severity error;
        assert video_on = '1' and frame_tick = '0'
            report "ERRO 1c: video_on/frame_tick incorretos durante Reset" severity error;

        -- Libera o Reset antes de uma borda de subida do Clock
        wait until falling_edge(Clock);
        Reset <= '0';

        -- =====================================================================
        -- 2. Simula 2 quadros completos (1.680.000 ciclos de 50 MHz)
        --    checando TODAS as saídas em TODOS os ciclos
        -- =====================================================================
        for c in 1 to 2 * CICLOS_QUADRO loop
            ciclo_atual := c;

            -- Captura os valores antes da borda de subida (usados pelo processo
            -- síncrono do vga_sync para registrar h_sync_reg e v_sync_reg)
            h_prev := int(pixel_x);
            v_prev := int(pixel_y);

            -- Verifica saídas combinacionais antes da borda
            if (h_prev < H_DISPLAY) and (v_prev < V_DISPLAY) then
                esperado_video := '1';
            else
                esperado_video := '0';
            end if;
            assert video_on = esperado_video
                report "ERRO 2a: video_on incorreto em x=" & integer'image(h_prev) &
                       " y=" & integer'image(v_prev) severity error;

            if (tick_rate = '1') and (h_prev = H_TOTAL - 1) and (v_prev = V_TOTAL - 1) then
                esperado_ftick := '1';
            else
                esperado_ftick := '0';
            end if;
            assert frame_tick = esperado_ftick
                report "ERRO 2b: frame_tick incorreto em x=" & integer'image(h_prev) &
                       " y=" & integer'image(v_prev) severity error;

            if frame_tick = '1' then
                frame_ticks_qtd := frame_ticks_qtd + 1;
                ftick_consec    := ftick_consec + 1;
                assert ftick_consec = 1
                    report "ERRO 2c: frame_tick durou mais de 1 ciclo de clock" severity error;
                if ciclo_ultimo_ft /= -1 then
                    assert (ciclo_atual - ciclo_ultimo_ft) = CICLOS_QUADRO
                        report "ERRO 2d: periodo entre frame_ticks incorreto (" &
                               integer'image(ciclo_atual - ciclo_ultimo_ft) &
                               " ciclos, esperado " &
                               integer'image(CICLOS_QUADRO) & ")" severity error;
                end if;
                ciclo_ultimo_ft := ciclo_atual;
            else
                ftick_consec := 0;
            end if;

            -- Borda de subida do clock de 50 MHz (vga_sync atualiza registradores)
            wait until rising_edge(Clock);
            -- Alterna tick_rate na mesma borda (comportamento do clock_div)
            tick_rate <= not tick_rate;
            wait for 1 ns;

            -- Verifica h_sync e v_sync registrados (refletem h_prev e v_prev)
            if (h_prev >= H_SYNC_INI) and (h_prev <= H_SYNC_FIM) then
                esperado_hsync := '0';
            else
                esperado_hsync := '1';
            end if;
            assert h_sync = esperado_hsync
                report "ERRO 2e: h_sync incorreto para h_prev=" &
                       integer'image(h_prev) severity error;

            if (v_prev >= V_SYNC_INI) and (v_prev <= V_SYNC_FIM) then
                esperado_vsync := '0';
            else
                esperado_vsync := '1';
            end if;
            assert v_sync = esperado_vsync
                report "ERRO 2f: v_sync incorreto para v_prev=" &
                       integer'image(v_prev) severity error;

            -- Estatísticas acumuladas
            x_atual := int(pixel_x);
            y_atual := int(pixel_y);
            if x_atual > max_x_visto then
                max_x_visto := x_atual;
            end if;
            if y_atual > max_y_visto then
                max_y_visto := y_atual;
            end if;
            if h_sync = '0' then
                h_sync_baixos := h_sync_baixos + 1;
            end if;
            if v_sync = '0' then
                v_sync_baixos := v_sync_baixos + 1;
            end if;
            if video_on = '1' then
                video_on_ciclos := video_on_ciclos + 1;
            end if;
        end loop;

        -- =====================================================================
        -- 3. Conferência dos totais acumulados nos 2 quadros completos
        -- =====================================================================
        assert max_x_visto = H_TOTAL - 1
            report "ERRO 3a: pixel_x maximo incorreto (" & integer'image(max_x_visto) & ")" severity error;
        assert max_y_visto = V_TOTAL - 1
            report "ERRO 3b: pixel_y maximo incorreto (" & integer'image(max_y_visto) & ")" severity error;
        assert frame_ticks_qtd = 2
            report "ERRO 3c: esperado exatamente 2 pulsos de frame_tick em 2 quadros, obtido " &
                   integer'image(frame_ticks_qtd) severity error;
        -- 96 pixels * 2 ciclos/pixel * 525 linhas * 2 quadros = 201.600 ciclos em '0'
        assert h_sync_baixos = 2 * V_TOTAL * 96 * 2
            report "ERRO 3d: largura total de h_sync em '0' incorreta (" &
                   integer'image(h_sync_baixos) & ")" severity error;
        -- 2 linhas * 800 pixels * 2 ciclos/pixel * 2 quadros = 6.400 ciclos em '0'
        assert v_sync_baixos = 2 * 2 * H_TOTAL * 2
            report "ERRO 3e: largura total de v_sync em '0' incorreta (" &
                   integer'image(v_sync_baixos) & ")" severity error;
        -- 640 * 480 * 2 ciclos/pixel * 2 quadros = 1.228.800 ciclos ativos
        assert video_on_ciclos = 2 * H_DISPLAY * V_DISPLAY * 2
            report "ERRO 3f: contagem de video_on incorreta (" &
                   integer'image(video_on_ciclos) & ")" severity error;

        -- =====================================================================
        -- 4. Reset assíncrono no meio da varredura restaura o estado inicial
        -- =====================================================================
        for c in 1 to 200 loop
            wait until rising_edge(Clock);
            tick_rate <= not tick_rate;
        end loop;
        wait for 2 ns;
        Reset <= '1';
        wait for 2 ns;
        assert int(pixel_x) = 0 and int(pixel_y) = 0 and h_sync = '1' and v_sync = '1'
            report "ERRO 4: reset assincrono no meio da varredura falhou" severity error;

        report "Testbench do vga_sync finalizado com sucesso (2 quadros = " &
               integer'image(2 * CICLOS_QUADRO) & " ciclos de 50 MHz validados)." severity note;
        fim <= true;
        wait;
    end process;

end architecture sim;
